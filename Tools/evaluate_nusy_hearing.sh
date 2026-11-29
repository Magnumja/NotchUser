#!/bin/zsh
set -e
cd "${0:A:h}/.."
if [ "$#" -ne 1 ]; then
  echo 'Uso: zsh Tools/evaluate_nusy_hearing.sh /caminho/manifesto.json > resultado.json' >&2
  exit 1
fi
MANIFEST_PATH=${1:A}
BUILD_DIR=$(mktemp -d)
trap 'rm -rf "$BUILD_DIR"' EXIT
cp Tools/evaluate_nusy_hearing.swift "$BUILD_DIR/main.swift"
swiftc -O NusyAudioDSP.swift NusyAudioPreprocessor.swift NusyWakeWordEngine.swift "$BUILD_DIR/main.swift" -o "$BUILD_DIR/evaluate"
"$BUILD_DIR/evaluate" "$MANIFEST_PATH"
