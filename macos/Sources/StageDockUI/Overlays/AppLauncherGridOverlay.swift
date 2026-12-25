import AppKit
import MacSystemKit
import PhosphorSwift
import StageDockCore
import SwiftUI

/// Built-in StageDock App Launcher Grid (macOS 26/27 Launchpad alternative) with instant search and pin-to-dock.
struct AppLauncherGridOverlayView: View {
    let installedApps: [DiscoveredApp]
    let pinnedBundleIds: Set<String>
    let onLaunchApp: (DiscoveredApp) -> Void
    let onPinToggle: (String) -> Void
    let onShowInFinder: (URL) -> Void
    let onDismiss: () -> Void

    @ObservedObject private var l10n = AppLocalization.shared
    @State private var query = ""
    @FocusState private var searchFocused: Bool

    private var filteredApps: [DiscoveredApp] {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return installedApps }
        return installedApps.filter {
            $0.name.localizedCaseInsensitiveContains(trimmed)
                || $0.bundleIdentifier.localizedCaseInsensitiveContains(trimmed)
        }
    }

    var body: some View {
        let scale = NSScreen.main?.backingScaleFactor ?? 2.0

        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 10) {
                Ph.squaresFour.fill
                    .frame(width: 18, height: 18)
                    .foregroundStyle(Color.accentColor)
                Text(l10n.t(.appGridTitle))
                    .font(.headline)

                Spacer()

                HStack(spacing: 6) {
                    Ph.magnifyingGlass.regular
                        .frame(width: 14, height: 14)
                        .foregroundStyle(.secondary)
                    TextField(l10n.t(.appGridSearchPlaceholder), text: $query)
                        .textFieldStyle(.plain)
                        .focused($searchFocused)
                        .frame(width: 240)
                        .onSubmit {
                            if let first = filteredApps.first {
                                onLaunchApp(first)
                            }
                        }
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .background(Color.primary.opacity(0.08), in: RoundedRectangle(cornerRadius: 8, style: .continuous))

                Button("Esc") { onDismiss() }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
            }

            if filteredApps.isEmpty {
                Text(l10n.t(.appGridAllApps) + ": 0")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollView {
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 98), spacing: 14)], spacing: 16) {
                        ForEach(filteredApps) { app in
                            let isPinned = pinnedBundleIds.contains(app.bundleIdentifier)
                            Button {
                                onLaunchApp(app)
                            } label: {
                                VStack(spacing: 7) {
                                    ZStack(alignment: .topTrailing) {
                                        if let cg = IconPipeline.shared.cgImage(
                                            forFilePath: app.path.path,
                                            pointSize: 56,
                                            displayScale: scale,
                                            cacheKey: app.id
                                        ) {
                                            TrilinearIconView(cgImage: cg, displayScale: scale)
                                                .frame(width: 56, height: 56)
                                        } else {
                                            SquircleIconTile(size: 56) {
                                                Ph.appWindow.regular.frame(width: 26, height: 26)
                                            }
                                        }
                                        if isPinned {
                                            Image(systemName: "pin.circle.fill")
                                                .font(.system(size: 13))
                                                .foregroundStyle(Color.accentColor)
                                                .background(Circle().fill(Color(NSColor.windowBackgroundColor)))
                                        }
                                    }

                                    Text(app.name)
                                        .font(.caption.weight(.medium))
                                        .lineLimit(2)
                                        .multilineTextAlignment(.center)
                                        .foregroundStyle(.primary)
                                }
                                .padding(.vertical, 6)
                                .padding(.horizontal, 4)
                                .frame(maxWidth: .infinity)
                                .background(Color.primary.opacity(0.04), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                                .contentShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                            }
                            .buttonStyle(.plain)
                            .contextMenu {
                                Button(l10n.t(.appGridOpenApp)) { onLaunchApp(app) }
                                Button(isPinned ? l10n.t(.removeFromDock) : l10n.t(.appGridPinToDock)) {
                                    onPinToggle(app.bundleIdentifier)
                                }
                                Button(l10n.t(.showInFinder)) {
                                    onShowInFinder(app.path)
                                }
                            }
                        }
                    }
                    .padding(4)
                }
            }
        }
        .padding(18)
        .frame(width: 720, height: 480)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .strokeBorder(Color.white.opacity(0.22), lineWidth: 1)
        )
        .onAppear {
            searchFocused = true
        }
        .onExitCommand(perform: onDismiss)
    }
}
