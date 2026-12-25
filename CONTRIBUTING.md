# Contributing to StageDock

Thank you for helping improve StageDock! This guide covers everything you need to build, verify, and submit changes cleanly.

## Prerequisites

- macOS 13.0 or later on Apple Silicon (`arm64`)
- Xcode Command Line Tools (`xcode-select --install`) with Swift 6.0+
- Full `Xcode.app` is **not** required

## Building & Verifying Standalone

When cloned outside a local workspace containing `libs/apple-kit`, `macos/Package.swift` automatically resolves `https://github.com/ggth1516-oss/apple-kit.git` (`main`).

Use external SwiftPM cache and scratch paths so `.build/` and `.swiftpm/` are not created inside the repository:

```bash
# Build
swift build -c debug \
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

## Coding Conventions

- **Swift 6 Concurrency:** Keep types `Sendable` where appropriate and isolate AppKit/SwiftUI state to `@MainActor`. Never block the main thread with synchronous Accessibility IPC, file scanning, image encoding, or shell/AppleEvent calls.
- **Single-Responsibility Modules:** Respect existing target boundaries:
  - `StageDockCore` — Pure Swift models, layout math, persistence, localization (no AppKit/SwiftUI UI).
  - `StageDockSystem` — macOS APIs (`AXUIElement`, `CGWindowList`, `ScreenCaptureKit`, Dock control, monitors).
  - `StageDockModules` — Out-of-process Unix socket IPC host and module registry.
  - `StageDockUI` — SwiftUI views and AppKit `NSPanel` surfaces.
  - `StageDockApp` — `@main` executable and wiring.
- **Minimal Dependencies:** Avoid adding third-party packages when AppKit, SwiftUI, CoreGraphics, or `apple-kit` already cover the need.
- **Localization:** Add every new user-facing string to `StageDockL10n` (`L10nKey`) with both English and Polish entries. `StageDockVerify` enforces key parity.
- **Privacy & Security:** Do not enable App Sandbox (it breaks Accessibility window management and local IPC), never require disabling SIP, and never commit personal paths, secrets, `.DS_Store`, or build artifacts.

## Opening Issues

- **Bugs:** Use the **Bug Report** template and include your macOS version, Apple Silicon chip, display refresh rate/scaling setup, reproduction steps, and any relevant logs.
- **Features:** Use the **Feature Request** template to describe the problem you are solving before sending a large PR.

## Submitting Pull Requests

1. Fork the repository and create a focused branch from `main`.
2. Keep changes scoped to one fix or feature.
3. Run both `swift test` and `StageDockVerify` before opening your PR.
4. Fill out the pull request checklist, noting how you tested on macOS (including display setup if the change touches UI, icons, or window geometry).
