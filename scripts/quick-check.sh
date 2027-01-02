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
cat > "$source_root/bag.mjs" <<'JS'
export const bag = x => new Map([['a', new Set([x])]])
export const pattern = () => /x/
JS
bag() { printf '{"function":"%s","args":[%s]}\n' "$1" "$2" | node runner/node.mjs "$source_root/bag.mjs" 2>&1; }
[[ $(bag bag 1) == '{"$map":[["a",{"$set":[1]}]]}' && $(bag bag 1) != "$(bag bag 2)" ]] || { echo 'A Map loses its content' >&2; exit 1; }
if bag pattern 1 > "$log"; then echo 'A RegExp was written as JSON' >&2; exit 1; fi
grep -q 'cannot write RegExp' "$log"

echo '== reports are short and name the cause'
port other 's/{ 1295 }/{ 1299 }/' 1,6p; changed other
port gone '' 1,6p; sed -i 's/node\.mjs/gone.mjs/' "$work/gone/manifest.json"
port typo '' 1,6p; sed -i 's/"tolerance"/"tolerence"/' "$work/typo/manifest.json"
port text '' 1,1p; echo '{"function":oops}' >> "$work/text/cases.jsonl"
ask record "$(unit other)" compare "$(unit other)" record "$(unit gone)" record "$(unit typo)" record "$(unit text)"
expect 2 'expected 1295 actual 1299' error
expect 3 'Cannot find module' error
expect 4 tolerence error
expect 5 'cases.jsonl line 2' error

if [ -n "${PORT_NDK_CC:-}" ]; then
    echo '== Android library'
    ask android_build "$(unit right)"
    expect 1 'API 29' ok
fi
rm -r "$tmp"
echo 'All quick checks passed.'
