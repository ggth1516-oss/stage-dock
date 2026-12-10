import LocalIPCKit
import StageDockModules
import SwiftUI

/// Renders a module's declarative Liquid Glass popover (`DeclarativePopoverModel`).
public struct DeclarativePopoverView: View {
    public let moduleId: String
    public let model: DeclarativePopoverModel
    @ObservedObject public var moduleHost: ModuleHostService

    public init(moduleId: String, model: DeclarativePopoverModel, moduleHost: ModuleHostService) {
        self.moduleId = moduleId
        self.model = model
        self.moduleHost = moduleHost
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(model.title)
                .font(.headline)

            ForEach(Array(model.sections.enumerated()), id: \.offset) { _, section in
                VStack(alignment: .leading, spacing: 6) {
                    if let title = section.title, !title.isEmpty {
                        Text(title)
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.secondary)
                    }

                    ForEach(Array(section.rows.enumerated()), id: \.offset) { _, row in
                        rowView(row)
                    }
                }
                .padding(8)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Color.primary.opacity(0.05), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            }
        }
        .padding(14)
        .frame(width: 320)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .strokeBorder(Color.white.opacity(0.18), lineWidth: 1)
        )
    }

    @ViewBuilder
    private func rowView(_ row: PopoverRow) -> some View {
        switch row {
        case let .text(str):
            Text(str)
                .font(.caption)
                .frame(maxWidth: .infinity, alignment: .leading)

        case let .statusPill(label, colorHex):
            HStack(spacing: 6) {
                Circle()
                    .fill(colorFromHex(colorHex))
                    .frame(width: 8, height: 8)
                Text(label)
                    .font(.caption.weight(.medium))
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .background(colorFromHex(colorHex).opacity(0.15), in: Capsule())

        case let .actionButton(id, title):
            Button(title) {
                moduleHost.triggerActionButton(moduleId: moduleId, actionId: id)
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.small)

        case let .logLines(lines):
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 2) {
                    ForEach(Array(lines.enumerated()), id: \.offset) { _, line in
                        Text(line)
                            .font(.system(size: 10.5, design: .monospaced))
                            .foregroundStyle(.secondary)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
            }
            .frame(maxHeight: 130)
            .padding(6)
            .background(Color.black.opacity(0.25), in: RoundedRectangle(cornerRadius: 6, style: .continuous))
        }
    }

    private func colorFromHex(_ hex: String) -> Color {
        let cleaned = hex.replacingOccurrences(of: "#", with: "")
        guard cleaned.count == 6, let val = UInt32(cleaned, radix: 16) else { return .accentColor }
        return Color(
            red: Double((val >> 16) & 0xFF) / 255.0,
            green: Double((val >> 8) & 0xFF) / 255.0,
            blue: Double(val & 0xFF) / 255.0
        )
    }
}
