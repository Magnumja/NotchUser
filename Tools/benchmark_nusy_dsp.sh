#!/bin/zsh
set -e
cd "${0:A:h}/.."
BUILD_DIR=$(mktemp -d)
trap 'rm -rf "$BUILD_DIR"' EXIT
cp Tools/benchmark_nusy_dsp.swift "$BUILD_DIR/main.swift"
swiftc -O NusyAudioDSP.swift NusyWakeWordEngine.swift "$BUILD_DIR/main.swift" -o "$BUILD_DIR/bench"
"$BUILD_DIR/bench"
