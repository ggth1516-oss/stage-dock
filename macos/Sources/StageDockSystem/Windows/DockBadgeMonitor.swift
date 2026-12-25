@preconcurrency import AppKit
@preconcurrency import ApplicationServices
import Combine
import Foundation
import MacSystemKit

/// Reads unread application badges (`AXStatusLabel`) from macOS Dock items off `@MainActor`.
/// Requires Accessibility permission; produces 0% CPU when disabled or untrusted.
@MainActor
public final class DockBadgeMonitor: ObservableObject {
    @Published public private(set) var badgesByBundleId: [String: String] = [:]

    private var isEnabled = true
    private var workspaceTokens: [NSObjectProtocol] = []
    private var pollTimer: Timer?
    private var isRefreshing = false

    public init() {}

    public func setEnabled(_ enabled: Bool) {
        isEnabled = enabled
        if enabled {
            start()
        } else {
            stop()
            if !badgesByBundleId.isEmpty {
                badgesByBundleId = [:]
            }
        }
    }

    public func start() {
        guard isEnabled else { return }
        if workspaceTokens.isEmpty {
            let nc = NSWorkspace.shared.notificationCenter
            let names: [NSNotification.Name] = [
                NSWorkspace.didLaunchApplicationNotification,
                NSWorkspace.didTerminateApplicationNotification,
                NSWorkspace.didActivateApplicationNotification
            ]
            for name in names {
                let token = nc.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                    Task { @MainActor [weak self] in
                        self?.refreshNow()
                    }
                }
                workspaceTokens.append(token)
            }
        }
        if pollTimer == nil {
            let timer = Timer(timeInterval: 12.0, repeats: true) { [weak self] _ in
                Task { @MainActor [weak self] in
                    self?.refreshNow()
                }
            }
            timer.tolerance = 3.0
            RunLoop.main.add(timer, forMode: .common)
            pollTimer = timer
        }
        refreshNow()
    }

    public func stop() {
        pollTimer?.invalidate()
        pollTimer = nil
        let nc = NSWorkspace.shared.notificationCenter
        for token in workspaceTokens {
            nc.removeObserver(token)
        }
        workspaceTokens.removeAll()
    }

    public func refreshNow() {
        guard isEnabled,
              !isRefreshing,
              PermissionChecker.isAccessibilityTrusted(prompt: false)
        else { return }

        guard let dockPID = NSWorkspace.shared.runningApplications
            .first(where: { $0.bundleIdentifier == "com.apple.dock" })?
            .processIdentifier
        else { return }

        let apps = NSWorkspace.shared.runningApplications.filter { $0.activationPolicy == .regular }
        var byPath: [String: String] = [:]
        var byName: [String: String] = [:]
        var knownIDs = Set<String>()
        for app in apps {
            guard let bid = app.bundleIdentifier else { continue }
            knownIDs.insert(bid)
            if let path = app.bundleURL?.standardizedFileURL.path {
                byPath[path] = bid
            }
            if let name = app.localizedName?.trimmingCharacters(in: .whitespacesAndNewlines), !name.isEmpty {
                byName[name] = bid
            }
        }

        isRefreshing = true
        Task.detached(priority: .utility) { [weak self] in
            let collected = Self.readDockBadgesOffMain(
                dockPID: dockPID,
                knownBundleIds: knownIDs,
                byPath: byPath,
                byName: byName
            )
            await MainActor.run { [weak self] in
                guard let self else { return }
                self.isRefreshing = false
                if self.isEnabled && self.badgesByBundleId != collected {
                    self.badgesByBundleId = collected
                }
            }
        }
    }

    private nonisolated static func readDockBadgesOffMain(
        dockPID: pid_t,
        knownBundleIds: Set<String>,
        byPath: [String: String],
        byName: [String: String]
    ) -> [String: String] {
        let dockElement = AXUIElementCreateApplication(dockPID)
        WindowIDResolver.applyMessagingTimeout(0.4, to: dockElement)
        var result: [String: String] = [:]
        var visited = Set<UnsafeMutableRawPointer>()

        func walk(_ element: AXUIElement, inheritedID: String?, depth: Int) {
            guard depth <= 5 else { return }
            let ptr = Unmanaged.passUnretained(element).toOpaque()
            guard visited.insert(ptr).inserted else { return }

            let bid = resolveBundleID(element, knownBundleIds: knownBundleIds, byPath: byPath, byName: byName) ?? inheritedID
            if let bid, let label = badgeText(of: element) {
                result[bid] = label
            }

            var childrenRef: CFTypeRef?
            guard AXUIElementCopyAttributeValue(element, kAXChildrenAttribute as CFString, &childrenRef) == .success,
                  let children = childrenRef as? [AXUIElement]
            else { return }
            for child in children {
                walk(child, inheritedID: bid, depth: depth + 1)
            }
        }

        walk(dockElement, inheritedID: nil, depth: 0)
        return result
    }

    private nonisolated static func resolveBundleID(
        _ element: AXUIElement,
        knownBundleIds: Set<String>,
        byPath: [String: String],
        byName: [String: String]
    ) -> String? {
        if let axID = stringAttr(element, "AXIdentifier" as CFString), knownBundleIds.contains(axID) {
            return axID
        }
        var urlRef: CFTypeRef?
        if AXUIElementCopyAttributeValue(element, "AXURL" as CFString, &urlRef) == .success {
            if let url = urlRef as? URL, let bid = byPath[url.standardizedFileURL.path] {
                return bid
            }
            if let str = urlRef as? String, let url = URL(string: str), let bid = byPath[url.standardizedFileURL.path] {
                return bid
            }
        }
        if let title = stringAttr(element, kAXTitleAttribute as CFString), let bid = byName[title] {
            return bid
        }
        return nil
    }

    private nonisolated static func badgeText(of element: AXUIElement) -> String? {
        if let status = stringAttr(element, "AXStatusLabel" as CFString) {
            return status
        }
        return nil
    }

    private nonisolated static func stringAttr(_ element: AXUIElement, _ attr: CFString) -> String? {
        var ref: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, attr, &ref) == .success else { return nil }
        if let str = ref as? String {
            let trimmed = str.trimmingCharacters(in: .whitespacesAndNewlines)
            return trimmed.isEmpty ? nil : trimmed
        }
        if let num = ref as? NSNumber {
            return num.stringValue
        }
        return nil
    }
}
