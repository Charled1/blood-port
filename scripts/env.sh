set -euo pipefail
export BLOOD_CACHE_DIR="${BLOOD_CACHE_DIR:-E:/blood-tools/blood-port-build/cache}"
mkdir -p "$BLOOD_CACHE_DIR"
export PATH="$(cygpath -u "${BLOOD_HOME:-E:/blood-tools/blood-0.0.24}")/bin:$PATH"
export ANDROID_NDK_HOME="$(cygpath -m "${ANDROID_HOME:-$HOME/Android/Sdk}")/ndk/${NDK_VERSION:-28.2.13676358}"
NDK=$ANDROID_NDK_HOME
lack() { printf '%s\n' "$@" >&2; exit 1; }
blood --version | grep -q '^blood 0\.0\.24 ' || lack 'Expected Blood 0.0.24'
export PATH="$(cygpath -u "${JAVA_HOME:-$HOME/Android/jdk}")/bin:$PATH"
. scripts/windows-link.sh
export PORT_NDK_CC="$(cygpath -m "$PWD/build/ndk.exe")"
