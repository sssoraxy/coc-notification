import Foundation

enum TrackerLink {
    static let widgetSync = URL(string: "rapsvillagetracker://sync")!
    static let widgetRecovery = URL(string: "rapsvillagetracker://recover-widgets")!

    static func importsClipboard(_ url: URL) -> Bool {
        // Old widget timelines may still contain account/upgrade URLs. Treat
        // those taps the same way until WidgetKit replaces the cached entries.
        url.scheme?.lowercased() == "rapsvillagetracker" && ["sync", "account"].contains(url.host?.lowercased() ?? "")
    }
}
