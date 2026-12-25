#!/usr/bin/env bash
set -euo pipefail

APP_BUNDLE="${1:?missing app bundle path}"
APP_DIR="${APP_DIR:-$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)}"
APP_ID="${APP_ID:-stage-dock}"
BUILD_CONFIG="${BUILD_CONFIG:-debug}"
SPM_CACHE_DIR="${SPM_CACHE_DIR:-$HOME/Library/Caches/apple-studio/spm-cache}"
SPM_SCRATCH_BASE="${SPM_SCRATCH_BASE:-$HOME/Library/Caches/apple-studio/build}"
SCRATCH_PATH="$SPM_SCRATCH_BASE/$APP_ID"

BIN_DIR="$(swift build \
  -c "$BUILD_CONFIG" \
  --package-path "$APP_DIR/macos" \
  --cache-path "$SPM_CACHE_DIR" \
  --scratch-path "$SCRATCH_PATH" \
  --show-bin-path)"

RESOURCES_DIR="$APP_BUNDLE/Contents/Resources"
mkdir -p "$RESOURCES_DIR"

shopt -s nullglob
for bundle in "$BIN_DIR"/*.bundle; do
  bundle_name="$(basename "$bundle")"
  rm -rf "$RESOURCES_DIR/$bundle_name"
  cp -R "$bundle" "$RESOURCES_DIR/$bundle_name"
done
