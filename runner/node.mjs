import { createInterface } from 'node:readline'
import { pathToFileURL } from 'node:url'
import { resolve } from 'node:path'
const original = await import(pathToFileURL(resolve(process.argv[2])))
function wire(_, x) {
  if (x === undefined) return { $undefined: true }
  if (typeof x === 'number' && !Number.isFinite(x)) return { $float: String(x) }
  if (Object.is(x, -0)) return { $float: '-0' }
  return x
}
function revive(_, x) {
  if (x && typeof x === 'object' && Object.hasOwn(x, '$float')) return Number(x.$float)
  return x
}
const calls = []
let bench = false
for await (const line of createInterface({ input: process.stdin, crlfDelay: Infinity })) {
  if (line === '{"$bench":1000}') { bench = true; continue }
  try {
    const c = JSON.parse(line, revive)
    if (!Object.hasOwn(original, c.function)) throw Error('unknown export')
    const args = c.args.map(x => x?.$undefined === true ? undefined : x)
    const fn = original[c.function]
    if (bench) calls.push(() => fn(...args))
    else console.log(JSON.stringify(await fn(...args), wire))
  } catch (e) { console.log(JSON.stringify({error:e.name})) }
}
if (bench) {
  for (let pass = 0; pass < 6; pass++) {
    const start = process.hrtime.bigint()
    for (let i = 0; i < 1000; i++) for (const call of calls) globalThis.sink = call()
    if (pass) console.log(String(process.hrtime.bigint() - start))
  }
}
