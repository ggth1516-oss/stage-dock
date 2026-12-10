import AppKit
import PhosphorSwift
import StageDockSystem
import SwiftUI
import UniformTypeIdentifiers

public struct ShelfPopoverView: View {
    @ObservedObject public var service: ShelfClipboardService
    @State private var selectedTab = 0
    @State private var query = ""

    public init(service: ShelfClipboardService) {
        self.service = service
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Picker("", selection: $selectedTab) {
                    Text("Półka (\(service.shelfItems.count))").tag(0)
                    Text("Schowek (\(service.clipboardHistory.count))").tag(1)
                }
                .pickerStyle(.segmented)

                Spacer()

                Button("Wyczyść") {
                    if selectedTab == 0 {
                        service.clearShelf()
                    } else {
                        service.clearClipboardHistory()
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
        .frame(width: 340, height: 320)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .strokeBorder(Color.white.opacity(0.18), lineWidth: 1)
        )
    }

    @ViewBuilder
    private var shelfBody: some View {
        if service.shelfItems.isEmpty {
            VStack(spacing: 8) {
                Ph.tray.regular.frame(width: 28, height: 28).foregroundStyle(.secondary)
                Text("Upuść pliki tutaj lub na ikonę Półki w doku")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .onDrop(of: [.fileURL], isTargeted: nil) { providers in
                handleDrop(providers: providers)
            }
        } else {
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 6) {
                    ForEach(service.shelfItems) { item in
                        HStack(spacing: 8) {
                            Image(nsImage: NSWorkspace.shared.icon(forFile: item.url.path))
                                .resizable()
                                .frame(width: 22, height: 22)
                            Text(item.fileName)
                                .font(.caption)
                                .lineLimit(1)
                            Spacer()
                            Button {
                                service.removeShelfItem(id: item.id)
                            } label: {
                                Ph.x.regular.frame(width: 12, height: 12)
                            }
                            .buttonStyle(.plain)
                        }
                        .padding(6)
                        .background(Color.primary.opacity(0.05), in: RoundedRectangle(cornerRadius: 8))
                        .onDrag {
                            NSItemProvider(object: item.url as NSURL)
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
        TextField("Szukaj w historii schowka...", text: $query)
            .textFieldStyle(.roundedBorder)

        let filtered = service.clipboardHistory.filter { entry in
            query.isEmpty || entry.previewText.localizedCaseInsensitiveContains(query)
        }

        if filtered.isEmpty {
            Text("Brak wpisów w schowku")
                .font(.caption)
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 6) {
                    ForEach(filtered) { entry in
                        Button {
                            service.copyEntryToPasteboard(entry)
                        } label: {
                            HStack(spacing: 8) {
                                switch entry.kind {
                                case .text:
                                    Ph.clipboardText.regular.frame(width: 14, height: 14)
                                case .image:
                                    Ph.image.regular.frame(width: 14, height: 14)
                                }
                                Text(entry.previewText)
                                    .font(.caption)
                                    .lineLimit(2)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                            }
                            .padding(6)
                            .background(Color.primary.opacity(0.05), in: RoundedRectangle(cornerRadius: 8))
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
    }

    private func handleDrop(providers: [NSItemProvider]) -> Bool {
        for provider in providers where provider.hasItemConformingToTypeIdentifier(UTType.fileURL.identifier) {
            provider.loadItem(forTypeIdentifier: UTType.fileURL.identifier, options: nil) { item, _ in
                guard let data = item as? Data,
                      let url = URL(dataRepresentation: data, relativeTo: nil)
                else { return }
                Task { @MainActor in
                    service.addShelfURLs([url])
                }
            }
        }
        return true
    }
}
