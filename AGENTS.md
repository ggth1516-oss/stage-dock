# StageDock (`stage-dock`)

- **Identity:** `StageDock`, bundle ID `com.studio.stagedock`, native macOS (Swift 6, SwiftUI, AppKit, arm64, macOS 13+).
- **Module Boundaries:**
  - `StageDockCore`: Config schema, zones, workspaces, layout math, persistence. Zero AppKit/SwiftUI UI dependencies.
  - `StageDockSystem`: Isolates macOS OS APIs (Accessibility `AXUIElement`, `CGWindowList`, `WindowGuard`, Dock control, previews).
  - `StageDockModules`: Out-of-process IPC module host (Unix socket, registry).
  - `StageDockUI`: Native SwiftUI + AppKit `NSPanel` UI (dock bar, popovers, overlays, settings).
  - `StageDockApp`: Executable entry point (`@main`, `AppDelegate`, wiring).
  - `StageDockVerify`: CLI verification executable.
- **Platform Rules:**
  - App Sandbox disabled (required for Accessibility, window management, and local IPC).
  - Never require SIP disabling.
  - Sign with local Keychain identity (`AppleApps Local Dev`) via `../../tooling/build-app.sh stage-dock`.
  - Always use external SwiftPM caches (`--cache-path "$HOME/Library/Caches/apple-studio/spm-cache"` and `--scratch-path "$HOME/Library/Caches/apple-studio/build/stage-dock"`). Zero `.build/` in `apps/stage-dock/`.
- **Dependencies:** `macos/Package.swift` uses dual-mode `apple-kit` resolution (local `../../../libs/apple-kit` in studio, GitHub fallback standalone).
