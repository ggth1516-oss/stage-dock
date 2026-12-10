# StageDock Architecture

StageDock is organized as a Swift 6 SwiftPM package in `macos/Package.swift` with 6 targets and 1 unit-test target:

1. **`StageDockCore`** — Pure Swift domain layer: config schema, zones, workspaces, layout math, and persistence. Zero AppKit or SwiftUI dependencies.
2. **`StageDockSystem`** — macOS system integration layer: Accessibility (`AXUIElement`), `CGWindowList`, `WindowGuard`, Dock control, and window previews (backed by `MacSystemKit`).
3. **`StageDockModules`** — Out-of-process IPC module host: Unix domain socket transport and module registry (backed by `LocalIPCKit`).
4. **`StageDockUI`** — Presentation layer: native SwiftUI views and AppKit `NSPanel` surfaces for the dock bar, popovers, overlays, and settings (backed by `AppShellKit`, `FloatingPanelKit`, and `DesignTokens`).
5. **`StageDockApp`** — Executable macOS app entry point (`@main`, `AppDelegate`, dependency wiring).
6. **`StageDockVerify`** — Headless CLI verification executable for automated sanity checks.
7. **`StageDockCoreTests`** — Unit tests for `StageDockCore`.
