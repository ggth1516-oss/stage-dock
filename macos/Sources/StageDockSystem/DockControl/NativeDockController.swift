import AppKit
import Foundation
import StageDockCore

/// Safely hides/restores the native macOS Dock and manages a crash-safe watchdog LaunchAgent.
@MainActor
public final class NativeDockController {
    private struct DockPriorState: Codable {
        let autohide: Bool
        let autohideDelay: Double?
        let timestamp: Date
    }

    private let domain = "com.apple.dock" as CFString
    private let hiddenDelay: Double = 1000.0
    private let launchAgentLabel = "com.studio.stagedock.watchdog"
    private let watchdogQueue = DispatchQueue(label: "com.studio.stagedock.watchdog", qos: .utility)

    private let appSupportDir: URL
    private let stateFileURL: URL
    private let envStateFileURL: URL
    private let watchdogScriptURL: URL
    private let launchAgentURL: URL

    public init(fileManager: FileManager = .default) {
        let home = fileManager.homeDirectoryForCurrentUser
        self.appSupportDir = home
            .appendingPathComponent("Library/Application Support/StageDock", isDirectory: true)
        self.stateFileURL = appSupportDir.appendingPathComponent("dock-prior-state.json")
        self.envStateFileURL = appSupportDir.appendingPathComponent("dock-prior-state.env")
        self.watchdogScriptURL = appSupportDir.appendingPathComponent("dock-watchdog.sh")
        self.launchAgentURL = home
            .appendingPathComponent("Library/LaunchAgents", isDirectory: true)
            .appendingPathComponent("\(launchAgentLabel).plist")
    }

    public var isNativeDockHidden: Bool {
        CFPreferencesAppSynchronize(domain)
        let autohide = CFPreferencesCopyAppValue("autohide" as CFString, domain) as? Bool ?? false
        let delay = CFPreferencesCopyAppValue("autohide-delay" as CFString, domain) as? Double ?? 0
        return autohide && delay >= hiddenDelay
    }

    public var nativeDockEdge: DisplayEdge {
        CFPreferencesAppSynchronize(domain)
        let raw = (CFPreferencesCopyAppValue("orientation" as CFString, domain) as? String ?? "bottom").lowercased()
        return switch raw {
        case "left": .left
        case "right": .right
        case "top": .top
        default: .bottom
        }
    }

    public var isNativeDockAutohideEnabled: Bool {
        CFPreferencesAppSynchronize(domain)
        return CFPreferencesCopyAppValue("autohide" as CFString, domain) as? Bool ?? false
    }

    public func hideNativeDock() {
        ensurePriorStateCaptured()
        applyDockSettings(autohide: true, autohideDelay: hiddenDelay)
        installWatchdog()
    }

    public func restoreNativeDock() {
        if let prior = readPriorState() {
            applyDockSettings(autohide: prior.autohide, autohideDelay: prior.autohideDelay)
            try? FileManager.default.removeItem(at: stateFileURL)
            try? FileManager.default.removeItem(at: envStateFileURL)
        } else if isNativeDockHidden {
            applyDockSettings(autohide: false, autohideDelay: nil)
        }
        removeWatchdog()
    }

    // MARK: - Prior State Persistence

    private func ensurePriorStateCaptured() {
        guard !FileManager.default.fileExists(atPath: stateFileURL.path) else { return }
        CFPreferencesAppSynchronize(domain)
        let currentAutohide = CFPreferencesCopyAppValue("autohide" as CFString, domain) as? Bool ?? false
        let currentDelay = CFPreferencesCopyAppValue("autohide-delay" as CFString, domain) as? Double

        let prior = DockPriorState(
            autohide: currentAutohide,
            autohideDelay: currentDelay,
            timestamp: Date()
        )
        do {
            try FileManager.default.createDirectory(at: appSupportDir, withIntermediateDirectories: true)
            let encoder = JSONEncoder()
            encoder.dateEncodingStrategy = .iso8601
            let data = try encoder.encode(prior)
            try data.write(to: stateFileURL, options: .atomic)

            let delayLine = currentDelay.map { "PRIOR_DELAY='\($0)'" } ?? "PRIOR_DELAY=''"
            let envContent = """
            PRIOR_AUTOHIDE='\(currentAutohide ? "true" : "false")'
            \(delayLine)
            """
            try envContent.write(to: envStateFileURL, atomically: true, encoding: .utf8)
        } catch {
            // Best-effort capture
        }
    }

    private func readPriorState() -> DockPriorState? {
        guard let data = try? Data(contentsOf: stateFileURL) else { return nil }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return try? decoder.decode(DockPriorState.self, from: data)
    }

    private func applyDockSettings(autohide: Bool, autohideDelay: Double?) {
        CFPreferencesSetAppValue("autohide" as CFString, autohide as CFBoolean, domain)
        if let autohideDelay {
            CFPreferencesSetAppValue("autohide-delay" as CFString, autohideDelay as CFNumber, domain)
        } else {
            CFPreferencesSetAppValue("autohide-delay" as CFString, nil, domain)
        }
        CFPreferencesAppSynchronize(domain)

        let proc = Process()
        proc.executableURL = URL(fileURLWithPath: "/usr/bin/killall")
        proc.arguments = ["Dock"]
        proc.standardError = FileHandle.nullDevice
        Task.detached(priority: .utility) {
            try? proc.run()
            proc.waitUntilExit()
        }
    }

    // MARK: - Crash-Safe Watchdog LaunchAgent

    private func installWatchdog() {
        do {
            try FileManager.default.createDirectory(at: appSupportDir, withIntermediateDirectories: true)
            try FileManager.default.createDirectory(
                at: launchAgentURL.deletingLastPathComponent(),
                withIntermediateDirectories: true
            )

            let script = """
            #!/bin/zsh
            set -euo pipefail
            STATE_FILE='\(stateFileURL.path)'
            ENV_FILE='\(envStateFileURL.path)'
            PLIST_FILE='\(launchAgentURL.path)'
            AGENT_TARGET="gui/$(/usr/bin/id -u)/\(launchAgentLabel)"
            if /usr/bin/pgrep -x "StageDockApp" >/dev/null 2>&1; then
              exit 0
            fi
            if [[ -f "$ENV_FILE" ]]; then
              PRIOR_AUTOHIDE="false"
              PRIOR_DELAY=""
              source "$ENV_FILE"
              /usr/bin/defaults write com.apple.dock autohide -bool "$PRIOR_AUTOHIDE"
              if [[ -n "$PRIOR_DELAY" ]]; then
                /usr/bin/defaults write com.apple.dock autohide-delay -float "$PRIOR_DELAY"
              else
                /usr/bin/defaults delete com.apple.dock autohide-delay >/dev/null 2>&1 || true
              fi
              /usr/bin/killall Dock >/dev/null 2>&1 || true
              rm -f "$STATE_FILE" "$ENV_FILE"
            fi
            rm -f "$PLIST_FILE"
            /bin/launchctl bootout "$AGENT_TARGET" >/dev/null 2>&1 || true
            """
            try script.write(to: watchdogScriptURL, atomically: true, encoding: .utf8)
            try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: watchdogScriptURL.path)

            let plist = """
            <?xml version="1.0" encoding="UTF-8"?>
            <!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
            <plist version="1.0">
            <dict>
                <key>Label</key>
                <string>\(launchAgentLabel)</string>
                <key>ProgramArguments</key>
                <array>
                    <string>/bin/zsh</string>
                    <string>\(watchdogScriptURL.path)</string>
                </array>
                <key>StartInterval</key>
                <integer>15</integer>
                <key>RunAtLoad</key>
                <true/>
            </dict>
            </plist>
            """
            try plist.write(to: launchAgentURL, atomically: true, encoding: .utf8)

            let uid = getuid()
            let label = launchAgentLabel
            let plistPath = launchAgentURL.path
            watchdogQueue.async {
                Self.runLaunchctlOffMain(["bootout", "gui/\(uid)/\(label)"])
                Self.runLaunchctlOffMain(["bootstrap", "gui/\(uid)", plistPath])
            }
        } catch {
            // Non-fatal
        }
    }

    private func removeWatchdog() {
        let uid = getuid()
        let label = launchAgentLabel
        let agentURL = launchAgentURL
        let scriptURL = watchdogScriptURL
        watchdogQueue.async {
            Self.runLaunchctlOffMain(["bootout", "gui/\(uid)/\(label)"])
            try? FileManager.default.removeItem(at: agentURL)
            try? FileManager.default.removeItem(at: scriptURL)
        }
    }

    @discardableResult
    private nonisolated static func runLaunchctlOffMain(_ args: [String]) -> Int32 {
        let proc = Process()
        proc.executableURL = URL(fileURLWithPath: "/bin/launchctl")
        proc.arguments = args
        proc.standardOutput = FileHandle.nullDevice
        proc.standardError = FileHandle.nullDevice
        try? proc.run()
        proc.waitUntilExit()
        return proc.terminationStatus
    }
}
