#!/bin/zsh
# Builds the bundled speech engine into OUTPUT: prism-transcribe, libCTranscribe.dylib and their licenses.
#
#   OUTPUT=/some/folder scripts/build-engine.sh
#
# transcribe.cpp is MIT licensed. Its universal macOS build is downloaded once from the pinned release, checked
# against the pinned SHA-256 and kept in the scratch folder. Only the packaged app contains it: `swift build` and
# `swift test` need no download.
set -euo pipefail
cd "${0:A:h}/.."

ENGINE_VERSION=0.6.0
ENGINE_SHA256=f28118bb9223a5165319fff039af5ba0c8d645b55840ea9644c7d9ca88363ccd
SCRATCH=${SCRATCH:-.build}
OUTPUT=${OUTPUT:-$SCRATCH/engine/app}
CACHE="$SCRATCH/engine/$ENGINE_VERSION"
ARCHIVE="$CACHE/TranscribeCpp.xcframework.zip"

checksum() { [[ -f "$ARCHIVE" && "$(shasum -a 256 "$ARCHIVE" | cut -d ' ' -f 1)" == "$ENGINE_SHA256" ]] }

mkdir -p "$CACHE" "$OUTPUT"
if ! checksum; then
  curl --fail --location --silent --show-error --retry 3 --output "$ARCHIVE" \
    "https://github.com/handy-computer/transcribe.cpp/releases/download/v$ENGINE_VERSION/TranscribeCpp.xcframework.zip"
  checksum || { rm -f "$ARCHIVE"; echo "The speech engine download does not match its pinned checksum." >&2; exit 1; }
fi
rm -rf "$CACHE/unpacked"
ditto -x -k "$ARCHIVE" "$CACHE/unpacked"
XCFRAMEWORK="$CACHE/unpacked/TranscribeCpp.xcframework"
SLICE="$XCFRAMEWORK/macos-arm64_x86_64"

# A plain dylib instead of the framework: the updater archive must not contain symbolic links.
cp "$SLICE/CTranscribe.framework/Versions/A/CTranscribe" "$OUTPUT/libCTranscribe.dylib"
install_name_tool -id @rpath/libCTranscribe.dylib "$OUTPUT/libCTranscribe.dylib" 2>/dev/null
clang -O2 -Wall -Wextra -Werror -arch arm64 -arch x86_64 -mmacosx-version-min=14.0 \
  -F "$SLICE" -Wl,-rpath,@executable_path/../Frameworks -Wl,-rpath,@executable_path \
  Support/transcribe-engine/main.c "$OUTPUT/libCTranscribe.dylib" -o "$OUTPUT/prism-transcribe"
strip -x "$OUTPUT/prism-transcribe"
mkdir -p "$OUTPUT/licenses"
for license in "" .ggml .miniz .silero_vad; do
  cp "$XCFRAMEWORK/LICENSE$license" "$OUTPUT/licenses/LICENSE-transcribe.cpp${license/#./-}.txt"
done
codesign --force --sign - --timestamp=none "$OUTPUT/libCTranscribe.dylib" "$OUTPUT/prism-transcribe" 2>/dev/null
