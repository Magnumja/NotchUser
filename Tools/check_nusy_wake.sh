#!/bin/zsh
# Exercise the production acoustic detector using local synthetic speech. No microphone or LLM.
set -eu
cd "${0:A:h}/.."
scratch=$(mktemp -d)
trap 'rm -rf "$scratch"' EXIT
cp Tools/benchmark_nusy_spoken.swift "$scratch/main.swift"
swiftc -O NusyAudioDSP.swift NusyWakeWordEngine.swift "$scratch/main.swift" -o "$scratch/check"
"$scratch/check" "$@"
