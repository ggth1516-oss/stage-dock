import MacSystemKit
import PhosphorSwift
import SwiftUI

/// Graphical picker powered by `AppScanner` with crisp Retina icons and full-row hit-testing.
struct AppPickerSheet: View {
    enum Mode {
        case singlePick(onPick: (DiscoveredApp) -> Void)
        case multiSelect(selectedBundleIds: Binding<[String]>)
    }

    @ObservedObject var viewModel: SettingsViewModel
    let title: String
    let mode: Mode

    @Environment(\.dismiss) private var dismiss
    @State private var query = ""

    private var filteredApps: [DiscoveredApp] {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return viewModel.installedApps }
        return viewModel.installedApps.filter {
            $0.name.localizedCaseInsensitiveContains(trimmed) ||
            $0.bundleIdentifier.localizedCaseInsensitiveContains(trimmed)
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text(title)
                    .font(.headline)
                Spacer()
                Button("Odśwież") {
                    viewModel.refreshInstalledApps()
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
                .disabled(viewModel.isScanningApps)

                Button("Gotowe") {
                    dismiss()
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.small)
            }

            TextField("Szukaj aplikacji...", text: $query)
                .textFieldStyle(.roundedBorder)

            if viewModel.isScanningApps && viewModel.installedApps.isEmpty {
                ProgressView("Skanowanie aplikacji...")
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if filteredApps.isEmpty {
                Text("Brak pasujących aplikacji.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollView {
                    LazyVStack(spacing: 4) {
                        ForEach(filteredApps) { app in
                            appRow(app)
                        }
                    }
                    .padding(.vertical, 2)
                }
            }
        }
        .padding(16)
        .frame(width: 480, height: 500)
        .onAppear {
            if viewModel.installedApps.isEmpty {
                viewModel.refreshInstalledApps()
            }
        }
    }

    @ViewBuilder
    private func appRow(_ app: DiscoveredApp) -> some View {
        let isSelected: Bool = {
            if case let .multiSelect(binding) = mode {
                return binding.wrappedValue.contains(app.bundleIdentifier)
            }
            return false
        }()

        Button {
            switch mode {
            case let .singlePick(onPick):
                onPick(app)
                dismiss()
            case let .multiSelect(binding):
                if let idx = binding.wrappedValue.firstIndex(of: app.bundleIdentifier) {
                    binding.wrappedValue.remove(at: idx)
                } else {
                    binding.wrappedValue.append(app.bundleIdentifier)
                }
            }
        } label: {
            HStack(spacing: 10) {
                let scale = NSScreen.main?.backingScaleFactor ?? 2.0
                if let cg = IconPipeline.shared.cgImage(
                    forFilePath: app.path.path,
                    pointSize: 30,
                    displayScale: scale,
                    cacheKey: app.id
                ) {
                    TrilinearIconView(cgImage: cg, displayScale: scale)
                        .frame(width: 30, height: 30)
                } else {
                    Ph.appWindow.regular
                        .aspectRatio(contentMode: .fit)
                        .frame(width: 24, height: 24)
                }

                VStack(alignment: .leading, spacing: 1) {
                    Text(app.name)
                        .font(.callout.weight(.medium))
                        .foregroundStyle(.primary)
                    let folderName = app.path.deletingLastPathComponent().lastPathComponent
                    if !folderName.isEmpty {
                        Text(folderName)
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }
                }

                Spacer()

                if case .multiSelect = mode {
                    Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                        .font(.system(size: 16))
                        .foregroundStyle(isSelected ? Color.accentColor : .secondary)
                } else {
                    Text("Dodaj")
                        .font(.caption.weight(.medium))
                        .foregroundStyle(Color.accentColor)
                }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                (isSelected ? Color.accentColor.opacity(0.14) : Color.primary.opacity(0.04)),
                in: RoundedRectangle(cornerRadius: 8, style: .continuous)
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}
