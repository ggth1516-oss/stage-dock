# StageDock

Native macOS dock, workspace, and window-staging utility (`com.studio.stagedock`).

## Build & Verify

From the `apple-apps` studio root:

```bash
./tooling/build-app.sh stage-dock --debug
swift run --package-path apps/stage-dock/macos \
  --cache-path "$HOME/Library/Caches/apple-studio/spm-cache" \
  --scratch-path "$HOME/Library/Caches/apple-studio/build/stage-dock" \
  StageDockVerify
swift test --package-path apps/stage-dock/macos \
  --cache-path "$HOME/Library/Caches/apple-studio/spm-cache" \
  --scratch-path "$HOME/Library/Caches/apple-studio/build/stage-dock"
```
