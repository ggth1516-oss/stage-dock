import AppKit
import PhosphorSwift
import StageDockCore
import SwiftUI

/// Workspace Dock Pill with zero-jitter hover swap (`ZStack` with fixed measured width).
public struct WorkspacePillView: View {
    public let workspace: WorkspaceDefinition
    public let pillConfig: WorkspacePillConfig
    public let height: CGFloat
    public let onActivateWorkspace: () -> Void
    public let onFocusApp: (String) -> Void

    @State private var isHovered = false

    public init(
        workspace: WorkspaceDefinition,
        pillConfig: WorkspacePillConfig,
        height: CGFloat,
        onActivateWorkspace: @escaping () -> Void,
        onFocusApp: @escaping (String) -> Void
    ) {
        self.workspace = workspace
        self.pillConfig = pillConfig
        self.height = height
        self.onActivateWorkspace = onActivateWorkspace
        self.onFocusApp = onFocusApp
    }

    private var pillColor: Color {
        let cleaned = workspace.colorHex.replacingOccurrences(of: "#", with: "")
        guard cleaned.count == 6, let val = UInt32(cleaned, radix: 16) else { return .accentColor }
        return Color(
            red: Double((val >> 16) & 0xFF) / 255.0,
            green: Double((val >> 8) & 0xFF) / 255.0,
            blue: Double(val & 0xFF) / 255.0
        )
    }

    public var body: some View {
        // Fixed measured width ZStack guarantees 0px dock jitter on hover swap.
        ZStack {
            // Default label state
            HStack(spacing: 6) {
                if pillConfig.wsShowColorDot {
                    Circle()
                        .fill(pillColor)
                        .frame(width: 7, height: 7)
                }
                iconView
                if pillConfig.wsShowLabels {
                    Text(workspace.name)
                        .font(.system(size: 11.5, weight: .semibold))
                        .lineLimit(1)
                }
            }
            .opacity(isHovered && !workspace.appBundleIds.isEmpty ? 0 : 1)

            // Hover mini-app icons state (strictly inside same fixed bounds)
            if !workspace.appBundleIds.isEmpty {
                HStack(spacing: 4) {
                    ForEach(Array(workspace.appBundleIds.prefix(4)), id: \.self) { bundleId in
                        Button {
                            onFocusApp(bundleId)
                        } label: {
                            if let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleId) {
                                Image(nsImage: NSWorkspace.shared.icon(forFile: url.path))
                                    .resizable()
                                    .frame(width: 18, height: 18)
                            } else {
                                Ph.appWindow.regular.frame(width: 16, height: 16)
                            }
                        }
                        .buttonStyle(.plain)
                    }
                }
                .opacity(isHovered ? 1 : 0)
            }
        }
        .padding(.horizontal, 10)
        .frame(width: 100, height: max(28, height * 0.72))
        .background(
            RoundedRectangle(cornerRadius: CGFloat(pillConfig.wsPillRadius), style: .continuous)
                .fill(pillColor.opacity(isHovered ? 0.24 : 0.14))
        )
        .overlay(
            RoundedRectangle(cornerRadius: CGFloat(pillConfig.wsPillRadius), style: .continuous)
                .strokeBorder(
                    pillConfig.wsShowBorderGlow ? pillColor.opacity(isHovered ? 0.9 : 0.45) : Color.clear,
                    lineWidth: 1
                )
        )
        .shadow(color: pillConfig.wsShowBorderGlow && isHovered ? pillColor.opacity(0.35) : .clear, radius: 5)
        .onHover { hovering in
            withAnimation(.easeInOut(duration: 0.12)) {
                isHovered = hovering
            }
        }
        .onTapGesture {
            onActivateWorkspace()
        }
    }

    @ViewBuilder
    private var iconView: some View {
        switch workspace.iconStyle {
        case .none:
            EmptyView()
        case .mosaic:
            Ph.squaresFour.regular.frame(width: 13, height: 13)
        case .custom:
            Ph.stack.regular.frame(width: 13, height: 13)
        }
    }
}
