import Foundation

/// Watches macOS screenshot output folders for newly saved screenshots and forwards them as PNG data.
@MainActor
final class ScreenshotCaptureMonitor {
    private let onCapture: (Data, URL) -> Void
    private var timer: Timer?
    private var seenPaths: Set<String> = []
    private var startDate = Date()

    init(onCapture: @escaping (Data, URL) -> Void) {
        self.onCapture = onCapture
    }

    func start() {
        guard timer == nil else { return }
        startDate = Date()
        seedExistingFiles()

        let scheduled = Timer(timeInterval: 1.5, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.scanForNewScreenshots()
            }
        }
        scheduled.tolerance = 0.5
        RunLoop.main.add(scheduled, forMode: .common)
        timer = scheduled
    }

    func stop() {
        timer?.invalidate()
        timer = nil
    }

    private func candidateDirectories() -> [URL] {
        var dirs: [URL] = []
        let fm = FileManager.default
        let home = fm.homeDirectoryForCurrentUser

        let domain = "com.apple.screencapture" as CFString
        CFPreferencesAppSynchronize(domain)
        if let customPath = CFPreferencesCopyAppValue("location" as CFString, domain) as? String, !customPath.isEmpty {
            let expanded = (customPath as NSString).expandingTildeInPath
            dirs.append(URL(fileURLWithPath: expanded, isDirectory: true))
        }

        dirs.append(home.appendingPathComponent("Desktop", isDirectory: true))
        dirs.append(home.appendingPathComponent("Pictures/Zrzuty ekranu", isDirectory: true))
        dirs.append(home.appendingPathComponent("Pictures/Screenshots", isDirectory: true))

        var unique: [URL] = []
        var seen: Set<String> = []
        for dir in dirs {
            let std = dir.standardizedFileURL.path
            if !seen.contains(std), fm.fileExists(atPath: std) {
                seen.insert(std)
                unique.append(dir)
            }
        }
        return unique
    }

    private func seedExistingFiles() {
        let fm = FileManager.default
        for dir in candidateDirectories() {
            guard let items = try? fm.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil, options: [.skipsHiddenFiles]) else {
                continue
            }
            for item in items {
                seenPaths.insert(item.path)
            }
        }
    }

    private func scanForNewScreenshots() {
        let directories = candidateDirectories()
        let cutoff = startDate
        let known = seenPaths

        Task.detached(priority: .utility) { [weak self] in
            let fm = FileManager.default
            var discovered: [(URL, Data)] = []

            for dir in directories {
                guard let urls = try? fm.contentsOfDirectory(
                    at: dir,
                    includingPropertiesForKeys: [.creationDateKey, .contentModificationDateKey, .fileSizeKey],
                    options: [.skipsHiddenFiles]
                ) else { continue }

                for url in urls {
                    let path = url.path
                    guard !known.contains(path) else { continue }
                    let ext = url.pathExtension.lowercased()
                    guard ext == "png" || ext == "jpg" || ext == "jpeg" else { continue }

                    let name = url.lastPathComponent.lowercased()
                    let looksLikeScreenshot = name.contains("screenshot")
                        || name.contains("zrzut ekranu")
                        || name.hasPrefix("scr-")
                    guard looksLikeScreenshot else { continue }

                    guard let values = try? url.resourceValues(forKeys: [.creationDateKey, .contentModificationDateKey, .fileSizeKey]),
                          let modDate = values.contentModificationDate ?? values.creationDate,
                          modDate >= cutoff,
                          let size = values.fileSize,
                          size > 256,
                          size <= 12 * 1024 * 1024,
                          let data = try? Data(contentsOf: url)
                    else { continue }

                    discovered.append((url, data))
                }
            }

            guard !discovered.isEmpty else { return }
            await MainActor.run { [weak self] in
                guard let self else { return }
                for (url, data) in discovered {
                    self.seenPaths.insert(url.path)
                    self.onCapture(data, url)
                }
            }
        }
    }
}
