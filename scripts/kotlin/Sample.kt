package sample

// What runner/Jvm.java has to cope with. cases.jsonl calls these and answers.jsonl holds what must come back.
sealed interface Shape
data class Circle(val r: Double) : Shape
data class Box(val w: Int, val h: Int = 2) : Shape
data object Dot : Shape
enum class Level { LOW, HIGH }
data class Line(val name: String?, val amounts: List<Long>, val level: Level = Level.LOW)
data class Mark(val bits: ULong, val small: UInt)

fun grow(shapes: List<Shape>): List<Shape> = shapes.map { if (it is Circle) Circle(it.r * 2) else it }
fun take(line: Line?, times: Int = 3, tail: String = "end"): String = "${line?.name}:${line?.amounts?.sum()}:${line?.level}:$times:$tail"
fun maybe(values: List<Double?>): List<Double?> = values.map { if (it == null) null else it / 0.0 }
fun negative(x: Double): Double = x * 0.0
fun count(words: List<String>): Map<String, Int> = words.groupingBy { it }.eachCount()
fun loose(words: List<String>): HashSet<String> = HashSet(words)
fun turn(m: Map<Int, Level>): Set<Int> = m.keys.reversed().toSet()
fun flip(m: Mark): Mark = Mark(m.bits.inv(), m.small + 1u)
fun top(): ULong = ULong.MAX_VALUE
fun grid(a: Array<IntArray>): Array<IntArray> = a.reversedArray()
fun first(text: String): Char = text.first()
fun refuse(n: Int): Int { require(n > 0) { "no" }; return n }
fun noisy(n: Int): Int { println("not an answer"); return n }
internal fun hidden(f: Float, b: Byte): Float = f + b
private fun own(n: Long): Long = n + 1
fun String.twice(): String = this + this
fun same(n: Int): Int = n
fun same(s: String): String = s
fun both(n: Int): Int = n
fun both(n: Long): Long = n
fun any(x: Any): Any = x
fun unsigned(x: ULong): Int = x.countOneBits()
fun act(f: () -> Int): Int = f()
fun lazy(): () -> Int = { 1 }
suspend fun later(n: Int): Int = n

fun some(): List<ULong> = listOf(ULong.MAX_VALUE)
data class Half(val a: Int = 1, val b: Int)
fun half(h: Half): Int = h.a + h.b
object Shop { fun most(): ULong = ULong.MAX_VALUE; fun tax(x: Int, rate: Int = 20): Int = x * rate / 100 }
class Till(val start: Int, private val step: Int = 5) {
    private var total = start
    fun add(times: Int): Int { total += step * times; return total }
    companion object { fun make(n: Int): Int = n * 7 }
}
