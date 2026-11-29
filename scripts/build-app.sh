#!/bin/bash
# Builds ANTS.app. Run this on a Mac with Xcode Command Line Tools.
set -euo pipefail

if [[ "$(uname -s)" != "Darwin" ]]; then
  echo "ANTS.app has to be built on a Mac." >&2
  exit 1
fi

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"

ARCH="$(uname -m)"
SDK="$(xcrun --show-sdk-path)"
xcrun swift build -c release
BIN_PATH="$(xcrun swift build -c release --show-bin-path)"

MODULE_DIR="$BIN_PATH"
if [[ ! -f "$MODULE_DIR/ANTSCore.swiftmodule" ]]; then
  found="$(find "$ROOT/.build" -name 'ANTSCore.swiftmodule' -print -quit)"
  if [[ -z "$found" ]]; then
    echo "Could not find ANTSCore.swiftmodule after swift build." >&2
    exit 1
  fi
  MODULE_DIR="$(dirname "$found")"
fi

APP="$ROOT/ANTS.app"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS"
cp "$ROOT/scripts/Info.plist" "$APP/Contents/Info.plist"

xcrun swiftc -O -parse-as-library \
  -sdk "$SDK" \
  -target "${ARCH}-apple-macosx13.0" \
  -I "$MODULE_DIR" \
  -L "$BIN_PATH" \
  -lANTSCore \
  -framework AppKit \
  -framework SwiftUI \
  -framework IOKit \
  -framework ServiceManagement \
  -framework CoreGraphics \
  -o "$APP/Contents/MacOS/ANTS" \
  "$ROOT"/App/*.swift

codesign --force --sign - "$APP"
echo "Built $APP"
