import { createInterface } from 'node:readline'
import { pathToFileURL } from 'node:url'
import { resolve } from 'node:path'
const original = await import(pathToFileURL(resolve(process.argv[2])))
// JSON would turn these into {} or drop them, and then a wrong port could look right.
function wire(key, x) {
  if (x === undefined) return { $undefined: true }
  if (typeof x === 'number' && !Number.isFinite(x)) return { $float: String(x) }
  if (Object.is(x, -0)) return { $float: '-0' }
  if (typeof x === 'bigint') return { $bigint: String(x) }
  if (x instanceof Map) return { $map: [...x] }
  if (x instanceof Set) return { $set: [...x] }
  if (ArrayBuffer.isView(x) && !(x instanceof DataView)) return [...x]
  const kind = typeof x === 'object' && x && Object.getPrototypeOf(x)
  const hollow = kind && kind !== Object.prototype && !Array.isArray(x) && !Object.keys(x).length
  if (typeof x === 'function' || typeof x === 'symbol' || hollow) {
    throw Error(`cannot write ${hollow ? x.constructor?.name ?? 'an object' : `this ${typeof x}`}${key ? ` at ${key}` : ''} as JSON. Return plain data`)
  }
  return x
}
function revive(_, x) {
  if (!x || typeof x !== 'object') return x
  if (Object.hasOwn(x, '$float')) return Number(x.$float)
  if (Object.hasOwn(x, '$bigint')) return BigInt(x.$bigint)
  if (Object.hasOwn(x, '$map')) return new Map(x.$map)
  if (Object.hasOwn(x, '$set')) return new Set(x.$set)
  return x
}
const calls = []
let bench = false
for await (const line of createInterface({ input: process.stdin, crlfDelay: Infinity })) {
  if (line === '{"$bench":1000}') { bench = true; continue }
  let answer
  try {
    const c = JSON.parse(line, revive)
    if (!Object.hasOwn(original, c.function)) throw Error('unknown export')
    const args = c.args.map(x => x?.$undefined === true ? undefined : x)
    const fn = original[c.function]
    if (bench) { calls.push(() => fn(...args)); continue }
    answer = await fn(...args)
  } catch (e) { answer = { error: e.name } }
  // Outside the try: a value that cannot be written is a broken setup, not an answer of the original.
  console.log(JSON.stringify(answer, wire))
}
if (bench) {
  for (let pass = 0; pass < 6; pass++) {
    const start = process.hrtime.bigint()
    for (let i = 0; i < 1000; i++) for (const call of calls) globalThis.sink = call()
    if (pass) console.log(String(process.hrtime.bigint() - start))
  }
}
