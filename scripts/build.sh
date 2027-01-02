#!/usr/bin/env bash
cd "$(dirname "$0")/.."
. scripts/env.sh
mkdir -p build
# The driver links Android libraries, which only a Windows host can build.
[ -z "${PORT_NDK_CC:-}" ] || (cd driver && blood build driver.main -o ../build/ndk.exe)
cd server
blood pkg fetch
blood build port.main -o ../build/blood-port.exe

