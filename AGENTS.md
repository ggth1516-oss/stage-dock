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

## UI & Settings Conventions

- Interactive previews must edit the clicked element inline/below on the same screen; never jump the user to another sidebar category on click.
- Keep each Settings page concise enough to avoid long vertical scrolling: split dense domains into focused sidebar sections and horizontal segmented sub-tabs.
- Do not split Settings into Basic vs. Advanced modes; attach inline `HelpTipButton` (`?`) popovers to technical options with plain-language explanations.
- Add every user-facing string to `StageDockL10n` (`L10nKey`) with both Polish and English translations.

## Architectural Invariants

- **Floating Islands Synthetic Blocks:** In `DockLayoutResolver`, when all visible user zones have `islandBackground == true`, synthesized blocks (`sys-left`, `sys-center`, `sys-right`, `ephemeral-modules`) must inherit `island: syntheticIsland` (`true`) so Liquid Glass does not render a double bar behind floating islands.
- **Verification Gate:** Run both `StageDockCoreTests` (`swift test`) and `StageDockVerify` (which checks schema defaults, full `StageDockL10n` PL/EN coverage, `WindowGuard`, and floating islands) before building.
