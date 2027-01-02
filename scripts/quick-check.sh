#!/usr/bin/env bash
# The checks that need only this repository, Blood and Node. GitHub runs them on Linux and Windows.
# check.sh and full-gate.sh go further, but need a built Clavent.
set -euo pipefail
cd "$(dirname "$0")/.."
bash scripts/build.sh
. scripts/env.sh
for folder in server driver demo/work/shipping examples/{hash,indicators,limits}; do
    echo "== $folder"
    (cd "$folder"; blood check; blood lint; [ "$folder" = driver ] || blood test --engine vm)
done
bash scripts/demo.sh

tmp=$(mktemp -d build/quick.XXXXXX)
cp -r demo runner "$tmp/"
work=$tmp/demo/work source_root=$tmp/demo/source
log=$tmp/log
ask() { # tool and unit, in pairs
    {
        echo '{"jsonrpc":"2.0","id":0,"method":"initialize","params":{"protocolVersion":"2025-11-25","capabilities":{},"clientInfo":{"name":"quick-check","version":"1"}}}'
        echo '{"jsonrpc":"2.0","method":"notifications/initialized"}'
        local id=0
        while [ $# -gt 0 ]; do
            id=$((id+1))
            printf '{"jsonrpc":"2.0","id":%s,"method":"tools/call","params":{"name":"%s","arguments":%s}}\n' "$id" "$1" "$2"
            shift 2
        done
    } | bash scripts/start.sh "$work" "$source_root" > "$log"
}
expect() { # id, text, ok or error
    local line
    line=$(grep -F "\"id\":$1}" "$log" || grep -F "\"id\":$1," "$log") || { echo "No answer $1" >&2; cat "$log" >&2; exit 1; }
    local state=ok
    if [[ $line == *'"isError":true'* ]]; then state=error; fi
    [[ $line == *"$2"* && $state == "$3" ]] || { echo "Expected $3 with: $2" >&2; echo "$line" >&2; exit 1; }
}
port() { # name, sed edit for the port, lines of cases.jsonl to keep
    cp -r demo/work/shipping "$work/$1"
    rm -f "$work/$1/recording.json" "$work/$1/unit.exe"
    sed -i "$2" "$work/$1/unit.blood"
    sed -n "$3" demo/work/shipping/cases.jsonl > "$work/$1/cases.jsonl"
}
changed() { ! cmp -s demo/work/shipping/unit.blood "$work/$1/unit.blood" || { echo "$1 is not changed" >&2; exit 1; }; }

echo '== wrong limits are refused, even with one recorded case'
port near 's/sum >= 5000/sum >= 4999/' 1p; changed near
port far 's/sum >= 5000/sum >= 4950/' 1p; changed far
port strict 's/sum >= 5000/sum > 5000/' 2p; changed strict
port right '' 1,2p
unit() { printf '{"unit":"%s"}' "$1"; }
ask record "$(unit near)" gate "$(unit near)" record "$(unit far)" gate "$(unit far)" \
    record "$(unit strict)" gate "$(unit strict)" record "$(unit right)" gate "$(unit right)"
for id in 1 3 5 7; do expect $id Recorded ok; done
for id in 2 4 6; do expect $id unfinished error; done
expect 8 'finished: full mutation score' ok
expect 8 'No fault tried' ok

echo '== an edit that loops for ever counts as caught'
port loop 's/^    let sum = price \* count$/    let sum = 0i64\n    let i = 0i64\n    while i < count {\n        sum += price\n        i = i + 1\n    }/' 1,2p; changed loop
ask record "$(unit loop)" gate "$(unit loop)"
expect 1 Recorded ok
expect 2 'finished: full mutation score' ok

echo '== a new case keeps earlier results, a lost case does not'
port grow '' 1p
ask record "$(unit grow)" gate "$(unit grow)"
expect 2 unfinished error
sed -n 2p demo/work/shipping/cases.jsonl >> "$work/grow/cases.jsonl"
ask record "$(unit grow)" gate "$(unit grow)"
expect 2 'finished: full mutation score' ok
if grep -q ' 0 cached' "$log"; then echo 'A new case threw away every result' >&2; exit 1; fi
sed -i 1d "$work/grow/cases.jsonl"
ask record "$(unit grow)" gate "$(unit grow)"
expect 2 unfinished error

echo '== a line that no case needs is refused'
port idle 's/^    let sum = price \* count$/    let sum = price * count\n    sum = sum.clone()/' 1,6p; changed idle
ask record "$(unit idle)" gate "$(unit idle)"
expect 1 Recorded ok
expect 2 'the whole line removed' error

echo '== unsafe and unfinished work is refused'
ask new_port '{"unit":"draft","source":"shipping.mjs","functions":["shipping"],"types":"object"}' \
    gate '{"unit":"draft"}' record '{"unit":"../shipping"}' survey '{"path":"../work"}'
expect 1 Created ok
expect 2 stub error
expect 3 invalid error
expect 4 unsafe error

echo '== an easy way out is refused'
port same '' 1,6p
port excuse 's/sum >= 5000/sum >= 4999/' 1p; changed excuse
node - "$work" "$log" <<'JS'
const fs = require('node:fs')
const file = process.argv[2] + '/same/manifest.json'
const m = JSON.parse(fs.readFileSync(file))
const order = m.generators[0].fields.args.item.fields
for (const k of ['price', 'count']) order[k].min = order[k].max = 5
fs.writeFileSync(file, JSON.stringify(m))
JS
ask record "$(unit same)" fuzz "$(unit same)" record "$(unit excuse)" gate "$(unit excuse)"
expect 2 'only 2 different inputs' error
expect 4 unfinished error
excuse() { # reason for every open edit
    node - "$work/excuse/manifest.json" "$log" "$1" <<'JS'
const fs = require('node:fs')
const [file, log, reason] = process.argv.slice(2)
const m = JSON.parse(fs.readFileSync(file))
const ids = [...fs.readFileSync(log, 'utf8').matchAll(/id=([0-9a-f]{16})/g)]
if (!ids.length) throw Error('no open edits in the report')
m.equivalent = ids.map(x => ({ id: x[1], reason: 'same behaviour because ' + reason }))
fs.writeFileSync(file, JSON.stringify(m))
JS
}
excuse x
ask gate "$(unit excuse)"
expect 1 'says too little' error
excuse 'this is a claim that only a person can judge'
ask gate "$(unit excuse)"
expect 1 'accepted on your word' ok
expect 1 'only a person can judge' ok
sed -i 's/^fn prepare/struct Unused { n: i64 }\n\nfn prepare/' "$work/excuse/unit.blood" # lines above the function
ask gate "$(unit excuse)"
expect 1 'accepted on your word' ok
sed -i 's/^    let sum = price \* count$/    let sum = count * price/' "$work/excuse/unit.blood" # the function itself
ask gate "$(unit excuse)"
expect 1 unfinished error
cat > "$source_root/bag.mjs" <<'JS'
export const bag = x => new Map([['a', new Set([x])]])
export const pattern = () => /x/
JS
bag() { printf '{"function":"%s","args":[%s]}\n' "$1" "$2" | node runner/node.mjs "$source_root/bag.mjs" 2>&1; }
[[ $(bag bag 1) == '{"$map":[["a",{"$set":[1]}]]}' && $(bag bag 1) != "$(bag bag 2)" ]] || { echo 'A Map loses its content' >&2; exit 1; }
if bag pattern 1 > "$log"; then echo 'A RegExp was written as JSON' >&2; exit 1; fi
grep -q 'cannot write RegExp' "$log"

echo '== the original must run the named source'
port stale '' 1,6p
ask record "$(unit stale)" compare "$(unit stale)"
expect 1 Recorded ok
expect 2 '0 differences' ok
cp -r "$work/stale" "$work/wrapped"
cp "$source_root/shipping.mjs" "$work/copy.mjs"
sed -i 's|../../source/shipping.mjs|../copy.mjs|' "$work/stale/manifest.json"
ask record "$(unit stale)" compare "$(unit stale)"
expect 2 '0 differences' ok
echo '// an older copy' >> "$work/copy.mjs"
ask compare "$(unit stale)" record "$(unit stale)"
expect 1 'does not run shipping.mjs' error
expect 2 'does not run shipping.mjs' error
# A runner that loads the source itself: accepted with the source as one more argument, but named in the report.
echo "import '../../runner/node.mjs'" > "$work/own.mjs"
node - "$work/wrapped/manifest.json" <<'JS'
const fs = require('node:fs')
const m = JSON.parse(fs.readFileSync(process.argv[2]))
m.original = ['node', '--no-warnings', '../own.mjs', '../../source/shipping.mjs']
fs.writeFileSync(process.argv[2], JSON.stringify(m))
JS
ask record "$(unit wrapped)" gate "$(unit wrapped)"
expect 2 'finished: full mutation score' ok
expect 2 'Check its runner by hand' ok
echo '// changed' >> "$work/own.mjs"
ask compare "$(unit wrapped)" record "$(unit wrapped)" compare "$(unit wrapped)"
expect 1 'program of the original changed' error
expect 3 '0 differences' ok

echo '== texts are varied enough to show a slip'
cat > "$source_root/notes.mjs" <<'JS'
export const plain = text => text.replace(/#[^\n]*/g, '')
JS
for name in notes slip; do # the slip also drops the line break after a remark
    ask new_port '{"unit":"'$name'","source":"notes.mjs","functions":["plain"],"types":"text -> text"}'
    expect 1 Created ok
    echo '{"function":"plain","args":["milk # fresh"]}' > "$work/$name/cases.jsonl"
    node - "$work/$name" <<'JS'
const fs = require('node:fs')
const unit = process.argv[2]
const m = JSON.parse(fs.readFileSync(unit + '/manifest.json'))
m.original = ['node', '../../../runner/node.mjs', '../../source/notes.mjs']
const text = { type: 'string', parts: ['a', ' ', '#', '\n'], maxLength: 8 }
m.generators = [{ function: 'plain', fields: { args: { type: 'list', minLength: 1, maxLength: 1, item: text } } }]
fs.writeFileSync(unit + '/manifest.json', JSON.stringify(m))
const code = fs.readFileSync(unit + '/unit.blood', 'utf8')
fs.writeFileSync(unit + '/unit.blood', code.replace(/fn handle_plain[^]*?\n}\n/, `fn handle_plain(input: std.json.Value) -> std.json.Value {
    let .Some(args) = input.get_view("args") else { return .Null }
    let .Some(first) = args.at_view(0) else { return .Null }
    let out = std.bytes.Bytes.new()
    let remark = false
    for c in std.bytes.of_str(first.as_str().unwrap_or("")) {
        if c == '#' { remark = true }
        if c == '\\n' { ${unit.endsWith('slip') ? 'if remark { remark = false; continue }' : 'remark = false'} }
        if !remark { out.push_byte(c) }
    }
    .Str(out.into_str_lossy())
}
`))
JS
done
cp -r "$work/notes" "$work/few"; sed -i 's/"parts":\[[^]]*]/"parts":["a"]/' "$work/few/manifest.json"
ask record "$(unit notes)" compare "$(unit notes)" fuzz "$(unit notes)" \
    record "$(unit slip)" compare "$(unit slip)" fuzz "$(unit slip)" record "$(unit few)" fuzz "$(unit few)"
for id in 2 5; do expect $id '1 cases, 0 differences' ok; done
expect 3 '3000 cases, 0 differences' ok
expect 6 differ error
expect 8 'only 9 different texts' error

echo '== reports are short and name the cause'
port other 's/{ 1295 }/{ 1299 }/' 1,6p; changed other
port gone '' 1,6p; sed -i 's/node\.mjs/gone.mjs/' "$work/gone/manifest.json"
port typo '' 1,6p; sed -i 's/"tolerance"/"tolerence"/' "$work/typo/manifest.json"
port text '' 1,1p; echo '{"function":oops}' >> "$work/text/cases.jsonl"
port broken 's/let sum = price \* count/let sum = price * cuont/; s/{ std.json.encode(a) }/{ std.json.encod(a) }/' 1,1p; changed broken
ask record "$(unit other)" compare "$(unit other)" record "$(unit gone)" record "$(unit typo)" record "$(unit text)" \
    record "$(unit broken)" compare "$(unit broken)" survey '{"path":"."}' survey '{"path":"shipping.mjs"}'
expect 2 'expected 1295 actual 1299' error
expect 3 'Cannot find module' error
expect 4 tolerence error
expect 5 'cases.jsonl line 2' error
expect 7 cuont error
expect 7 encod error
expect 8 'shipping.mjs 1K: shipping' ok
expect 9 'shipping:' ok

if command -v java kotlinc > /dev/null; then
    echo '== Kotlin functions are called by name'
    unset JAVA_TOOL_OPTIONS
    kotlin=kotlinc
    if command -v cygpath > /dev/null; then kotlin=kotlinc.bat; fi
    cat > "$source_root/Shipping.kt" <<'KT'
package demo

data class Order(val price: Int, val count: Int, val member: Boolean = false)

fun shipping(order: Order): Int {
    val sum = order.price * order.count
    if (order.member || sum >= 5000) return 0
    return if (order.count > 10) 1295 else 795
}
KT
    "$kotlin" -nowarn -include-runtime -d "$work/kotlin.jar" "$source_root/Shipping.kt" scripts/kotlin/Sample.kt
    call() { java -cp "$work/kotlin.jar" runner/Jvm.java sample.SampleKt sample.Shop sample.Till 2> "$log"; }
    call < scripts/kotlin/cases.jsonl | tr -d '\r' | diff - scripts/kotlin/answers.jsonl
    while IFS='|' read -r row why; do
        if call <<< "$row"; then echo "Accepted $row" >&2; exit 1; fi
        grep -qF "$why" "$log" || { echo "Expected: $why" >&2; cat "$log" >&2; exit 1; }
    done < scripts/kotlin/refused.txt
    ask new_port '{"unit":"kotlin","source":"Shipping.kt","functions":["shipping"],"types":"Order -> cents"}'
    expect 1 'runner/Jvm.java' ok
    cp demo/work/shipping/{unit.blood,main.blood,package.blood,cases.jsonl} "$work/kotlin/"
    node - "$work/kotlin/manifest.json" demo/work/shipping/manifest.json <<'JS'
const fs = require('node:fs')
const [file, like] = process.argv.slice(2)
const m = JSON.parse(fs.readFileSync(file))
m.original = ['java', '-cp', '../kotlin.jar', '../../../runner/Jvm.java', 'demo.ShippingKt']
m.runner_files = ['kotlin.jar']
m.generators = JSON.parse(fs.readFileSync(like)).generators
fs.writeFileSync(file, JSON.stringify(m))
JS
    ask record "$(unit kotlin)" gate "$(unit kotlin)" bench "$(unit kotlin)"
    expect 1 'Recorded 6' ok
    expect 2 'finished: full mutation score' ok
    expect 2 'Not shown that the original was built from Shipping.kt' ok
    expect 3 'Calculation only' ok
elif [ -n "${CI:-}" ]; then
    echo 'java and kotlinc are needed here' >&2; exit 1
else
    echo '== Kotlin: skipped, needs java and kotlinc'
fi

if [ -n "${PORT_NDK_CC:-}" ]; then
    echo '== Android library'
    ask android_build "$(unit right)"
    expect 1 'API 29' ok
fi
rm -r "$tmp"
echo 'All quick checks passed.'
