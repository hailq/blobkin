import ServiceManagement
import SwiftUI

/// Opening at login. macOS 13 and newer have a switch for it; macOS 12 gets a small file in the person's own
/// Library that opens Blobkin, wherever the app is. Turning it off removes both, also after a macOS update.
enum LoginItem {
    static let file = NSHomeDirectory() + "/Library/LaunchAgents/io.github.hailq.blobkin.login.plist"

    static var on: Bool {
        if FileManager.default.fileExists(atPath: file) { return true }
        if #available(macOS 13, *) { return SMAppService.mainApp.status == .enabled }
        return false
    }

    static func set(_ on: Bool) throws {
        if !on, FileManager.default.fileExists(atPath: file) { try FileManager.default.removeItem(atPath: file) }
        if #available(macOS 13, *) {
            if on { try SMAppService.mainApp.register() } else if SMAppService.mainApp.status == .enabled { try SMAppService.mainApp.unregister() }
        } else if on, let id = Bundle.main.bundleIdentifier { try write(id, to: file) }
    }

    static func write(_ id: String, to file: String) throws {
        let job: [String: Any] = ["Label": id + ".login", "ProgramArguments": ["/usr/bin/open", "-b", id], "RunAtLoad": true, "LimitLoadToSessionType": "Aqua"]
        let url = URL(fileURLWithPath: file)
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try PropertyListSerialization.data(fromPropertyList: job, format: .xml, options: 0).write(to: url, options: .atomic)
    }
}

/// What macOS calls its own settings app.
var macSettings: String { if #available(macOS 13, *) { "System Settings" } else { "System Preferences" } }

extension View {
    /// Without this, on macOS before 13.3, the page can bounce a little even when everything fits.
    @ViewBuilder func calmScroll() -> some View {
        if #available(macOS 13.3, *) { scrollBounceBehavior(.basedOnSize) } else { self }
    }
}

/// Fahrenheit is for the US. Britain measures some things its own way, but its weather is in Celsius.
var usesFahrenheit: Bool { if #available(macOS 13, *) { Locale.current.measurementSystem == .us } else { !Locale.current.usesMetricSystem && Locale.current.regionCode != "GB" } }
