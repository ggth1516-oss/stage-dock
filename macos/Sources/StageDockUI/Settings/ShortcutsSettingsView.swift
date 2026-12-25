import KeyboardShortcuts
import StageDockCore
import SwiftUI

/// Dedicated Settings tab for viewing/customizing global keyboard shortcuts and useful dock gestures.
struct ShortcutsSettingsView: View {
    @ObservedObject private var l10n = AppLocalization.shared

    var body: some View {
        SettingsPageScroll {
            SettingsCardSection(
                l10n.t(.shortcutsGlobalTitle),
                footer: l10n.t(.shortcutsGlobalFooter)
            ) {
                shortcutRow(title: l10n.t(.shortcutWindowSwitcher), name: .windowSwitcher)
                Divider()
                shortcutRow(title: l10n.t(.shortcutCommandPalette), name: .commandPalette)
                Divider()
                shortcutRow(title: l10n.t(.shortcutAppGrid), name: .appGrid)
                Divider()
                shortcutRow(title: l10n.t(.shortcutToggleShelf), name: .toggleShelf)
                Divider()
                shortcutRow(title: l10n.t(.shortcutToggleNativeDock), name: .toggleNativeDock)
                Divider()
                shortcutRow(title: l10n.t(.shortcutToggleStageDock), name: .toggleStageDock)
            }

            SettingsCardSection(l10n.t(.shortcutsGesturesTitle)) {
                gestureRow(symbol: "option", text: l10n.t(.gestureOptionQuit))
                Divider()
                gestureRow(symbol: "command", text: l10n.t(.gestureDoubleQuit))
                Divider()
                gestureRow(symbol: "arrow.down.doc", text: l10n.t(.gestureDragFileDrop))
                Divider()
                gestureRow(symbol: "hand.draw", text: l10n.t(.gestureShakeShelf))
            }

            SettingsCardSection(l10n.t(.shortcutsBeginnerTipsTitle)) {
                Text(l10n.t(.shortcutsBeginnerTipsBody))
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    @ViewBuilder
    private func shortcutRow(title: String, name: KeyboardShortcuts.Name) -> some View {
        HStack(spacing: 12) {
            Text(title)
                .font(.callout)
            Spacer()
            KeyboardShortcuts.Recorder(for: name)
                .frame(width: 170, alignment: .trailing)
        }
    }

    @ViewBuilder
    private func gestureRow(symbol: String, text: String) -> some View {
        HStack(spacing: 10) {
            Image(systemName: symbol)
                .font(.callout)
                .foregroundStyle(.secondary)
                .frame(width: 18)
            Text(text)
                .font(.callout)
                .foregroundStyle(.primary)
            Spacer()
        }
    }
}
