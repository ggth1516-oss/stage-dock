#!/usr/bin/env bash
set -euo pipefail

APP_BUNDLE="${1:?missing app bundle path}"
APP_DIR="${APP_DIR:-$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)}"
BUILD_CONFIG="${BUILD_CONFIG:-debug}"

BIN_DIR="$(swift build \
  -c "$BUILD_CONFIG" \
  --package-path "$APP_DIR/macos" \
  --cache-path "$HOME/Library/Caches/apple-studio/spm-cache" \
  --scratch-path "$HOME/Library/Caches/apple-studio/build/stage-dock" \
  --show-bin-path)"

RESOURCES_DIR="$APP_BUNDLE/Contents/Resources"
mkdir -p "$RESOURCES_DIR"

shopt -s nullglob
for bundle in "$BIN_DIR"/*.bundle; do
  cp -R "$bundle" "$RESOURCES_DIR/"
done
