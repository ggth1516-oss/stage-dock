import AppKit
import PhosphorSwift
import StageDockCore
import SwiftUI

/// Workspace Dock Pill: horizontal pill with hover app-mosaic swap, smooth magnification scale,
/// and compact vertical squircle tile matching 82% optical weight.
public struct WorkspacePillView: View {
    public let workspace: WorkspaceDefinition
    public let pillConfig: WorkspacePillConfig
    public let height: CGFloat
    public let displayScale: CGFloat
    public let isVertical: Bool
    public let isActiveWorkspace: Bool
    public let scale: Double
    public let onActivateWorkspace: () -> Void
    public let onFocusApp: (String) -> Void

    @State private var isHovered = false

    public init(
        workspace: WorkspaceDefinition,
        pillConfig: WorkspacePillConfig,
        height: CGFloat,
        displayScale: CGFloat = 2.0,
        isVertical: Bool = false,
        isActiveWorkspace: Bool = false,
        scale: Double = 1.0,
        onActivateWorkspace: @escaping () -> Void,
        onFocusApp: @escaping (String) -> Void
    ) {
        self.workspace = workspace
        self.pillConfig = pillConfig
        self.height = height
        self.displayScale = displayScale
        self.isVertical = isVertical
        self.isActiveWorkspace = isActiveWorkspace
        self.scale = scale
        self.onActivateWorkspace = onActivateWorkspace
        self.onFocusApp = onFocusApp
    }

    private var pillColor: Color {
        Color(stageHex: workspace.colorHex)
    }

    nonisolated public static func horizontalRestingWidth(for workspace: WorkspaceDefinition, pillConfig: WorkspacePillConfig) -> CGFloat {
        guard pillConfig.wsShowLabels else { return 54 }
        let font = NSFont.systemFont(ofSize: 11.5, weight: .semibold)
        let measured = (workspace.name as NSString).size(withAttributes: [.font: font]).width
        let dotWidth: CGFloat = pillConfig.wsShowColorDot ? 13 : 0
        let hasIcon = (workspace.customIcon?.kind == .phosphor || workspace.customIcon?.kind == .image || workspace.iconStyle != .none || !(workspace.customIconName ?? "").isEmpty)
        let iconWidth: CGFloat = hasIcon ? 22 : 0
        let chrome = 24 + dotWidth + iconWidth
        return min(176, max(78, ceil(measured + chrome)))
    }

    public var body: some View {
        Group {
            if isVertical {
                verticalCompactTile
            } else {
                horizontalPill
            }
        }
        .contentShape(Rectangle())
        .help(workspace.name)
        .onHover { hovering in
            withAnimation(.easeInOut(duration: 0.12)) {
                isHovered = hovering
            }
        }
        .onTapGesture {
            onActivateWorkspace()
        }
    }

    private var verticalCompactTile: some View {
        let scaledSide = height * CGFloat(scale)
        let bodySize = max(24, scaledSide * 0.82)
        let cornerRadius = max(6, min(bodySize * 0.235, CGFloat(pillConfig.wsPillRadius)))
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)

        return Group {
            if let customCG = resolvedCustomImageCG(pointSize: scaledSide) {
                TrilinearIconView(cgImage: customCG, displayScale: displayScale)
                    .frame(width: scaledSide, height: scaledSide)
            } else {
                VStack(spacing: 3) {
                    if pillConfig.wsShowColorDot {
                        Circle()
                            .fill(pillColor)
                            .frame(width: 6.5, height: 6.5)
                    }
                    if workspace.iconStyle != .none || workspace.customIcon?.kind == .phosphor {
                        iconView(size: max(12, bodySize * 0.36))
                    } else if !pillConfig.wsShowColorDot {
                        Text(String(workspace.name.prefix(1)).uppercased())
                            .font(.system(size: 11, weight: .bold))
                    }
                }
                .allowsHitTesting(false)
                .frame(width: bodySize, height: bodySize)
                .background(
                    shape.fill(
                        LinearGradient(
                            colors: [
                                pillColor.opacity((isHovered || isActiveWorkspace) ? 0.36 : 0.22),
                                pillColor.opacity((isHovered || isActiveWorkspace) ? 0.22 : 0.12)
                            ],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )
                )
                .overlay(
                    shape.strokeBorder(
                        (pillConfig.wsShowBorderGlow || isActiveWorkspace)
                            ? pillColor.opacity((isHovered || isActiveWorkspace) ? 0.98 : 0.55)
                            : Color.white.opacity(0.22),
                        lineWidth: isActiveWorkspace ? 1.5 : 0.85
                    )
                )
                .shadow(color: pillConfig.wsShowBorderGlow && (isHovered || isActiveWorkspace) ? pillColor.opacity(0.38) : .black.opacity(0.2), radius: 3)
                .frame(width: scaledSide, height: scaledSide)
            }
        }
    }

    private var horizontalPill: some View {
        let baseWidth = Self.horizontalRestingWidth(for: workspace, pillConfig: pillConfig)
        let pillWidth = baseWidth * CGFloat(max(1.0, min(1.35, scale)))
        let scaledHeight = height * CGFloat(scale)
        let pillHeight = max(28, scaledHeight * 0.72)
        let shape = RoundedRectangle(cornerRadius: CGFloat(pillConfig.wsPillRadius), style: .continuous)

        return Group {
            if isHovered && !workspace.appBundleIds.isEmpty {
                HStack(spacing: 4) {
                    ForEach(Array(workspace.appBundleIds.prefix(4)), id: \.self) { bundleId in
                        Button {
                            onFocusApp(bundleId)
                        } label: {
                            Group {
                                if let cg = IconPipeline.shared.cgImage(
                                    forBundleId: bundleId,
                                    bundleURL: nil,
                                    pointSize: 18,
                                    displayScale: displayScale
                                ) {
                                    TrilinearIconView(cgImage: cg, displayScale: displayScale)
                                        .frame(width: 18, height: 18)
                                } else {
                                    Ph.appWindow.regular
                                        .aspectRatio(contentMode: .fit)
                                        .frame(width: 15, height: 15)
                                }
                            }
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }
                }
            } else {
                HStack(spacing: 6) {
                    if let customCG = resolvedCustomImageCG(pointSize: max(18, pillHeight * 0.75)) {
                        let miniSide = max(18, pillHeight * 0.75)
                        TrilinearIconView(cgImage: customCG, displayScale: displayScale)
                            .frame(width: miniSide, height: miniSide)
                    } else {
                        if pillConfig.wsShowColorDot {
                            Circle()
                                .fill(pillColor)
                                .frame(width: 7, height: 7)
                        }
                        iconView(size: 12)
                    }
                    if pillConfig.wsShowLabels {
                        Text(workspace.name)
                            .font(.system(size: 11.5, weight: .semibold))
                            .lineLimit(1)
                    }
                }
                .allowsHitTesting(false)
            }
        }
        .padding(.horizontal, 10)
        .frame(width: pillWidth, height: pillHeight)
        .background(shape.fill(pillColor.opacity((isHovered || isActiveWorkspace) ? 0.28 : 0.14)))
        .overlay(
            shape.strokeBorder(
                (pillConfig.wsShowBorderGlow || isActiveWorkspace) ? pillColor.opacity((isHovered || isActiveWorkspace) ? 0.95 : 0.45) : Color.clear,
                lineWidth: isActiveWorkspace ? 1.5 : 1
            )
        )
        .shadow(color: pillConfig.wsShowBorderGlow && (isHovered || isActiveWorkspace) ? pillColor.opacity(0.38) : .clear, radius: 5)
        .frame(width: pillWidth, height: scaledHeight)
    }

    private func resolvedCustomImageCG(pointSize: CGFloat) -> CGImage? {
        if let spec = workspace.customIcon, spec.kind == .image, let file = spec.imageFileName {
            return IconPipeline.shared.customImageCGImage(
                pathOrFileName: file,
                pointSize: pointSize,
                displayScale: displayScale,
                paddingFraction: spec.padding,
                tintHex: spec.tintEnabled ? (spec.colorHex ?? workspace.colorHex) : nil,
                synchronousIfUncached: true
            )
        }
        if let path = workspace.customImagePath, !path.isEmpty {
            return IconPipeline.shared.customImageCGImage(
                pathOrFileName: path,
                pointSize: pointSize,
                displayScale: displayScale,
                synchronousIfUncached: true
            )
        }
        return nil
    }

    @ViewBuilder
    private func iconView(size: CGFloat) -> some View {
        if let spec = workspace.customIcon, spec.kind == .phosphor, let glyphName = spec.glyphName,
           let img = PhosphorGlyphResolver.image(named: glyphName, weight: .fill)
        {
            img.aspectRatio(contentMode: .fit)
                .frame(width: size, height: size)
        } else if let name = workspace.customIconName, !name.isEmpty,
                  let img = PhosphorGlyphResolver.image(named: name, weight: .fill)
        {
            img.aspectRatio(contentMode: .fit)
                .frame(width: size, height: size)
        } else {
            switch workspace.iconStyle {
            case .none:
                EmptyView()
            case .mosaic:
                Ph.squaresFour.fill
                    .aspectRatio(contentMode: .fit)
                    .frame(width: size, height: size)
            case .custom:
                Ph.stack.fill
                    .aspectRatio(contentMode: .fit)
                    .frame(width: size, height: size)
            }
        }
    }
}
