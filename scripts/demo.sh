#!/usr/bin/env bash
# Records the small JavaScript original in demo/source, then asks the gate whether the Blood version matches it.
set -euo pipefail
cd "$(dirname "$0")/.."
[ -x build/blood-port.exe ] || bash scripts/build.sh
log=build/demo.log
{
    echo '{"jsonrpc":"2.0","id":0,"method":"initialize","params":{"protocolVersion":"2025-11-25","capabilities":{},"clientInfo":{"name":"demo","version":"1"}}}'
    echo '{"jsonrpc":"2.0","method":"notifications/initialized"}'
    id=0
    for tool in record compare fuzz gate; do
        id=$((id+1))
        printf '{"jsonrpc":"2.0","id":%s,"method":"tools/call","params":{"name":"%s","arguments":{"unit":"shipping"}}}\n' "$id" "$tool"
    done
} | bash scripts/start.sh demo/work demo/source > "$log"
tail -n +2 "$log"
grep '"id":4' "$log" | grep -q 'finished: full mutation score' && ! grep -q '"isError":true' "$log" || { echo "The demo did not finish." >&2; exit 1; }
echo "The Blood version matches the original."
