set -euo pipefail
if [ -n "${BLOOD_CACHE_DIR:-}" ]; then mkdir -p "$BLOOD_CACHE_DIR"; fi # must be outside this folder; Blood picks one when unset
if [ -n "${BLOOD_HOME:-}" ]; then export PATH="$(cygpath -u "$BLOOD_HOME")/bin:$PATH"; fi
: "${NDK_VERSION:=28.2.13676358}"
export ANDROID_NDK_HOME="$(cygpath -m "${ANDROID_HOME:-$HOME/Android/Sdk}")/ndk/$NDK_VERSION"
NDK=$ANDROID_NDK_HOME
lack() { printf '%s\n' "$@" >&2; exit 1; }
blood --version | grep -q '^blood 0\.0\.24 ' || lack 'Blood 0.0.24 was not found.' 'Get it from https://github.com/anomalyco/blood/releases and set BLOOD_HOME to its folder.'
if [ -n "${JAVA_HOME:-}" ]; then export PATH="$(cygpath -u "$JAVA_HOME")/bin:$PATH"; fi
. scripts/windows-link.sh
export PORT_NDK_CC="$(cygpath -m "$PWD/build/ndk.exe")"
