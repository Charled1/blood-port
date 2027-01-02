import java.io.*;
import java.lang.reflect.*;
import java.math.BigDecimal;
import java.math.BigInteger;
import java.nio.charset.StandardCharsets;
import java.util.*;

/**
 * Calls Kotlin or Java functions by name. Needs JDK 17 or later and no build step:
 * java -cp CLASSES runner/Jvm.java dev.example.Prices dev.example.TextKt
 * A case is {"function":"total","args":[...]}. A class that is not an object also takes "self".
 */
public class Jvm {
    /** A broken setup, not an answer of the original. */
    static class Setup extends RuntimeException { Setup(String why) { super(why); } }
    interface Call { Object run() throws Throwable; }
    record Plan(Call call, Type type, boolean unsigned) {}
    /** A number as it was written, so that no digit is lost before its type is known. */
    record Num(String text) {}
    static volatile Object sink;

    public static void main(String[] names) throws Exception {
        var in = new BufferedReader(new InputStreamReader(System.in, StandardCharsets.UTF_8));
        var out = new PrintStream(new FileOutputStream(FileDescriptor.out), true, StandardCharsets.UTF_8);
        System.setOut(System.err); // what the original prints is not an answer
        try {
            if (names.length == 0) throw new Setup("name the classes to search, such as dev.example.Prices or dev.example.TextKt");
            var classes = new ArrayList<Class<?>>();
            for (var name : names) classes.add(load(name));
            List<Call> bench = null;
            for (String line; (line = in.readLine()) != null;) {
                if (line.equals("{\"$bench\":1000}")) { bench = new ArrayList<>(); continue; }
                var plan = plan(classes, new Json(line).whole());
                if (bench != null) { bench.add(plan.call); continue; }
                String answer;
                try {
                    var result = plan.call.run();
                    answer = write(result, plan.type, plan.unsigned);
                } catch (InvocationTargetException e) {
                    if (e.getCause() instanceof LinkageError || e.getCause() instanceof OutOfMemoryError) throw new Setup("the original stopped: " + e.getCause());
                    answer = "{\"error\":" + quote(e.getCause().getClass().getSimpleName()) + "}";
                }
                out.println(answer);
            }
            if (bench != null) for (int pass = 0; pass < 6; pass++) {
                long start = System.nanoTime();
                for (int i = 0; i < 1000; i++) for (var call : bench) {
                    try { sink = call.run(); } catch (InvocationTargetException e) { sink = e; }
                }
                if (pass > 0) out.println(System.nanoTime() - start);
            }
        } catch (Setup e) {
            System.err.println(e.getMessage());
            System.exit(1);
        } catch (LinkageError e) {
            System.err.println("A class is missing from the class path: " + e.getMessage() + ". For Android types add android.jar of the SDK");
            System.exit(1);
        } catch (Throwable e) {
            e.printStackTrace();
            System.exit(1);
        }
    }

    static Class<?> load(String name) {
        try { return Class.forName(name); } catch (ClassNotFoundException e) { throw new Setup("no class " + name + " on the class path. Top-level functions of Text.kt are in TextKt"); }
    }

    // Finding the function

    static Plan plan(List<Class<?>> classes, Object row) throws Exception {
        if (!(row instanceof Map<?, ?> c) || !(c.get("function") instanceof String name) || !(c.get("args") instanceof List<?> args)) {
            throw new Setup("a case needs function and args");
        }
        var found = new ArrayList<Plan>();
        String why = null;
        for (var owner : classes) for (var place : places(owner)) for (var m : place.getDeclaredMethods()) {
            if (m.isSynthetic() || m.getName().contains("$lambda") || !named(m, name)) continue;
            try { found.add(bind(place, m, args, c)); } catch (Setup e) { if (why == null) why = e.getMessage(); }
        }
        if (found.size() == 1) return found.get(0);
        if (!found.isEmpty()) throw new Setup("several functions named " + name + " accept these args. Call one through a small function of your own");
        throw new Setup(name + ": " + (why == null ? "no such function in " + classes.stream().map(Class::getName).toList() : why));
    }

    static List<Class<?>> places(Class<?> c) {
        for (var inner : c.getDeclaredClasses()) if (inner.getSimpleName().equals("Companion")) return List.of(c, inner);
        return List.of(c);
    }

    /** Kotlin adds "$module" to internal functions and "-hash" to those with unsigned or value class types. */
    static boolean named(Method m, String name) {
        var n = m.getName();
        return n.equals(name) || n.startsWith(name + "$") || n.startsWith(name + "-");
    }

    static final String ULONG = "-s-VKNKU", UINT = "-pVg5ArA";

    static Plan bind(Class<?> place, Method m, List<?> args, Map<?, ?> c) throws Exception {
        var types = m.getGenericParameterTypes();
        int n = types.length;
        boolean unsigned = m.getName().endsWith(ULONG) || m.getName().endsWith(UINT);
        if (m.getName().contains("-") && !unsigned) throw new Setup("takes or returns an unsigned or value class. Call it through a small function with plain types");
        if (!unsigned && m.getReturnType().isPrimitive() && mentions(place, "Lkotlin/U") && mentions(place, signature(m))) {
            throw new Setup("may return an unsigned number, which looks like a plain one here. Call it through a small function that returns text");
        }
        if (n > 0 && raw(types[n - 1]).getName().equals("kotlin.coroutines.Continuation")) throw new Setup("is a suspend function");
        if (args.size() > n) throw new Setup("takes " + n + " args, not " + args.size());
        Object self = Modifier.isStatic(m.getModifiers()) ? null : receiver(place, c);
        var given = new Object[n];
        for (int i = 0; i < args.size(); i++) given[i] = read(args.get(i), types[i], "args[" + i + "]");
        if (args.size() == n) {
            m.setAccessible(true);
            return new Plan(() -> m.invoke(self, given), m.getGenericReturnType(), unsigned);
        }
        // Fewer args: Kotlin keeps a second method that fills in the defaults, told by a bit mask.
        for (var d : place.getDeclaredMethods()) {
            int shift = self == null ? 0 : 1, masks = (n + 31) / 32;
            var p = d.getParameterTypes();
            if (!d.getName().equals(m.getName() + "$default") || p.length != shift + n + masks + 1) continue;
            if (!Arrays.equals(Arrays.copyOfRange(p, shift, shift + n), m.getParameterTypes())) continue;
            var all = new Object[p.length];
            if (shift == 1) all[0] = self;
            fill(all, shift, given, i -> i < args.size(), m.getParameterTypes());
            d.setAccessible(true);
            return new Plan(() -> d.invoke(null, all), m.getGenericReturnType(), unsigned);
        }
        throw new Setup("takes " + n + " args without defaults, not " + args.size());
    }

    /** Kotlin notes the types that Java cannot show, and a signature only where it is not the obvious one. */
    static boolean mentions(Class<?> c, String start) throws Exception {
        for (var a : c.getAnnotations()) if (a.annotationType().getName().equals("kotlin.Metadata")) {
            for (var s : (String[]) a.annotationType().getMethod("d2").invoke(a)) if (s.startsWith(start)) return true;
        }
        return false;
    }

    static String signature(Method m) {
        return java.lang.invoke.MethodType.methodType(m.getReturnType(), m.getParameterTypes()).toMethodDescriptorString();
    }

    static void fill(Object[] all, int shift, Object[] given, java.util.function.IntPredicate has, Class<?>[] types) {
        int n = given.length;
        for (int k = 0; k < (n + 31) / 32; k++) all[shift + n + k] = 0;
        for (int i = 0; i < n; i++) {
            if (has.test(i)) { all[shift + i] = given[i]; continue; }
            all[shift + i] = Array.get(Array.newInstance(types[i], 1), 0); // null or zero, ignored by Kotlin
            all[shift + n + i / 32] = (Integer) all[shift + n + i / 32] | 1 << i % 32;
        }
    }

    static Object receiver(Class<?> c, Map<?, ?> row) throws Exception {
        if (row.containsKey("self")) return read(row.get("self"), c, "self");
        var only = single(c);
        if (only != null) return only;
        try { return build(c, Map.of(), "self"); } catch (Setup e) { throw new Setup("belongs to a class. Give its fields in self: " + e.getMessage()); }
    }

    /** The one instance of a Kotlin object or companion. */
    static Object single(Class<?> c) throws Exception {
        var holder = c.getSimpleName().equals("Companion") ? c.getDeclaringClass() : c;
        for (var f : holder.getDeclaredFields()) {
            if (Modifier.isStatic(f.getModifiers()) && f.getType() == c && (f.getName().equals("INSTANCE") || f.getName().equals("Companion"))) {
                f.setAccessible(true);
                return f.get(null);
            }
        }
        return null;
    }

    // Reading values

    static Class<?> raw(Type t) {
        if (t instanceof Class<?> c) return c;
        if (t instanceof ParameterizedType p) return raw(p.getRawType());
        if (t instanceof WildcardType w) return raw(w.getUpperBounds()[0]);
        if (t instanceof TypeVariable<?> v) return raw(v.getBounds()[0]);
        return Array.newInstance(raw(((GenericArrayType) t).getGenericComponentType()), 0).getClass();
    }

    static Type part(Type t, int i) {
        if (t instanceof WildcardType w) return part(w.getUpperBounds()[0], i);
        return t instanceof ParameterizedType p && i < p.getActualTypeArguments().length ? p.getActualTypeArguments()[i] : Object.class;
    }

    static Setup wrong(String at, Object v, Class<?> c) {
        var text = v instanceof Num n ? n.text : String.valueOf(v);
        return new Setup(at + " expected " + c.getSimpleName() + ", found " + (text.length() > 80 ? text.substring(0, 80) + "..." : text));
    }

    static Object read(Object v, Type t, String at) throws Exception {
        var c = raw(t);
        if (v == null || v instanceof Map<?, ?> u && Boolean.TRUE.equals(u.get("$undefined"))) {
            if (c.isPrimitive()) throw wrong(at, null, c);
            return null;
        }
        if (c == String.class || c == CharSequence.class) { if (v instanceof String) return v; throw wrong(at, v, c); }
        if (c == boolean.class || c == Boolean.class) { if (v instanceof Boolean) return v; throw wrong(at, v, c); }
        if (c == char.class || c == Character.class) { if (v instanceof String s && s.length() == 1) return s.charAt(0); throw wrong(at, v, c); }
        if (c.isPrimitive() || Number.class.isAssignableFrom(c)) return number(v, c, at);
        if (c.isEnum()) {
            for (var e : c.getEnumConstants()) if (((Enum<?>) e).name().equals(v)) return e;
            throw wrong(at, v, c);
        }
        if (c.isArray()) {
            if (!(v instanceof List<?> l)) throw wrong(at, v, c);
            var item = t instanceof GenericArrayType g ? g.getGenericComponentType() : c.getComponentType();
            var a = Array.newInstance(c.getComponentType(), l.size());
            for (int i = 0; i < l.size(); i++) Array.set(a, i, read(l.get(i), item, at + "[" + i + "]"));
            return a;
        }
        if (Map.class.isAssignableFrom(c)) {
            if (!(v instanceof Map<?, ?> m)) throw wrong(at, v, c);
            var out = new LinkedHashMap<Object, Object>();
            if (m.get("$map") instanceof List<?> rows) for (var r : rows) {
                if (!(r instanceof List<?> p) || p.size() != 2) throw new Setup(at + " expected [key,value] in $map");
                out.put(read(p.get(0), part(t, 0), at + " key"), read(p.get(1), part(t, 1), at + " value"));
            } else for (var e : m.entrySet()) out.put(read(e.getKey(), part(t, 0), at + " key"), read(e.getValue(), part(t, 1), at + "." + e.getKey()));
            return fit(out, c, at);
        }
        if (Iterable.class.isAssignableFrom(c) && c.getName().startsWith("java.")) {
            var items = v instanceof Map<?, ?> m ? m.get("$set") : v;
            if (!(items instanceof List<?> l)) throw wrong(at, v, c);
            Collection<Object> out = Set.class.isAssignableFrom(c) ? new LinkedHashSet<>() : new ArrayList<>();
            for (int i = 0; i < l.size(); i++) out.add(read(l.get(i), part(t, 0), at + "[" + i + "]"));
            return fit(out, c, at);
        }
        if (!(v instanceof Map<?, ?> m)) throw wrong(at, v, c);
        if (m.get("$type") instanceof String name) {
            var real = kind(c, name);
            if (real == null || !c.isAssignableFrom(real)) throw new Setup(at + " has no " + name + " in " + c.getSimpleName());
            var only = single(real);
            if (only != null) return only;
            c = real;
        }
        return build(c, m, at);
    }

    static Object fit(Object made, Class<?> c, String at) {
        if (!c.isInstance(made)) throw new Setup(at + ": cannot make a " + c.getName());
        return made;
    }

    static Class<?> kind(Class<?> base, String name) {
        var loader = base.getClassLoader();
        for (var full : List.of(base.getName() + "$" + name, base.getPackageName() + "." + name)) {
            try { return Class.forName(full.startsWith(".") ? full.substring(1) : full, true, loader); } catch (ClassNotFoundException e) { /* try the next */ }
        }
        return null;
    }

    static Object number(Object v, Class<?> c, String at) {
        if (v instanceof Map<?, ?> m && m.get("$float") instanceof String s && (c == double.class || c == Double.class)) return Double.parseDouble(s);
        if (v instanceof Map<?, ?> m && m.get("$float") instanceof String s && (c == float.class || c == Float.class)) return Float.parseFloat(s);
        if (v instanceof Map<?, ?> m && m.get("$bigint") instanceof String s && c == BigInteger.class) return new BigInteger(s);
        if (!(v instanceof Num n)) throw wrong(at, v, c);
        try {
            if (c == double.class || c == Double.class) return Double.parseDouble(n.text);
            if (c == float.class || c == Float.class) return Float.parseFloat(n.text);
            var d = new BigDecimal(n.text);
            if (c == BigDecimal.class) return d;
            if (c == BigInteger.class) return d.toBigIntegerExact();
            if (c == int.class || c == Integer.class) return d.intValueExact();
            if (c == long.class || c == Long.class) return d.longValueExact();
            if (c == short.class || c == Short.class) return d.shortValueExact();
            if (c == byte.class || c == Byte.class) return d.byteValueExact();
        } catch (ArithmeticException e) { /* does not fit */ }
        throw wrong(at, v, c);
    }

    static List<Field> fields(Class<?> c) {
        var out = new ArrayList<Field>();
        if (c.getSuperclass() != null && c.getSuperclass() != Object.class) out.addAll(fields(c.getSuperclass()));
        for (var f : c.getDeclaredFields()) if (!Modifier.isStatic(f.getModifiers()) && !f.isSynthetic()) out.add(f);
        return out;
    }

    /** An unsigned field is a plain int or long whose getter has a marked name. */
    static boolean unsigned(Field f) throws Exception {
        var c = f.getDeclaringClass();
        if (!f.getType().isPrimitive() || !mentions(c, "Lkotlin/U")) return false;
        for (var m : c.getDeclaredMethods()) {
            var getter = m.getName().toLowerCase(Locale.ROOT);
            var plain = f.getName().toLowerCase(Locale.ROOT);
            if (getter.equals("get" + plain) || getter.equals(plain)) return false;
            if (!getter.startsWith("get" + plain + "-")) continue;
            if (m.getName().endsWith(ULONG) || m.getName().endsWith(UINT)) return true;
            break;
        }
        if (f.getType() == boolean.class || f.getType() == double.class || f.getType() == float.class || f.getType() == char.class) return false;
        throw new Setup(c.getSimpleName() + "." + f.getName() + " may be an unsigned number. Give it a public ULong or UInt property, or use a small class of your own");
    }

    /** Uses the longest constructor whose parameters are the first own fields, as in a data class. */
    static Object build(Class<?> c, Map<?, ?> m, String at) throws Exception {
        if (c.isInterface() || Modifier.isAbstract(c.getModifiers())) throw new Setup(at + " is a " + c.getSimpleName() + ". Name the kind in $type");
        if (c.getName().startsWith("java.")) throw new Setup(at + ": cannot make a " + c.getName());
        var own = new ArrayList<Field>();
        for (var f : c.getDeclaredFields()) if (!Modifier.isStatic(f.getModifiers()) && !f.isSynthetic()) own.add(f);
        Constructor<?> best = null;
        for (var k : c.getDeclaredConstructors()) {
            var p = k.getParameterTypes();
            boolean same = !k.isSynthetic() && p.length <= own.size();
            for (int i = 0; same && i < p.length; i++) same = p[i] == own.get(i).getType();
            if (same && (best == null || p.length > best.getParameterCount())) best = k;
        }
        if (best == null) throw new Setup(at + ": no constructor of " + c.getSimpleName() + " takes its fields in order. Call the function through a small one of your own");
        int n = best.getParameterCount();
        var names = new ArrayList<String>();
        for (int i = 0; i < n; i++) names.add(own.get(i).getName());
        for (var key : m.keySet()) if (!key.equals("$type") && !names.contains(key)) throw new Setup(at + "." + key + " is not one of " + names);
        var given = new Object[n];
        for (int i = 0; i < n; i++) {
            if (!m.containsKey(names.get(i))) continue;
            var f = own.get(i);
            var v = m.get(names.get(i));
            var where = at + "." + names.get(i);
            try {
                given[i] = !unsigned(f) ? read(v, f.getGenericType(), where)
                    : f.getType() == long.class ? (Object) Long.parseUnsignedLong(digits(v)) : (Object) Integer.parseUnsignedInt(digits(v));
            } catch (NumberFormatException e) { throw new Setup(where + " expected an unsigned number"); }
        }
        try {
            if (m.keySet().containsAll(names)) {
                best.setAccessible(true);
                return best.newInstance(given);
            }
            int masks = (n + 31) / 32;
            for (var k : c.getDeclaredConstructors()) {
                var p = k.getParameterTypes();
                if (!k.isSynthetic() || p.length != n + masks + 1 || !Arrays.equals(Arrays.copyOf(p, n), best.getParameterTypes())) continue;
                var all = new Object[p.length];
                fill(all, 0, given, i -> m.containsKey(names.get(i)), best.getParameterTypes());
                k.setAccessible(true);
                var made = k.newInstance(all);
                // A number without a default would quietly be 0. It shows by following what is put in its place.
                for (int i = 0; i < n; i++) {
                    if (m.containsKey(names.get(i)) || !p[i].isPrimitive()) continue;
                    var other = all.clone();
                    var one = Array.newInstance(p[i], 1);
                    if (p[i] == boolean.class) Array.setBoolean(one, 0, true);
                    else if (p[i] == char.class) Array.setChar(one, 0, 'x');
                    else Array.setByte(one, 0, (byte) 1);
                    other[i] = Array.get(one, 0);
                    own.get(i).setAccessible(true);
                    if (!own.get(i).get(made).equals(own.get(i).get(k.newInstance(other)))) throw new Setup(at + " lacks " + names.get(i));
                }
                return made;
            }
        } catch (InvocationTargetException e) { throw new Setup(at + ": " + c.getSimpleName() + " refused these fields: " + e.getCause()); }
        names.removeAll(m.keySet());
        throw new Setup(at + " lacks " + names);
    }

    static String digits(Object v) { return v instanceof Num n ? n.text : String.valueOf(v); }

    // Writing answers

    static String write(Object x, Type t, boolean unsigned) throws Exception {
        if (x == null || x.getClass().getName().equals("kotlin.Unit")) return "null";
        if (unsigned && x instanceof Long n) return quote(Long.toUnsignedString(n));
        if (unsigned && x instanceof Integer n) return Integer.toUnsignedString(n);
        if (x instanceof String || x instanceof Character) return quote(x.toString());
        if (x instanceof Double || x instanceof Float) {
            double d = ((Number) x).doubleValue();
            if (Double.isNaN(d) || Double.isInfinite(d)) return "{\"$float\":\"" + d + "\"}";
            return d == 0 && 1 / d < 0 ? "{\"$float\":\"-0\"}" : Double.toString(d);
        }
        if (x instanceof BigInteger) return "{\"$bigint\":\"" + x + "\"}";
        if (x instanceof Boolean || x instanceof Integer || x instanceof Long || x instanceof Short || x instanceof Byte) return x.toString();
        if (x instanceof Enum<?> e) return quote(e.name());
        if (x.getClass().getName().equals("kotlin.ULong")) return quote(x.toString());
        if (x.getClass().getName().matches("kotlin\\.U(Int|Short|Byte)")) return x.toString();
        if (x.getClass().isArray()) {
            var item = t instanceof GenericArrayType g ? g.getGenericComponentType() : x.getClass().getComponentType();
            var parts = new ArrayList<String>();
            for (int i = 0; i < Array.getLength(x); i++) parts.add(write(Array.get(x, i), item, false));
            return "[" + String.join(",", parts) + "]";
        }
        if (x instanceof Map<?, ?> m) {
            var rows = new ArrayList<String>();
            for (var e : m.entrySet()) rows.add("[" + write(e.getKey(), part(t, 0), false) + "," + write(e.getValue(), part(t, 1), false) + "]");
            if (x.getClass() == HashMap.class) Collections.sort(rows);
            return "{\"$map\":[" + String.join(",", rows) + "]}";
        }
        if (x instanceof Collection<?> l) {
            var parts = new ArrayList<String>();
            for (var v : l) parts.add(write(v, part(t, 0), false));
            if (x.getClass() == HashSet.class) Collections.sort(parts);
            var list = "[" + String.join(",", parts) + "]";
            return x instanceof Set<?> ? "{\"$set\":" + list + "}" : list;
        }
        var c = x.getClass();
        var fields = fields(c);
        var only = single(c) != null;
        if (c.getName().startsWith("java.") || c.isSynthetic() || fields.isEmpty() && !only) throw new Setup("cannot write " + c.getName() + " as JSON. Return plain data");
        var parts = new ArrayList<String>();
        var said = raw(t);
        if (only || said != c && said != Object.class && Modifier.isAbstract(said.getModifiers())) parts.add("\"$type\":" + quote(c.getSimpleName()));
        if (!only) for (var f : fields) {
            f.setAccessible(true);
            parts.add(quote(f.getName()) + ":" + write(f.get(x), f.getGenericType(), unsigned(f)));
        }
        return "{" + String.join(",", parts) + "}";
    }

    static String quote(String s) {
        var out = new StringBuilder("\"");
        for (int i = 0; i < s.length(); i++) {
            char c = s.charAt(i);
            boolean pair = Character.isHighSurrogate(c) && i + 1 < s.length() && Character.isLowSurrogate(s.charAt(i + 1));
            if (pair) out.append(c).append(s.charAt(++i));
            else if (c == '"' || c == '\\') out.append('\\').append(c);
            else if (c < 32 || Character.isSurrogate(c)) out.append(String.format("\\u%04x", (int) c));
            else out.append(c);
        }
        return out.append('"').toString();
    }

    /** A small JSON reader, so that no library is needed. */
    static class Json {
        final String s;
        int i;
        Json(String s) { this.s = s; }
        Object whole() {
            var v = value();
            space();
            if (i < s.length()) throw bad();
            return v;
        }
        Setup bad() { return new Setup("invalid JSON at character " + (i + 1)); }
        void space() { while (i < s.length() && " \t\r\n".indexOf(s.charAt(i)) >= 0) i++; }
        boolean take(char c) {
            space();
            if (i < s.length() && s.charAt(i) == c) { i++; return true; }
            return false;
        }
        Object word(String w, Object v) {
            if (!s.startsWith(w, i)) throw bad();
            i += w.length();
            return v;
        }
        Object value() {
            if (take('{')) {
                var m = new LinkedHashMap<String, Object>();
                if (take('}')) return m;
                do {
                    space();
                    var k = text();
                    if (!take(':')) throw bad();
                    m.put(k, value());
                } while (take(','));
                if (!take('}')) throw bad();
                return m;
            }
            if (take('[')) {
                var l = new ArrayList<Object>();
                if (take(']')) return l;
                do l.add(value()); while (take(','));
                if (!take(']')) throw bad();
                return l;
            }
            if (i >= s.length()) throw bad();
            switch (s.charAt(i)) {
                case '"': return text();
                case 't': return word("true", true);
                case 'f': return word("false", false);
                case 'n': return word("null", null);
                default:
                    int from = i;
                    while (i < s.length() && "+-.eE0123456789".indexOf(s.charAt(i)) >= 0) i++;
                    try { new BigDecimal(s.substring(from, i)); } catch (NumberFormatException e) { throw bad(); }
                    return new Num(s.substring(from, i));
            }
        }
        String text() {
            if (i >= s.length() || s.charAt(i++) != '"') throw bad();
            var out = new StringBuilder();
            while (i < s.length()) {
                char c = s.charAt(i++);
                if (c == '"') return out.toString();
                if (c != '\\') { out.append(c); continue; }
                if (i >= s.length()) break;
                char e = s.charAt(i++);
                int k = "nrtbf".indexOf(e);
                if (k >= 0) out.append("\n\r\t\b\f".charAt(k));
                else if (e != 'u') out.append(e);
                else try { out.append((char) Integer.parseInt(s.substring(i, i + 4), 16)); i += 4; } catch (RuntimeException x) { throw bad(); }
            }
            throw bad();
        }
    }
}
