#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
SECONDS=0
bash scripts/build.sh
bash scripts/prepare.sh
. scripts/env.sh
pids=()
for folder in server examples/{indicators,hash,limits}; do
    (cd "$folder"; blood check; blood lint; blood test --engine vm) &
    pids+=("$!")
done
for pid in "${pids[@]}"; do wait "$pid"; done
(cd driver; blood check; blood lint)
src=$(cygpath -am "${CLAVENT:-../Clavent}")
tmp=$(mktemp -d build/check.XXXXXX)
echo "Protocol evidence in $tmp"
init() {
    echo '{"jsonrpc":"2.0","id":0,"method":"initialize","params":{"protocolVersion":"2025-11-25","capabilities":{},"clientInfo":{"name":"proof","version":"1"}}}'
    echo '{"jsonrpc":"2.0","method":"notifications/initialized"}'
}
call() { printf '{"jsonrpc":"2.0","id":%s,"method":"tools/call","params":{"name":"%s","arguments":%s}}\n' "$1" "$2" "$3"; }
unit() { call "$1" "$2" "{\"unit\":\"$3\"}"; }
expect() {
    local line
    line=$(grep -F "\"id\":$1}" "$log") || { echo "missing id $1"; exit 1; }
    [[ $line == *"$2"* ]] || { echo "$line"; exit 1; }
    if [[ ${3:-ok} == error ]]; then [[ $line == *'"isError":true'* ]]; else [[ $line != *'"isError":true'* ]]; fi
}
log="$tmp/examples.log"
{
    init
    id=0
    for u in indicators hash limits; do
        for op in record compare fuzz bench mutation android_build; do
            id=$((id+1))
            unit "$id" "$op" "$u"
        done
    done
} | build/blood-port.exe examples "$src" | tee "$log"
for id in 0 6 12; do
    expect $((id+1)) Recorded
    expect $((id+2)) '0 differences'
    expect $((id+3)) '0 differences'
    expect $((id+4)) "Calculation only"
    expect $((id+5)) 'sample only'
    expect $((id+6)) 'API 29'
done
for u in indicators hash limits; do
    "$LLVM/llvm-readelf" -hn "examples/$u/libunit.so" > "$tmp/$u.elf"
    grep -q AArch64 "$tmp/$u.elf"
    grep -q 'description data: 1d 00 00 00' "$tmp/$u.elf"
    "$LLVM/llvm-nm" -D "examples/$u/libunit.so" | grep ' T port_'
done
log="$tmp/tools.log"
{
    init
    echo '{"jsonrpc":"2.0","id":1,"method":"tools/list"}'
    call 2 guide '{}'
    call 3 survey '{"path":"engine/packages/plugin-guard"}'
    call 4 new_port '{"unit":"draft","source":"engine/packages/plugin-guard/repeat-guard.js","functions":["normalize"],"types":"object"}'
    unit 5 gate draft
    unit 10 mutation draft
    call 6 survey '{"path":"../outside"}'
    unit 7 record ../outside
    call 8 bench '{"unit":1}'
    call 9 new_port '{"unit":"draft","source":"../outside","functions":["x"],"types":"number"}'
} | build/blood-port.exe "$tmp" "$src" > "$log"
expect 1 android_build
expect 2 Kotlin
expect 3 sanitizeGuardLimits
expect 4 Created
expect 5 'no cases' error
expect 5 'stub' error
expect 10 "missing generator" error
expect 6 unsafe error
expect 7 invalid error
expect 8 invalid error
expect 9 unsafe error
(cd "$tmp/draft"; blood check; blood lint)
# The manifests list these runner files, and every command on them checks that they are there.
cp -r examples/local "$tmp/"
# Refuse to reuse a recording after edits to the pinned source or input.
mkdir "$tmp/stale" "$tmp/missing" "$tmp/edited"
for d in stale missing edited; do cp examples/hash/{*.blood,*.json,*.jsonl} "$tmp/$d/"; done
sed -i 's/"sha256": "[a-z0-9]*"/"sha256": "changed"/' "$tmp/stale/manifest.json"
sed -i 's/^    "distance",/    "uncovered","distance",/' "$tmp/missing/manifest.json"
head -1 examples/hash/cases.jsonl >> "$tmp/edited/cases.jsonl"
log="$tmp/refusals.log"
{ init; unit 1 gate stale; unit 2 gate missing; unit 3 gate edited; } | build/blood-port.exe "$tmp" "$src" > "$log"
expect 1 'source hash changed' error
expect 2 'no cases for uncovered' error
expect 3 'inputs or command changed' error
# The Rust adapter deliberately accepts one compact shape.
if command -v rustc >/dev/null; then
    mkdir "$tmp/rust"
    rustc "+${RUST_TOOLCHAIN:-stable-x86_64-pc-windows-gnu}" runner/square.rs -o "$tmp/rust/square.exe"
    sha=$(sha256sum runner/square.rs | cut -d' ' -f1)
    sed -e 's|"source": ".*"|"source": "square.rs"|' -e "s/\"sha256\": \".*\"/\"sha256\": \"$sha\"/" \
        -e '/"functions": \[/,/\],/c\  "functions": ["square"],' \
        -e '/"original": \[/,/\],/c\  "original": ["./square.exe"],' examples/hash/manifest.json > "$tmp/rust/manifest.json"
    printf '%s\n' '{"function":"square","n":-7}' '{"function":"square","n":9999999999999999}' '{"function":"square","n":3}' > "$tmp/rust/cases.jsonl"
    log="$tmp/rust.log"
    { init; unit 1 record rust; } | build/blood-port.exe "$tmp" runner > "$log"
    expect 1 'Recorded 3'
    grep -q '"answers":"49.*RunnerCrash.*9' "$tmp/rust/recording.json"
fi
# Use unchanged recordings and separate directories so no example is edited.
mutant() {
    mkdir "$tmp/$1"
    cp examples/"$2"/{*.blood,*.json,*.jsonl} "$tmp/$1/"
    sed -i "$3" "$tmp/$1/unit.blood"
    ! cmp -s "examples/$2/unit.blood" "$tmp/$1/unit.blood"
}
mutant seed indicators 's/prev = 0.0f64/prev = 1.0f64/'
mutant warmup indicators 's/i + 1 < c.period { result/i + 1 <= c.period { result/'
mutant flat indicators 's/{ 50.0 }/{ 51.0 }/'
mutant mean hash 's/avg\[i\] >= mean/avg[i] > mean/'
mutant distance hash 's/distance(a,b) <= 6/distance(a,b) < 6/'
mutant m1 indicators 's/0\.000001/0.0001/'
mutant m2 indicators 's/n < 22/n < 21/'
mutant m3 indicators 's/n-c.period }/n-c.period+1 }/'
mutant m4 indicators 's/larger((high\[i\]-last).abs(),(low\[i\]-last).abs())/(high[i]-last).abs()/'
mutant m5 indicators 's/e\[n-3\]/e[n-2]/'
mutant m6 indicators 's/i + 1 < c.period || i + 1 < c.slow/i + 1 < c.slow/'
declare -A method
for u in m1 m2 m3 m5 m6; do method[$u]=fuzz; done
while IFS=$'\t' read -r fault unit_name tool before after; do
    mkdir "$tmp/$fault"
    cp examples/"$unit_name"/{*.blood,*.json,*.jsonl} "$tmp/$fault/"
    awk -v old="$before" -v new="$after" '$0 == old { $0=new; changed++ } { print } END { if(changed != 1) exit 1 }' \
        "examples/$unit_name/unit.blood" > "$tmp/$fault/unit.blood"
    method[$fault]=$tool
done < scripts/faults.tsv
# Exercise server-side splitting on a 5.4 MB request using real JVM answers.
mkdir "$tmp/large"
cp examples/hash/manifest.json "$tmp/large/"
for _ in {1..6}; do
    printf '{"function":"distance","a":"0","b":"1","ma":1,"mb":0,"padding":"%0900000d"}\n' 0
done > "$tmp/large/cases.jsonl"
log="$tmp/batches.log"
{ init; unit 1 record large; } | build/blood-port.exe "$tmp" "$src" > "$log"
expect 1 'Recorded 6'
grep -q 'IllegalArgumentException' examples/indicators/recording.json
grep -q '"answers":"1' "$tmp/large/recording.json"
regression() {
    local u=$1 slot=$2 log="$tmp/$1.log"
    mkdir -p "$tmp/$slot"
    cp "$tmp/$u"/{*.blood,*.json,*.jsonl} "$tmp/$slot/"
    { init; unit 1 "${method[$u]:-compare}" "$slot"; if [[ $u == b5 ]]; then unit 2 fuzz "$slot"; fi; } | build/blood-port.exe "$tmp" "$src" > "$log"
    expect 1 'shortest input' error
    expect 1 'actual ' error
    if [[ $u == b5 ]]; then
        expect 2 'input ' error
        expect 2 'RunnerCrash' error
    fi
    printf '%s ' "$u"
    grep -F '"id":1}' "$log" | cut -c1-225
}
for group in 'seed warmup flat mean' 'distance m1 m2 m3' 'm4 m5 m6 a1' 'a2 a3 a4 a5' 'b1 b2 b3 b4' 'b5 b6 c1 c2' 'c3 c4 c5'; do
    pids=()
    for u in $group; do regression "$u" "slot${#pids[@]}" & pids+=("$!"); done
    for pid in "${pids[@]}"; do wait "$pid"; done
done
echo "All protocol and mutation checks passed in ${SECONDS}s."
