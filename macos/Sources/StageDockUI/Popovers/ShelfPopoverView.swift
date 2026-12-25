import AppKit
import PhosphorSwift
import StageDockCore
import StageDockSystem
import SwiftUI
import UniformTypeIdentifiers

// MARK: - AppKit NSDraggingSource Helper (Shared by Shelf & Disk Folders)

@MainActor
final class AppKitFileDragSourceController: NSObject, NSDraggingSource {
    static let shared = AppKitFileDragSourceController()

    func draggingSession(_ session: NSDraggingSession, sourceOperationMaskFor context: NSDraggingContext) -> NSDragOperation {
        .copy
    }
}

struct AppKitFileDragContainer<Content: View>: NSViewRepresentable {
    let urls: [URL]
    let content: Content

    init(urls: [URL], @ViewBuilder content: () -> Content) {
        self.urls = urls
        self.content = content()
    }

    func makeNSView(context: Context) -> DraggableHostingView<Content> {
        DraggableHostingView(rootView: content, urls: urls)
    }

    func updateNSView(_ nsView: DraggableHostingView<Content>, context: Context) {
        nsView.urls = urls
        nsView.hostingView.rootView = content
    }
}

final class DraggableHostingView<Content: View>: NSView {
    let hostingView: NSHostingView<Content>
    var urls: [URL]
    private var mouseDownEvent: NSEvent?

    init(rootView: Content, urls: [URL]) {
        self.hostingView = NSHostingView(rootView: rootView)
        self.urls = urls
        super.init(frame: .zero)
        hostingView.translatesAutoresizingMaskIntoConstraints = false
        addSubview(hostingView)
        NSLayoutConstraint.activate([
            hostingView.leadingAnchor.constraint(equalTo: leadingAnchor),
            hostingView.trailingAnchor.constraint(equalTo: trailingAnchor),
            hostingView.topAnchor.constraint(equalTo: topAnchor),
            hostingView.bottomAnchor.constraint(equalTo: bottomAnchor)
        ])
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func mouseDown(with event: NSEvent) {
        mouseDownEvent = event
        super.mouseDown(with: event)
    }

    override func mouseDragged(with event: NSEvent) {
        guard !urls.isEmpty, let start = mouseDownEvent else {
            super.mouseDragged(with: event)
            return
        }
        let dx = event.locationInWindow.x - start.locationInWindow.x
        let dy = event.locationInWindow.y - start.locationInWindow.y
        guard hypot(dx, dy) >= 4 else { return }
        mouseDownEvent = nil

        let items: [NSDraggingItem] = urls.enumerated().map { idx, url in
            let item = NSDraggingItem(pasteboardWriter: url as NSURL)
            let icon = IconPipeline.shared.nsImage(forFilePath: url.path, pointSize: 32, displayScale: window?.backingScaleFactor ?? 2.0)
            let offset = CGFloat(idx * 4)
            item.setDraggingFrame(NSRect(x: offset, y: offset, width: 32, height: 32), contents: icon)
            return item
        }
        beginDraggingSession(with: items, event: start, source: AppKitFileDragSourceController.shared)
    }
}

// MARK: - ShelfPopoverView

public struct ShelfPopoverView: View {
    @ObservedObject public var service: ShelfClipboardService
    public let appearance: DockAppearanceConfig

    @ObservedObject private var l10n = AppLocalization.shared
    @State private var selectedTab = 0
    @State private var query = ""
    @State private var selectedShelfURL: URL?
    @State private var spaceMonitor: Any?

    public init(service: ShelfClipboardService, appearance: DockAppearanceConfig = DockAppearanceConfig()) {
        self.service = service
        self.appearance = appearance
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Picker("", selection: $selectedTab) {
                    Text("\(l10n.t(.shelfTitle)) (\(service.shelfItems.count))").tag(0)
                    Text("\(l10n.t(.clipboardTitle)) (\(service.clipboardHistory.count))").tag(1)
                }
                .pickerStyle(.segmented)

                Spacer()

                if selectedTab == 0, !service.shelfItems.isEmpty {
                    Button {
                        shareViaAirDrop(urls: service.shelfItems.map { $0.resolvedURL() })
                    } label: {
                        Ph.paperPlaneTilt.regular
                            .aspectRatio(contentMode: .fit)
                            .frame(width: 13, height: 13)
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                    .help(l10n.t(.sendAllAirDrop))
                }

                Button(l10n.t(.clear)) {
                    if selectedTab == 0 {
                        service.clearShelf()
                    } else {
                        service.clearClipboardHistory(keepPinned: true)
                    }
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
            }

            if selectedTab == 0 {
                shelfBody
            } else {
                clipboardBody
            }
        }
        .padding(12)
        .frame(width: 376, height: 350)
        .stageDockPopoverSurface(appearance: appearance)
        .onAppear {
            selectedShelfURL = service.shelfItems.first?.resolvedURL()
            installSpaceMonitor()
        }
        .onDisappear {
            removeSpaceMonitor()
        }
    }

    @ViewBuilder
    private var shelfBody: some View {
        if service.shelfItems.isEmpty {
            VStack(spacing: 8) {
                Ph.tray.regular.frame(width: 28, height: 28).foregroundStyle(.secondary)
                Text(l10n.t(.shelfEmptyHint))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 12)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .onDrop(of: [.fileURL], isTargeted: nil) { providers in
                handleDrop(providers: providers)
            }
        } else {
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 6) {
                    ForEach(service.shelfItems) { item in
                        let resolvedURL = item.resolvedURL()
                        let isSelected = selectedShelfURL == resolvedURL
                        AppKitFileDragContainer(urls: [resolvedURL]) {
                            HStack(spacing: 8) {
                                let scale = NSScreen.main?.backingScaleFactor ?? 2.0
                                if let cg = IconPipeline.shared.cgImage(forFilePath: resolvedURL.path, pointSize: 22, displayScale: scale) {
                                    TrilinearIconView(cgImage: cg, displayScale: scale)
                                        .frame(width: 22, height: 22)
                                }
                                Text(item.fileName)
                                    .font(.caption)
                                    .lineLimit(1)
                                Spacer()
                                Button {
                                    selectedShelfURL = resolvedURL
                                    QuickLookCoordinator.shared.show(url: resolvedURL)
                                } label: {
                                    Ph.eye.regular.frame(width: 12, height: 12)
                                }
                                .buttonStyle(.plain)
                                .help(l10n.t(.quickLookHint))

                                Button {
                                    shareViaAirDrop(urls: [resolvedURL])
                                } label: {
                                    Ph.paperPlaneTilt.regular.frame(width: 12, height: 12)
                                }
                                .buttonStyle(.plain)
                                .help("AirDrop")

                                Button {
                                    service.removeShelfItem(id: item.id)
                                } label: {
                                    Ph.x.regular.frame(width: 12, height: 12)
                                }
                                .buttonStyle(.plain)
                                .help(l10n.t(.removeFromShelf))
                            }
                            .padding(6)
                            .background(
                                (isSelected ? Color.accentColor.opacity(0.18) : Color.primary.opacity(0.05)),
                                in: RoundedRectangle(cornerRadius: 8)
                            )
                            .contentShape(Rectangle())
                            .onTapGesture(count: 2) {
                                NSWorkspace.shared.open(resolvedURL)
                            }
                            .onTapGesture {
                                selectedShelfURL = resolvedURL
                            }
                        }
                    }
                }
            }
            .onDrop(of: [.fileURL], isTargeted: nil) { providers in
                handleDrop(providers: providers)
            }
        }
    }

    @ViewBuilder
    private var clipboardBody: some View {
        TextField(l10n.t(.clipboardSearchPlaceholder), text: $query)
            .textFieldStyle(.roundedBorder)

        let filtered = service.clipboardHistory.filter { entry in
            query.isEmpty || entry.previewText.localizedCaseInsensitiveContains(query)
        }

        if filtered.isEmpty {
            Text(l10n.t(.clipboardEmpty))
                .font(.caption)
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 6) {
                    ForEach(filtered) { entry in
                        HStack(spacing: 8) {
                            Button {
                                service.copyEntryToPasteboard(entry)
                            } label: {
                                HStack(spacing: 8) {
                                    clipboardThumbnail(for: entry)
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(entry.previewText)
                                            .font(.caption)
                                            .lineLimit(2)
                                            .frame(maxWidth: .infinity, alignment: .leading)
                                    }
                                }
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)

                            if case .text = entry.kind {
                                Button {
                                    service.copyPlainTextToPasteboard(entry)
                                } label: {
                                    Ph.textAa.regular.frame(width: 12, height: 12)
                                }
                                .buttonStyle(.plain)
                                .help(l10n.t(.pastePlainText))
                            }

                            Button {
                                service.togglePinClipboardEntry(id: entry.id)
                            } label: {
                                (entry.isPinned ? Ph.pushPin.fill : Ph.pushPin.regular)
                                    .frame(width: 12, height: 12)
                                    .foregroundStyle(entry.isPinned ? Color.accentColor : .secondary)
                            }
                            .buttonStyle(.plain)
                            .help(entry.isPinned ? l10n.t(.unpinItem) : l10n.t(.pinItem))

                            Button {
                                service.removeClipboardEntry(id: entry.id)
                            } label: {
                                Ph.x.regular.frame(width: 12, height: 12)
                                    .foregroundStyle(.secondary)
                            }
                            .buttonStyle(.plain)
                            .help(l10n.t(.delete))
                        }
                        .padding(6)
                        .background(
                            (entry.isPinned ? Color.accentColor.opacity(0.10) : Color.primary.opacity(0.05)),
                            in: RoundedRectangle(cornerRadius: 8)
                        )
                    }
                }
            }
        }
    }

    @ViewBuilder
    private func clipboardThumbnail(for entry: ClipboardEntry) -> some View {
        switch entry.kind {
        case .text:
            Ph.clipboardText.regular.frame(width: 15, height: 15)
        case let .image(data):
            if let nsImg = NSImage(data: data) {
                Image(nsImage: nsImg)
                    .resizable()
                    .aspectRatio(contentMode: .fill)
                    .frame(width: 28, height: 28)
                    .clipShape(RoundedRectangle(cornerRadius: 5, style: .continuous))
            } else {
                Ph.image.regular.frame(width: 15, height: 15)
            }
        case .files:
            Ph.file.regular.frame(width: 15, height: 15)
        }
    }

    private func installSpaceMonitor() {
        removeSpaceMonitor()
        spaceMonitor = NSEvent.addLocalMonitorForEvents(matching: [.keyDown]) { event in
            let modifiers = event.modifierFlags.intersection([.command, .option, .control, .shift])
            let isTypingInTextField = (NSApp.keyWindow?.firstResponder is NSTextView) || (NSApp.keyWindow?.firstResponder is NSText)
            if selectedTab == 0, event.keyCode == 49, modifiers.isEmpty, !isTypingInTextField, let url = selectedShelfURL {
                QuickLookCoordinator.shared.toggle(url: url)
                return nil
            }
            return event
        }
    }

    private func removeSpaceMonitor() {
        if let spaceMonitor {
            NSEvent.removeMonitor(spaceMonitor)
            self.spaceMonitor = nil
        }
    }

    private func shareViaAirDrop(urls: [URL]) {
        guard !urls.isEmpty,
              let service = NSSharingService(named: .sendViaAirDrop),
              service.canPerform(withItems: urls)
        else { return }
        service.perform(withItems: urls)
    }

    private func handleDrop(providers: [NSItemProvider]) -> Bool {
        let matching = providers.filter { $0.hasItemConformingToTypeIdentifier(UTType.fileURL.identifier) }
        guard !matching.isEmpty else { return false }
        let group = DispatchGroup()
        let collector = ShelfURLDropCollector()
        for provider in matching {
            group.enter()
            provider.loadItem(forTypeIdentifier: UTType.fileURL.identifier, options: nil) { item, _ in
                defer { group.leave() }
                guard let data = item as? Data,
                      let url = URL(dataRepresentation: data, relativeTo: nil)
                else { return }
                collector.append(url)
            }
        }
        group.notify(queue: .main) {
            let batch = collector.snapshot()
            if !batch.isEmpty {
                Task { @MainActor in
                    service.addShelfURLs(batch)
                }
            }
        }
        return true
    }
}

private final class ShelfURLDropCollector: @unchecked Sendable {
    private let lock = NSLock()
    private var urls: [URL] = []

    func append(_ url: URL) {
        lock.withLock { urls.append(url) }
    }

    func snapshot() -> [URL] {
        lock.withLock { urls }
    }
}
