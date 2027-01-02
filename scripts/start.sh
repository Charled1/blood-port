#!/usr/bin/env bash
set -euo pipefail
work=$(cd "${1:?workspace directory}" && pwd)
source_root=$(cd "${2:?source directory}" && pwd)
cd "$(dirname "$0")/.."
. scripts/env.sh
exec build/blood-port.exe "$(program_path "$work")" "$(program_path "$source_root")"
