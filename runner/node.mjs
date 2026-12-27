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
for await (const line of createInterface({ input: process.stdin, crlfDelay: Infinity })) {
  const c = JSON.parse(line, revive)
  if (!Object.hasOwn(original, c.function)) throw Error('unknown export')
  const args = c.args.map(x => x?.$undefined === true ? undefined : x)
  console.log(JSON.stringify(await original[c.function](...args), wire))
}
