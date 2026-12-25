<p align="center">
  <img src="assets/AppIcon.png" alt="StageDock icon" width="128" height="128" />
</p>

<h1 align="center">StageDock</h1>

<p align="center">
  A native Swift 6.0 macOS Dock replacement built for 120Hz ProMotion &amp; low memory footprint.
</p>

<p align="center">
  <a href="https://www.apple.com/macos/"><img src="https://img.shields.io/badge/macOS-13%2B-111827?logo=apple&logoColor=white" alt="macOS 13+" /></a>
  <a href="https://www.swift.org/"><img src="https://img.shields.io/badge/Swift-6.0-F05138?logo=swift&logoColor=white" alt="Swift 6.0" /></a>
  <a href="https://support.apple.com/en-us/116943"><img src="https://img.shields.io/badge/Arch-Apple%20Silicon-0F172A" alt="Apple Silicon" /></a>
  <a href="LICENSE"><img src="https://img.shields.io/badge/License-MIT-22C55E" alt="License: MIT" /></a>
</p>

---

## Preview

<!-- Replace with docs/demo.gif or docs/screenshot.png -->
<p align="center">
  <em>Screenshots and demo GIF coming soon.</em>
</p>

---

## Why StageDock?

Most alternative macOS docks either trade native responsiveness for Electron/WebView overhead or lock core workflow features behind closed-source licensing. StageDock is written directly in Swift 6, AppKit, and SwiftUI using floating `NSPanel` surfaces, GPU-mipmapped `CALayer` icons, and off-main-actor Accessibility IPC. The result is a modular, inspectable dock and window-staging utility that stays fast, crisp on both 1× external monitors and 2× Retina displays, and light on memory.

## Features

### Dock Bar & Appearance
- **Flexible Block & Zone Layout:** Organize pinned apps, running apps, workspaces, app folders, disk folders, Shelf, Trash, and module tiles into customizable zones with fixed or flexible spacers.
- **Multi-Edge & Multi-Display Support:** Place the dock on the bottom, top, left, or right edge with per-display overrides and selective display visibility.
- **Native Materials & Themes:** Liquid Glass (`glassEffect` on macOS 26+ with `NSVisualEffectView` fallback on earlier releases), Solid, and OLED styles, plus Floating Islands mode, blur radius, opacity, corner radius, monochrome mode (with color-on-hover), and automatic contrast.
- **Sharp 1× & 2× Icon Pipeline:** Exact-pixel sRGB icon rendering keyed by display `backingScaleFactor`, GPU-mipmapped (`trilinear`) `CALayer` scaling during magnification, and per-app/folder/workspace custom icons (default, Phosphor glyphs, or PNG/JPG/SVG images with optional tinting).
- **Indicators & Grouping:** Configurable running indicators (`dots`, `pills`, `underline`, `windowsBackground`, `none`), active-app highlights (`pill`, `border`, `glow`, `lift`), unread Dock badges (`AXStatusLabel`), and `byApp` or `perWindow` grouping.
- **Auto-Hide & Overflow:** Always-visible, smart Intellihide (suppressed while anchored popovers are open), and always-auto-hide modes with configurable reveal delay, plus `autoShrink`, `scroll`, and `chevron` overflow behaviors.
- **Drag-and-Drop Workflows:** Reorder pinned items, drag external apps to pin, drop files onto app icons to open them, drop onto Trash to move files to Trash, and drop onto the Shelf to stage them.
- **Optional Native Dock Hiding:** Toggle hiding/restoring the built-in macOS Dock and import its current layout through the interactive first-run setup wizard.

### Window Management & Workspaces
- **Window Previews:** Hover or click running apps for live `ScreenCaptureKit` thumbnails (scaled to host display density), quick focus/minimize/close actions, and one-click tiling (`leftHalf`, `rightHalf`, `maximize`, `moveToNextDisplay`).
- **Workspaces:** Group apps into named workspace pills with automatic layouts (`50/50`, `60/40`, `3 columns`), normalized `savedFrames` capture/restore, solo mode, and group focus.
- **3-Mode Window Locking:** Toggle `lockPosition`, `softPin`, or `livePiP` (floating `ScreenCaptureKit` Picture-in-Picture panel) per window.
- **Window Guard:** Keeps managed windows clear of reserved dock edges across all four screen sides, with automatic Accessibility trust recovery.

### Productivity Tools & Overlays
- **Persistent Shelf & Clipboard History:** Stage files across restarts with AppKit `NSDraggingSource` drag-out, QuickLook preview, AirDrop sharing, shake-while-dragging summon, screenshot capture monitoring, and clipboard history that filters transient/concealed/auto-generated pasteboard items.
- **App & Disk Folders:** Curated app collections and live disk directory popovers with grid/list modes, sorting, filtering, and QuickLook previews.
- **Global Shortcuts & Overlays:** Customizable hotkeys (via `KeyboardShortcuts`) for Window Switcher (`⌥Tab`), Command Palette (`⌥Space`), App Launcher Grid, Shelf toggle, and StageDock/native Dock visibility toggles.
- **Native Settings & Localization:** Searchable sidebar Settings (`Bar Studio`, `Displays & Behavior`, `Workspace Tools`, `Shortcuts`, `System & Add-ons`) with live preview, JSON config import/export, Launch at Login (`SMAppService`), and English/Polish localization (`StageDockL10n`).

### Out-of-Process Module Host
- **Unix Domain Socket IPC:** Host lightweight and companion modules outside the main process with `ping`, `registerModule`, `updateTile`, `presentPopover`, `openCompanion` anchor handshakes, `ephemeralTile` (with TTL), `registerSpotlightItems`, and `actionInvoked` notifications.
- **Declarative Popovers & Verified Registry:** Render module popovers natively from IPC schemas, fetch manifests from a configurable registry URL, verify downloads via SHA-256, and optionally install declared Homebrew dependencies.

## Requirements

- **macOS:** 13.0 (Ventura) or later *(uses native `glassEffect` styling automatically on macOS 26+)*
- **Architecture:** Apple Silicon (`arm64`)
- **Toolchain:** Swift 6.0+ / Xcode Command Line Tools (`xcode-select --install`) — full `Xcode.app` is **not** required

## Building from Source

### Standalone Clone

StageDock depends on [`apple-kit`](https://github.com/ggth1516-oss/apple-kit), [`PhosphorSwift`](https://github.com/phosphor-icons/swift), and [`KeyboardShortcuts`](https://github.com/sindresorhus/KeyboardShortcuts). When cloned standalone, `macos/Package.swift` automatically resolves `apple-kit` from GitHub.

```bash
git clone https://github.com/ggth1516-oss/stage-dock.git
cd stage-dock

# Build (using external caches to keep the working tree clean)
swift build -c release \
  --package-path macos \
  --cache-path "$HOME/Library/Caches/stage-dock/spm-cache" \
  --scratch-path "$HOME/Library/Caches/stage-dock/build"

# Run unit tests
swift test \
  --package-path macos \
  --cache-path "$HOME/Library/Caches/stage-dock/spm-cache" \
  --scratch-path "$HOME/Library/Caches/stage-dock/build"

# Run headless verification checks
swift run \
  --package-path macos \
  --cache-path "$HOME/Library/Caches/stage-dock/spm-cache" \
  --scratch-path "$HOME/Library/Caches/stage-dock/build" \
  StageDockVerify
```

The built binary is placed inside the scratch directory printed by:

```bash
swift build -c release \
  --package-path macos \
  --cache-path "$HOME/Library/Caches/stage-dock/spm-cache" \
  --scratch-path "$HOME/Library/Caches/stage-dock/build" \
  --show-bin-path
```

> **Note:** When packaging `StageDockApp` into a `.app` bundle, copy any SwiftPM resource bundles (`*.bundle`, e.g., `PhosphorSwift` and `KeyboardShortcuts`) from `--show-bin-path` into `StageDock.app/Contents/Resources/` and include `NSAppleEventsUsageDescription` in `Info.plist`. App Sandbox must remain **disabled** for Accessibility window management and local Unix socket IPC.

### Permissions (TCC) & Local Code Signing

StageDock does **not** require disabling SIP, and asks only for standard macOS privacy permissions:

- **Accessibility** *(Required for core window management)* — Window tracking, tiling, Window Guard, locking, and Dock unread badges (`AXStatusLabel`).
- **Screen Recording** *(Optional)* — Live window preview thumbnails and `livePiP` streaming via `ScreenCaptureKit`.
- **Automation / Finder** *(Optional)* — Used when explicitly emptying the Trash via Apple Events.

**Code signing tip:** Ad-hoc signed builds (`codesign --sign -`) produce a new code identity on every rebuild, which can cause macOS to invalidate previously granted Accessibility and Screen Recording permissions. If you build frequently, create a self-signed code-signing certificate in Keychain Access and sign your `.app` bundle with that persistent identity instead of `-` so TCC permissions survive rebuilds.

## Architecture

StageDock is structured as a modular Swift 6 SwiftPM package in [`macos/Package.swift`](macos/Package.swift) (6 targets + 1 test target):

| Target | Responsibility |
| :--- | :--- |
| **`StageDockCore`** | Pure Swift domain layer: config schema, zones/blocks, workspaces, custom icon specs, layout math, persistence, and PL/EN localization. Zero AppKit/SwiftUI dependencies. |
| **`StageDockSystem`** | macOS OS integrations: Accessibility (`AXUIElement`), `CGWindowList`, `ScreenCaptureKit` previews & PiP, Window Guard, window locking, Dock control/import, Trash/badge/screenshot/drag-shake monitors, and Shelf/Clipboard persistence. |
| **`StageDockModules`** | Out-of-process IPC module host (Unix domain socket server/client), ephemeral tile TTL lifecycle, and SHA-256 verified module registry. |
| **`StageDockUI`** | Native SwiftUI + AppKit `NSPanel` UI: dock bar, hover label bubble, anchored popovers, global overlays, onboarding wizard, icon pipeline/editor, and searchable Settings. |
| **`StageDockApp`** | Executable macOS entry point (`@main`, `AppDelegate`, menu bar status item, service wiring). |
| **`StageDockVerify`** | Headless CLI verifier checking config round-trip, layout math, IPC notifications/TTL, 1×/2× icon rendering, localization parity, Floating Islands, and Window Guard. |
| **`StageDockCoreTests`** | XCTest suite covering core models, migrations, layouts, IPC round-trips, registry hashing, localization, overflow, and clipboard privacy. |

### `apple-kit` Integration

StageDock imports three modules from [`ggth1516-oss/apple-kit`](https://github.com/ggth1516-oss/apple-kit):

- **`LocalIPCKit`** — Shared Unix domain socket transport, IPC request/notification envelopes, `IPCRect`, popover/tile schemas, and companion anchor handshake types (used across `StageDockCore`, `StageDockModules`, `StageDockSystem`, `StageDockUI`, `StageDockApp`, and `StageDockVerify`).
- **`MacSystemKit`** — Accessibility, permission checks, `AppleEventRunner`, app discovery, and display/window helper utilities (used in `StageDockSystem`, `StageDockUI`, and `StageDockApp`).
- **`FloatingPanelKit`** — Floating `NSPanel` infrastructure for non-activating dock and popover surfaces (used in `StageDockUI`).

Third-party SwiftPM dependencies: [`PhosphorSwift`](https://github.com/phosphor-icons/swift) (`2.x`) and [`KeyboardShortcuts`](https://github.com/sindresorhus/KeyboardShortcuts) (`2.x`).

See [`docs/ARCHITECTURE.md`](docs/ARCHITECTURE.md) for a concise target summary.

## Roadmap

### Shipped
- [x] Modular Swift 6 SwiftPM architecture (`Core`, `System`, `Modules`, `UI`, `App`, `Verify`, `Tests`)
- [x] Multi-edge, multi-display dock bar with zones, spacers, overflow modes, and Floating Islands
- [x] Liquid Glass / Solid / OLED appearance styles with exact-pixel 1×/2× icon pipeline and custom icons
- [x] Live window previews, tiling, Window Guard, 3-mode locking (`lockPosition`, `softPin`, `livePiP`), and workspaces
- [x] Persistent Shelf with `NSDraggingSource`, privacy-aware clipboard history, app/disk folders, and QuickLook
- [x] Global overlays (`Option+Tab` Window Switcher, `Option+Space` Command Palette, App Launcher Grid)
- [x] Out-of-process Unix socket IPC module host with SHA-256 registry verification
- [x] First-run setup wizard, searchable Settings, and English/Polish localization

### Planned
- [ ] Screenshots & animated demo GIF in `docs/`
- [ ] GitHub Actions CI workflow running `swift test` and `StageDockVerify`
- [ ] Tagged releases with downloadable `.app` / DMG artifacts
- [ ] Public example modules and module SDK documentation
- [ ] English default seed labels & localized `Info.plist` strings (`InfoPlist.strings`)
- [ ] Code signing / notarization pipeline and optional Homebrew Cask distribution

## Contributing

Contributions are welcome! Please read [`CONTRIBUTING.md`](CONTRIBUTING.md) before opening a pull request, and use the templates in `.github/` when reporting bugs or proposing features.

## License

StageDock is released under the [MIT License](LICENSE). Copyright © 2026 `ggth1516-oss`.
