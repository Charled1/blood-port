#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
SECONDS=0
bash scripts/build.sh
bash scripts/prepare.sh
. scripts/env.sh
src=$(cygpath -am "${CLAVENT:-../claude-phone-master}")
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

log="$tmp/full.log"
{
    init
    id=0
    for u in hash limits indicators; do
        for op in record gate; do
            id=$((id+1))
            unit "$id" "$op" "$u"
        done
    done
} | build/blood-port.exe examples "$src" | tee "$log"
echo "Full gate time ${SECONDS}s"
for id in 1 3 5; do
    expect "$id" Recorded
    expect "$((id+1))" 'finished: full mutation score'
done
