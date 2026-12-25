import Foundation
import StageDockCore
import SwiftUI

/// Live reactive localization manager shared across StageDockUI and StageDockApp.
/// Switching `language` updates all SwiftUI views immediately without restarting.
@MainActor
public final class AppLocalization: ObservableObject {
    public static let shared = AppLocalization()

    @Published public var language: AppLanguage = .system

    private init() {}

    public var resolved: ResolvedLanguage {
        language.resolved()
    }

    public func t(_ key: L10nKey) -> String {
        StageDockL10n.string(key, language: resolved)
    }

    public func tf(_ key: L10nKey, _ args: CVarArg...) -> String {
        let pattern = StageDockL10n.string(key, language: resolved)
        return String(format: pattern, locale: Locale(identifier: resolved.rawValue), arguments: args)
    }
}

/// Reusable `?` help button that explains technical/complex settings in beginner-friendly language.
public struct HelpTipButton: View {
    public let textKey: L10nKey
    @ObservedObject private var l10n = AppLocalization.shared
    @State private var isPresented = false

    public init(_ textKey: L10nKey) {
        self.textKey = textKey
    }

    public var body: some View {
        Button {
            isPresented.toggle()
        } label: {
            Image(systemName: "questionmark.circle")
                .font(.system(size: 13.5, weight: .medium))
                .foregroundStyle(.secondary)
                .frame(width: 20, height: 20)
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .help(l10n.t(.learnMoreHelp))
        .popover(isPresented: $isPresented, arrowEdge: .trailing) {
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 6) {
                    Image(systemName: "info.circle.fill")
                        .foregroundStyle(Color.accentColor)
                    Text(l10n.t(.learnMoreHelp))
                        .font(.callout.weight(.semibold))
                }
                Text(l10n.t(textKey))
                    .font(.caption)
                    .foregroundStyle(.primary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(12)
            .frame(width: 280, alignment: .leading)
        }
    }
}
