import Foundation

/// Monitors the user's Trash directory to provide dynamic empty vs. full icon state and item count.
@MainActor
public final class TrashMonitor: ObservableObject {
    @Published public private(set) var itemCount: Int = 0

    private var timer: Timer?
    private let trashURL: URL?

    public init(fileManager: FileManager = .default) {
        self.trashURL = fileManager.urls(for: .trashDirectory, in: .userDomainMask).first
    }

    public func start() {
        refreshNow()
        guard timer == nil else { return }
        let scheduled = Timer(timeInterval: 8.0, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.refreshNow()
            }
        }
        scheduled.tolerance = 2.0
        RunLoop.main.add(scheduled, forMode: .common)
        timer = scheduled
    }

    public func stop() {
        timer?.invalidate()
        timer = nil
    }

    public func refreshNow() {
        guard let trashURL else { return }
        Task.detached(priority: .utility) { [weak self] in
            let contents = (try? FileManager.default.contentsOfDirectory(
                at: trashURL,
                includingPropertiesForKeys: nil,
                options: [.skipsHiddenFiles]
            )) ?? []
            let count = contents.count
            await MainActor.run { [weak self] in
                if let self, self.itemCount != count {
                    self.itemCount = count
                }
            }
        }
    }
}
