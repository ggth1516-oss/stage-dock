import AppKit
import PhosphorSwift
import StageDockCore
import SwiftUI
import UniformTypeIdentifiers

struct ZonesEditorSettingsView: View {
    @ObservedObject var viewModel: SettingsViewModel
    @State private var selectedBlockID: String?
    @State private var draggingBlockID: String?
    @State private var newAppBundleID = ""

    var body: some View {
        VStack(spacing: 0) {
            // Top: Interactive miniature horizontal dock bar
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Text("Miniatura paska (przeciągnij, aby zmienić kolejność)")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)
                    Spacer()
                    Button("+ Nowa strefa") {
                        let id = "zone-\(UUID().uuidString.prefix(5))"
                        let block = DockBlock.zone(DockZone(id: id, name: "Strefa", pinned: true, islandBackground: true, items: []))
                        viewModel.config.blocks.append(block)
                        selectedBlockID = block.id
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)

                    Button("+ Spacer") {
                        let id = "spacer-\(UUID().uuidString.prefix(5))"
                        let block = DockBlock.spacer(DockSpacer(id: id, mode: .fixed(12)))
                        viewModel.config.blocks.append(block)
                        selectedBlockID = block.id
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                }

                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(viewModel.config.blocks) { block in
                            miniatureBlockPill(block)
                                .onDrag {
                                    draggingBlockID = block.id
                                    return NSItemProvider(object: block.id as NSString)
                                }
                                .onDrop(of: [.text], delegate: BlockReorderDropDelegate(
                                    targetBlockID: block.id,
                                    blocks: $viewModel.config.blocks,
                                    draggingBlockID: $draggingBlockID
                                ))
                        }
                    }
                    .padding(10)
                }
                .background(Color.primary.opacity(0.06), in: RoundedRectangle(cornerRadius: 12))
            }
            .padding(14)

            Divider()

            // Bottom: Clean Inspector for the selected zone/spacer only
            if let blockIndex = viewModel.config.blocks.firstIndex(where: { $0.id == selectedBlockID }) ?? (viewModel.config.blocks.isEmpty ? nil : 0) {
                blockInspector(at: blockIndex)
            } else {
                Text("Wybierz strefę lub spacer powyżej")
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
    }

    @ViewBuilder
    private func miniatureBlockPill(_ block: DockBlock) -> some View {
        let isSelected = (selectedBlockID ?? viewModel.config.blocks.first?.id) == block.id

        VStack(alignment: .leading, spacing: 4) {
            switch block {
            case let .zone(zone):
                HStack(spacing: 4) {
                    Text(zone.name)
                        .font(.caption.weight(.semibold))
                    if zone.collapsed {
                        Text("(zwinięta)").font(.caption2).foregroundStyle(.secondary)
                    }
                }
                Text("\(zone.items.count) elem.")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            case let .spacer(spacer):
                Text(spacerLabel(spacer.mode))
                    .font(.caption.weight(.medium))
                Text("Odstęp")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .background(isSelected ? Color.accentColor.opacity(0.18) : Color.primary.opacity(0.05), in: RoundedRectangle(cornerRadius: 10))
        .overlay(
            RoundedRectangle(cornerRadius: 10)
                .strokeBorder(isSelected ? Color.accentColor : Color.secondary.opacity(0.25), lineWidth: 1.5)
        )
        .onTapGesture {
            selectedBlockID = block.id
        }
    }

    @ViewBuilder
    private func blockInspector(at index: Int) -> some View {
        let block = viewModel.config.blocks[index]

        Form {
            switch block {
            case var .zone(zone):
                Section("Inspektor strefy") {
                    TextField("Nazwa strefy", text: Binding(
                        get: { zone.name },
                        set: { newName in
                            zone.name = newName
                            viewModel.config.blocks[index] = .zone(zone)
                        }
                    ))
                    Toggle("Przypięta", isOn: Binding(
                        get: { zone.pinned },
                        set: { val in
                            zone.pinned = val
                            viewModel.config.blocks[index] = .zone(zone)
                        }
                    ))
                    Toggle("Zwinięta", isOn: Binding(
                        get: { zone.collapsed },
                        set: { val in
                            zone.collapsed = val
                            viewModel.config.blocks[index] = .zone(zone)
                        }
                    ))
                    Toggle("Tło wyspy (Island Background)", isOn: Binding(
                        get: { zone.islandBackground },
                        set: { val in
                            zone.islandBackground = val
                            viewModel.config.blocks[index] = .zone(zone)
                        }
                    ))
                    HStack {
                        Text("Odstęp ikon: \(Int(zone.gap)) pt")
                        Slider(value: Binding(
                            get: { zone.gap },
                            set: { val in
                                zone.gap = val
                                viewModel.config.blocks[index] = .zone(zone)
                            }
                        ), in: 0...20)
                    }

                    HStack {
                        Button("Duplikuj") {
                            var copy = zone
                            copy = DockZone(
                                id: "zone-\(UUID().uuidString.prefix(5))",
                                name: "\(zone.name) Kopia",
                                pinned: zone.pinned,
                                collapsed: zone.collapsed,
                                islandBackground: zone.islandBackground,
                                gap: zone.gap,
                                items: zone.items
                            )
                            viewModel.config.blocks.insert(.zone(copy), at: index + 1)
                            selectedBlockID = "zone-\(copy.id)"
                        }
                        Spacer()
                        Button("Usuń strefę", role: .destructive) {
                            viewModel.config.blocks.remove(at: index)
                            selectedBlockID = viewModel.config.blocks.first?.id
                        }
                    }
                }

                Section("Elementy w strefie") {
                    ForEach(Array(zone.items.enumerated()), id: \.offset) { itemIdx, item in
                        HStack {
                            Text(itemLabel(item))
                            Spacer()
                            Button {
                                zone.items.remove(at: itemIdx)
                                viewModel.config.blocks[index] = .zone(zone)
                            } label: {
                                Ph.trash.regular.frame(width: 13, height: 13)
                            }
                            .buttonStyle(.plain)
                        }
                    }

                    HStack {
                        TextField("Bundle ID (np. com.apple.Notes)", text: $newAppBundleID)
                        Button("Dodaj App") {
                            let trimmed = newAppBundleID.trimmingCharacters(in: .whitespacesAndNewlines)
                            guard !trimmed.isEmpty else { return }
                            zone.items.append(.app(bundleId: trimmed))
                            viewModel.config.blocks[index] = .zone(zone)
                            newAppBundleID = ""
                        }
                    }

                    HStack {
                        Button("+ Running Apps") {
                            zone.items.append(.runningApps)
                            viewModel.config.blocks[index] = .zone(zone)
                        }
                        Button("+ Workspaces") {
                            zone.items.append(.workspaces)
                            viewModel.config.blocks[index] = .zone(zone)
                        }
                        Button("+ Shelf") {
                            zone.items.append(.shelf)
                            viewModel.config.blocks[index] = .zone(zone)
                        }
                        Button("+ Trash") {
                            zone.items.append(.trash)
                            viewModel.config.blocks[index] = .zone(zone)
                        }
                    }
                    .controlSize(.small)
                }

            case var .spacer(spacer):
                Section("Inspektor spacera") {
                    Picker("Tryb", selection: Binding(
                        get: {
                            switch spacer.mode {
                            case .flexible: return 0
                            case .fixed: return 1
                            }
                        },
                        set: { tag in
                            spacer.mode = (tag == 0) ? .flexible : .fixed(12)
                            viewModel.config.blocks[index] = .spacer(spacer)
                        }
                    )) {
                        Text("Elastyczny (Flexible)").tag(0)
                        Text("Stały (Fixed)").tag(1)
                    }

                    if case let .fixed(width) = spacer.mode {
                        HStack {
                            Text("Szerokość: \(Int(width)) pt")
                            Slider(value: Binding(
                                get: { width },
                                set: { newVal in
                                    spacer.mode = .fixed(newVal)
                                    viewModel.config.blocks[index] = .spacer(spacer)
                                }
                            ), in: 4...80)
                        }
                    }

                    Button("Usuń spacer", role: .destructive) {
                        viewModel.config.blocks.remove(at: index)
                        selectedBlockID = viewModel.config.blocks.first?.id
                    }
                }
            }
        }
        .formStyle(.grouped)
    }

    private func spacerLabel(_ mode: SpacerMode) -> String {
        switch mode {
        case .flexible: "Spacer (Flex)"
        case let .fixed(len): "Spacer (\(Int(len))pt)"
        }
    }

    private func itemLabel(_ item: DockItemRef) -> String {
        switch item {
        case let .app(bundleId): "App: \(bundleId)"
        case .runningApps: "Uruchomione aplikacje"
        case .workspaces: "Wspólne Widoki"
        case let .appFolder(id): "Folder aplikacji: \(id)"
        case let .diskFolder(id): "Folder dysku: \(id)"
        case .shelf: "Półka (Shelf)"
        case .trash: "Kosz"
        case let .module(id): "Moduł: \(id)"
        }
    }
}

private struct BlockReorderDropDelegate: DropDelegate {
    let targetBlockID: String
    @Binding var blocks: [DockBlock]
    @Binding var draggingBlockID: String?

    func performDrop(info: DropInfo) -> Bool {
        draggingBlockID = nil
        return true
    }

    func dropEntered(info: DropInfo) {
        guard let draggingBlockID,
              draggingBlockID != targetBlockID,
              let fromIdx = blocks.firstIndex(where: { $0.id == draggingBlockID }),
              let toIdx = blocks.firstIndex(where: { $0.id == targetBlockID })
        else { return }

        withAnimation(.easeInOut(duration: 0.15)) {
            let item = blocks.remove(at: fromIdx)
            blocks.insert(item, at: toIdx)
        }
    }
}
