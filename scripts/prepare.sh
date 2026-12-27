#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
src=$(cygpath -u "${CLAVENT:-../Clavent}")
cache=$(cygpath -u "${GRADLE_USER_HOME:-$HOME/.gradle}")/caches/modules-2/files-2.1
if [ -n "${JAVA_HOME:-}" ]; then export PATH="$(cygpath -u "$JAVA_HOME")/bin:$PATH"; fi
mkdir -p examples/local/dev/clavent/tools
cp -r "$src/futures/build/tmp/kotlin-classes/debug/dev/clavent/futures" examples/local/dev/clavent/
cp -r "$src/tools/build/tmp/kotlin-classes/debug/dev/clavent/tools/screen" examples/local/dev/clavent/tools/
cp "$cache"/org.jetbrains.kotlin/kotlin-stdlib/2.3.21/*/kotlin-stdlib-2.3.21.jar examples/local/
cp "$cache"/com.google.code.gson/gson/2.11.0/*/gson-2.11.0.jar examples/local/
cp "$src/engine/packages/plugin-guard/repeat-guard.js" examples/local/guard.mjs
cp runner/node.mjs examples/local/
javac -proc:none -cp 'examples/local;examples/local/*' -d examples/local runner/Oracle.java
