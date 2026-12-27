import com.google.gson.*;
import dev.clavent.futures.*;
import dev.clavent.tools.screen.PerceptualHash;
import dev.clavent.tools.screen.PerceptualHash.Hash;
import java.io.*;
import java.nio.charset.StandardCharsets;
import java.util.*;

public class Oracle {
    static final Gson gson = new GsonBuilder().serializeNulls().create();
    static Object answer(JsonObject c) throws Exception {
        String name = c.get("function").getAsString();
        var hash = PerceptualHash.INSTANCE;
        if (name.equals("fromPixels")) {
            try {
                var h = hash.fromPixels(gson.fromJson(c.get("pixels"), int[].class),
                    c.get("width").getAsInt(), c.get("height").getAsInt());
                var field = Hash.class.getDeclaredField("bits");
                field.setAccessible(true);
                return Map.of("bits",Long.toUnsignedString(field.getLong(h)), "mean",h.getMeanLuminance());
            } catch (IllegalArgumentException ex) { return "IllegalArgumentException"; }
        }
        if (name.equals("distance") || name.equals("isSame")) {
            var ctor = Hash.class.getDeclaredConstructor(long.class, int.class);
            ctor.setAccessible(true);
            var a = ctor.newInstance(Long.parseUnsignedLong(c.get("a").getAsString()), c.get("ma").getAsInt());
            var b = ctor.newInstance(Long.parseUnsignedLong(c.get("b").getAsString()), c.get("mb").getAsInt());
            if (name.equals("distance")) return hash.distance(a,b);
            return hash.isSame(a,b);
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
        return switch (name) {
            case "ema" -> k.ema(xs,p);
            case "rsi" -> k.rsi(xs,p);
            case "macd" -> k.macd(xs,p,c.get("slow").getAsInt(),c.get("signal").getAsInt());
            case "atr" -> k.atr(candles,p);
            case "extremeWick" -> k.extremeWick(candles,Side.valueOf(c.get("side").getAsString()),p);
            case "trend4h" -> k.trend4h(candles);
            default -> throw new IllegalArgumentException(name);
        };
    }
    public static void main(String[] args) throws Exception {
        var in = new BufferedReader(new InputStreamReader(System.in, StandardCharsets.UTF_8));
        var out = new PrintWriter(System.out,true,StandardCharsets.UTF_8);
        for (String line; (line=in.readLine())!=null;)
            out.println(gson.toJson(answer(JsonParser.parseString(line).getAsJsonObject())));
    }
}
