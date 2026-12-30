#!/bin/sh

set -e

cd "$(dirname "$0")"

# Download the default bundled model
# This model will be included in the app bundle and used as the default
# Additional models can be downloaded at runtime to ~/.whispertron/models/
mkdir -p whispertron/models/
MODEL="ggml-small.en-q5_1"

FILE_PATH="whispertron/models/model.bin"
if [ -f "$FILE_PATH" ]; then
    echo "Whisper model already downloaded."
else
    echo "Downloading bundled model: $MODEL"
    curl -L -o "$FILE_PATH" "https://huggingface.co/ggerganov/whisper.cpp/resolve/main/$MODEL.bin?download=true"
fi

WHISPER_VERSION="b5130"

FILE_PATH="whisper-$WHISPER_VERSION-xcframework.zip"
if [ -f "$FILE_PATH" ] && [ -d whisper_xcframework ]; then
    echo "Whisper framework already downloaded."
else
    echo "Downloading whisper framework: $WHISPER_VERSION"
    curl -L -o "$FILE_PATH" "https://github.com/ggml-org/whisper.cpp/releases/download/$WHISPER_VERSION/$FILE_PATH"
    rm -rf whisper_xcframework
    unzip -q -d whisper_xcframework "$FILE_PATH"
fi

TINYASR_VERSION="c2e03f26442ab2e4b9e14c3919a85eede2f86d84"

if [ "$(git -C tinyasr rev-parse --verify --quiet HEAD 2>/dev/null)" = "$TINYASR_VERSION" ]; then
    echo "tinyasr already downloaded."
else
    echo "Downloading tinyasr: $TINYASR_VERSION"
    rm -rf tinyasr
    git init -q tinyasr
    git -C tinyasr sparse-checkout set --no-cone /src/ /include/ /Cargo.toml /models/silero_vad.onnx.gz /models/tinylid.bin.gz
    git -C tinyasr fetch -q --depth 1 --filter=blob:none https://github.com/dkaraush/tinyasr.git "$TINYASR_VERSION"
    git -C tinyasr checkout -q FETCH_HEAD
fi

gunzip -c tinyasr/models/silero_vad.onnx.gz > whispertron/models/silero_vad.onnx
gunzip -c tinyasr/models/tinylid.bin.gz > whispertron/models/tinylid.bin
cat > tinyasr/include/module.modulemap <<EOF
module tinyasr {
  header "tinyasr.h"
  header "tinylid.h"
  link "tinyasr"
  export *
}
EOF
(cd tinyasr && cargo build --release --features c-api --target aarch64-apple-darwin)

xcodebuild -project whispertron.xcodeproj -scheme whispertron -configuration Release -derivedDataPath build build ARCHS=arm64

echo "you'll probably need to reset accessibility permissions before the build will work:"
echo ""
echo "    tccutil reset Accessibility com.glyphack.whispertron"
echo ""
echo "then try running:"
echo ""
echo "    open build/Build/Products/Release/whispertron.app"
echo ""
echo "or copy to your app folder for usage:"
echo ""
echo "    ditto build/Build/Products/Release/whispertron.app /Applications/whispertron.app"
