import com.google.gson.*;
import dev.clavent.futures.*;
import dev.clavent.tools.screen.PerceptualHash;
import dev.clavent.tools.screen.PerceptualHash.Hash;
import java.io.*;
import java.nio.charset.StandardCharsets;
import java.util.*;

public class Oracle {
    static final Gson gson = new GsonBuilder().serializeNulls().create();
    interface Call { Object run(); }
    static volatile Object sink;
    static Call prepare(JsonObject c) throws Exception {
        String name = c.get("function").getAsString();
        var hash = PerceptualHash.INSTANCE;
        if (name.equals("fromPixels")) {
            var pixels = gson.fromJson(c.get("pixels"), int[].class);
            int width = c.get("width").getAsInt(), height = c.get("height").getAsInt();
            return () -> hash.fromPixels(pixels,width,height);
        }
        if (name.equals("distance") || name.equals("isSame")) {
            var ctor = Hash.class.getDeclaredConstructor(long.class, int.class);
            ctor.setAccessible(true);
            var a = ctor.newInstance(Long.parseUnsignedLong(c.get("a").getAsString()), c.get("ma").getAsInt());
            var b = ctor.newInstance(Long.parseUnsignedLong(c.get("b").getAsString()), c.get("mb").getAsInt());
            if (name.equals("distance")) return () -> hash.distance(a,b);
            return () -> hash.isSame(a,b);
        }
        var xs = new ArrayList<Double>();
        var candles = new ArrayList<Candle>();
        for (var v : c.getAsJsonArray("values")) {
            double x = v.getAsDouble();
            int i = xs.size();
            double high = c.has("high") ? c.getAsJsonArray("high").get(i).getAsDouble() : x+1;
            double low = c.has("low") ? c.getAsJsonArray("low").get(i).getAsDouble() : x-1;
            candles.add(new Candle(i,x,high,low,x,1,null));
            xs.add(x);
        }
        int p = c.get("period").getAsInt();
        var k = Indicators.INSTANCE;
        int slow = c.has("slow") ? c.get("slow").getAsInt() : 26;
        int signal = c.has("signal") ? c.get("signal").getAsInt() : 9;
        Side side = c.has("side") ? Side.valueOf(c.get("side").getAsString()) : Side.LONG;
        return switch (name) {
            case "ema" -> () -> k.ema(xs,p);
            case "rsi" -> () -> k.rsi(xs,p);
            case "macd" -> () -> k.macd(xs,p,slow,signal);
            case "atr" -> () -> k.atr(candles,p);
            case "extremeWick" -> () -> k.extremeWick(candles,side,p);
            case "trend4h" -> () -> k.trend4h(candles);
            default -> throw new IllegalArgumentException(name);
        };
    }
    public static void main(String[] args) throws Exception {
        var in = new BufferedReader(new InputStreamReader(System.in, StandardCharsets.UTF_8));
        var out = new PrintWriter(System.out,true,StandardCharsets.UTF_8);
        var first = in.readLine();
        if (first == null) return;
        if (first.equals("{\"$bench\":1000}")) {
            var calls = new ArrayList<Call>();
            for (String line; (line=in.readLine())!=null;) calls.add(prepare(JsonParser.parseString(line).getAsJsonObject()));
            for (int pass=0;pass<6;pass++) {
                long start=System.nanoTime();
                for(int i=0;i<1000;i++) for (Call call:calls) {
                    try { sink=call.run(); } catch (IllegalArgumentException e) { sink=e.getClass(); }
                }
                if(pass>0) out.println(System.nanoTime()-start);
            }
            return;
        }
        for (String line=first; line!=null; line=in.readLine()) {
            try {
                Object result = prepare(JsonParser.parseString(line).getAsJsonObject()).run();
                if (result instanceof Hash h) {
                    var field = Hash.class.getDeclaredField("bits");
                    field.setAccessible(true);
                    result = new TreeMap<>(Map.of("bits",Long.toUnsignedString(field.getLong(h)), "mean",h.getMeanLuminance()));
                }
                out.println(gson.toJson(result));
            } catch (Exception e) {
                out.println(gson.toJson(Map.of("error",e.getClass().getSimpleName())));
            }
        }
    }
}
