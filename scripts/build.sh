#!/usr/bin/env bash
cd "$(dirname "$0")/.."
. scripts/env.sh
mkdir -p build
cd server
blood pkg fetch
blood build port.main -o ../build/blood-port.exe

