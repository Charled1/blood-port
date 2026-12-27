#!/usr/bin/env bash
set -euo pipefail
work=$(cygpath -am "${1:?workspace directory}")
source_root=$(cygpath -am "${2:?source directory}")
cd "$(dirname "$0")/.."
. scripts/env.sh
exec build/blood-port.exe "$work" "$source_root"
