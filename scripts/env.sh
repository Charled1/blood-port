set -euo pipefail
if [ -n "${BLOOD_CACHE_DIR:-}" ]; then mkdir -p "$BLOOD_CACHE_DIR"; fi # must be outside this folder; Blood picks one when unset
lack() { printf '%s\n' "$@" >&2; exit 1; }
# Windows has two spellings of a path, one for Bash and one for programs. Elsewhere they are the same.
if command -v cygpath > /dev/null; then
    bash_path() { cygpath -u "$1"; }
    program_path() { cygpath -am "$1"; }
else
    bash_path() { realpath -m "$1"; }
    program_path() { realpath -m "$1"; }
fi
if [ -z "${BLOOD_HOME:-}" ] && [ -d build/blood/bin ]; then BLOOD_HOME=$PWD/build/blood; fi # where install-blood.sh puts it
if [ -n "${BLOOD_HOME:-}" ]; then export PATH="$(bash_path "$BLOOD_HOME")/bin:$PATH"; fi
if [ -n "${JAVA_HOME:-}" ]; then export PATH="$(bash_path "$JAVA_HOME")/bin:$PATH"; fi
blood --version | grep -q '^blood 0\.0\.24 ' || lack 'Blood 0.0.24 was not found.' 'Run scripts/install-blood.sh, or set BLOOD_HOME to the folder of a Blood 0.0.24 you have.'
if command -v cygpath > /dev/null; then
    : "${NDK_VERSION:=28.2.13676358}"
    export ANDROID_NDK_HOME="$(cygpath -m "${ANDROID_HOME:-$HOME/Android/Sdk}")/ndk/$NDK_VERSION"
    NDK=$ANDROID_NDK_HOME
    . scripts/windows-link.sh
    export PORT_NDK_CC="$(cygpath -m "$PWD/build/ndk.exe")"
fi
