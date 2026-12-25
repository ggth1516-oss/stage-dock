import AppKit
import PhosphorSwift
import StageDockCore
import SwiftUI
import UniformTypeIdentifiers

/// Reusable 3-tab macOS HIG icon editor sheet for Apps, Folders, and Workspaces.
public struct CustomIconEditorSheet: View {
    public let title: String
    public let defaultBundleId: String?
    public let defaultFilePath: String?
    public let initialSpec: CustomIconSpec
    public let onSave: (CustomIconSpec) -> Void
    public let onCancel: (() -> Void)?

    @Environment(\.dismiss) private var dismiss
    @State private var draft: CustomIconSpec
    @State private var importError: String?

    public init(
        title: String,
        defaultBundleId: String? = nil,
        defaultFilePath: String? = nil,
        initialSpec: CustomIconSpec,
        onSave: @escaping (CustomIconSpec) -> Void,
        onCancel: (() -> Void)? = nil
    ) {
        self.title = title
        self.defaultBundleId = defaultBundleId
        self.defaultFilePath = defaultFilePath
        self.initialSpec = initialSpec
        self.onSave = onSave
        self.onCancel = onCancel
        self._draft = State(initialValue: initialSpec)
    }

    public var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 14) {
                previewTile
                VStack(alignment: .leading, spacing: 4) {
                    Text(title)
                        .font(.headline)
                    Text("Wybierz domyślną ikonę systemu, symbol wektorowy lub własny obraz PNG/SVG/JPG.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer()
            }
            .padding(16)

            Divider()

            Picker("Źródło ikony", selection: $draft.kind) {
                Text("Domyślna").tag(CustomIconKind.default)
                Text("Symbol").tag(CustomIconKind.phosphor)
                Text("Własny obraz").tag(CustomIconKind.image)
            }
            .pickerStyle(.segmented)
            .padding(.horizontal, 16)
            .padding(.top, 12)

            Form {
                switch draft.kind {
                case .default:
                    Section("Domyślna ikona macOS") {
                        Text("Używa natywnej ikony systemowej w pełnej ostrości 1x i Retina 2x.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }

                case .phosphor:
                    Section("Wybierz symbol") {
                        LazyVGrid(columns: [GridItem(.adaptive(minimum: 48), spacing: 8)], spacing: 8) {
                            ForEach(PhosphorGlyphResolver.curatedGlyphs) { option in
                                let selected = PhosphorGlyphResolver.normalizedRawName(draft.glyphName ?? "folder") == option.rawName
                                Button {
                                    draft.glyphName = option.rawName
                                } label: {
                                    VStack(spacing: 4) {
                                        (PhosphorGlyphResolver.image(named: option.rawName, weight: .fill) ?? Ph.folder.fill)
                                            .aspectRatio(contentMode: .fit)
                                            .frame(width: 20, height: 20)
                                            .foregroundStyle(selected ? Color.white : Color.primary)
                                    }
                                    .frame(width: 44, height: 38)
                                    .background(
                                        selected ? Color.accentColor : Color.primary.opacity(0.06),
                                        in: RoundedRectangle(cornerRadius: 8, style: .continuous)
                                    )
                                    .contentShape(Rectangle())
                                }
                                .buttonStyle(.plain)
                                .help(option.label)
                            }
                        }
                        .padding(.vertical, 4)

                        ColorPicker(
                            "Kolor symbolu",
                            selection: Binding(
                                get: { Color(stageHex: draft.colorHex ?? "#3B82F6") },
                                set: { draft.colorHex = $0.toHexString() }
                            ),
                            supportsOpacity: false
                        )
                    }

                case .image:
                    Section("Importuj obraz (PNG / SVG / JPG)") {
                        HStack {
                            Text(draft.imageFileName.flatMap { URL(fileURLWithPath: $0).lastPathComponent } ?? "Nie wybrano pliku")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                                .truncationMode(.middle)
                            Spacer()
                            Button("Wybierz plik...") {
                                pickAndImportImage()
                            }
                            .buttonStyle(.bordered)
                        }

                        if let importError {
                            Text(importError)
                                .font(.caption)
                                .foregroundStyle(.red)
                        }

                        Toggle("Barwienie kolorem akcentu", isOn: Binding(
                            get: { draft.tintEnabled },
                            set: { enabled in
                                draft.tintEnabled = enabled
                                if enabled && (draft.colorHex?.isEmpty ?? true) {
                                    draft.colorHex = "#3B82F6"
                                }
                            }
                        ))
                        if draft.tintEnabled {
                            ColorPicker(
                                "Kolor barwienia",
                                selection: Binding(
                                    get: { Color(stageHex: draft.colorHex ?? "#3B82F6") },
                                    set: { draft.colorHex = $0.toHexString() }
                                ),
                                supportsOpacity: false
                            )
                        }

                        HStack {
                            Text("Wewnętrzny margines: \(Int((draft.padding * 100).rounded()))%")
                            Slider(value: $draft.padding, in: 0.0...0.14, step: 0.01)
                        }
                    }
                }
            }
            .formStyle(.grouped)

            Divider()

            HStack {
                Button("Przywróć domyślną") {
                    draft = CustomIconSpec(kind: .default)
                }
                .buttonStyle(.bordered)

                Spacer()

                Button("Anuluj") {
                    onCancel?()
                    dismiss()
                }
                .keyboardShortcut(.cancelAction)

                Button("Zastosuj") {
                    onSave(draft)
                    dismiss()
                }
                .buttonStyle(.borderedProminent)
                .keyboardShortcut(.defaultAction)
            }
            .padding(14)
        }
        .frame(width: 460, height: 500)
    }

    @ViewBuilder
    private var previewTile: some View {
        let size: CGFloat = 58
        let displayScale = NSScreen.main?.backingScaleFactor ?? 2.0

        ZStack {
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(Color.primary.opacity(0.06))
                .frame(width: 72, height: 72)

            switch draft.kind {
            case .default:
                if let bundleId = defaultBundleId,
                   let cg = IconPipeline.shared.cgImage(forBundleId: bundleId, bundleURL: nil, pointSize: size, displayScale: displayScale)
                {
                    TrilinearIconView(cgImage: cg, displayScale: displayScale)
                        .frame(width: size, height: size)
                } else if let path = defaultFilePath,
                          let cg = IconPipeline.shared.cgImage(forFilePath: path, pointSize: size, displayScale: displayScale)
                {
                    TrilinearIconView(cgImage: cg, displayScale: displayScale)
                        .frame(width: size, height: size)
                } else {
                    SquircleIconTile(size: size, glyphColor: Color(stageHex: draft.colorHex ?? "#3B82F6")) {
                        Ph.folder.fill
                            .aspectRatio(contentMode: .fit)
                            .frame(width: size * 0.36, height: size * 0.36)
                    }
                }

            case .phosphor:
                let glyph = PhosphorGlyphResolver.image(named: draft.glyphName ?? "folder", weight: .fill) ?? Ph.folder.fill
                SquircleIconTile(size: size, glyphColor: Color(stageHex: draft.colorHex ?? "#3B82F6")) {
                    glyph
                        .aspectRatio(contentMode: .fit)
                        .frame(width: size * 0.36, height: size * 0.36)
                }

            case .image:
                if let imagePath = draft.imageFileName,
                   let cg = IconPipeline.shared.customImageCGImage(
                       pathOrFileName: imagePath,
                       pointSize: size,
                       displayScale: displayScale,
                       paddingFraction: draft.padding,
                       tintHex: draft.tintEnabled ? draft.colorHex : nil
                   )
                {
                    TrilinearIconView(cgImage: cg, displayScale: displayScale)
                        .frame(width: size, height: size)
                } else {
                    SquircleIconTile(size: size) {
                        Ph.image.regular
                            .aspectRatio(contentMode: .fit)
                            .frame(width: size * 0.36, height: size * 0.36)
                    }
                }
            }
        }
    }

    private func pickAndImportImage() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.png, .jpeg, .svg, .heic, .tiff]
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = false
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            let stored = try CustomIconStorage.importImage(from: url)
            draft.imageFileName = stored
            draft.kind = .image
            importError = nil
        } catch {
            importError = "Nie udało się zaimportować pliku: \(error.localizedDescription)"
        }
    }
}

@MainActor
public final class CustomIconEditorWindowController: NSWindowController {
    public init(
        title: String,
        defaultBundleId: String? = nil,
        defaultFilePath: String? = nil,
        initialSpec: CustomIconSpec,
        onSave: @escaping (CustomIconSpec) -> Void
    ) {
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 460, height: 500),
            styleMask: [.titled, .closable],
            backing: .buffered,
            defer: false
        )
        window.title = "Edytuj ikonę"
        window.center()
        super.init(window: window)
        let view = CustomIconEditorSheet(
            title: title,
            defaultBundleId: defaultBundleId,
            defaultFilePath: defaultFilePath,
            initialSpec: initialSpec,
            onSave: { [weak window] updated in
                onSave(updated)
                window?.close()
            },
            onCancel: { [weak window] in
                window?.close()
            }
        )
        window.contentViewController = NSHostingController(rootView: view)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    public func showAndFocus() {
        NSApp.activate(ignoringOtherApps: true)
        window?.makeKeyAndOrderFront(nil)
    }
}
