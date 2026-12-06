import SwiftUI

@MainActor
final class UpdateService: ObservableObject {
    static let shared = UpdateService()
    @Published private(set) var latest: ReleaseVersion?
    @Published private(set) var checking = false
    @Published private(set) var failed = false
    @Published private(set) var checkedAt: Date?
    private let defaults: UserDefaults
    private let client: ReleaseUpdateClient
    private var lastAttempt: Date?
    let current: ReleaseVersion
    var available: ReleaseVersion? { latest.flatMap { $0 > current ? $0 : nil } }

    init(defaults: UserDefaults = .standard, client: ReleaseUpdateClient = ReleaseUpdateClient()) {
        self.defaults = defaults; self.client = client
        current = ReleaseVersion(Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "1.5.0")!
        latest = defaults.string(forKey: "release.latestVersion").flatMap(ReleaseVersion.init)
        checkedAt = defaults.object(forKey: "release.checkedAt") as? Date
    }
    func check(force: Bool = false) async {
        guard !checking else { return }
        #if DEBUG
        if ProcessInfo.processInfo.arguments.contains("--ui-testing") {
            latest = ProcessInfo.processInfo.environment["VILLAGE_UI_TEST_UPDATE"].flatMap(ReleaseVersion.init) ?? current
            checkedAt = Date()
            return
        }
        #endif
        if !force {
            if let checkedAt, Date().timeIntervalSince(checkedAt) < 6 * 3600 { return }
            if let lastAttempt, Date().timeIntervalSince(lastAttempt) < 60 { return }
        }
        checking = true
        lastAttempt = Date()
        defer { checking = false }
        do {
            let result = try await client.latest()
            // Keep a previously seen newer version when a mirror still has its old cache.
            latest = max(latest ?? result, result)
            checkedAt = Date()
            failed = false
            defaults.set(latest?.text, forKey: "release.latestVersion")
            defaults.set(checkedAt, forKey: "release.checkedAt")
        } catch is CancellationError { }
        catch { failed = true }
    }
}

struct UpdateStatusView: View {
    @ObservedObject private var updates = UpdateService.shared
    var body: some View {
        if let release = updates.available {
            Link(destination: ReleaseUpdateClient.latestPage) {
                LabeledContent {
                    Text("v" + release.text)
                } label: {
                    Text("有新版本").foregroundStyle(.red)
                }
            }.accessibilityIdentifier("availableRelease")
        } else if updates.checking {
            HStack { ProgressView(); Text("正在检查更新…") }.font(.subheadline)
        } else if updates.checkedAt != nil, !updates.failed {
            Text("当前已是最新版本").font(.subheadline).foregroundStyle(.secondary)
        }
        if updates.failed {
            Text(updates.available == nil ? "暂时无法检查更新，请稍后重试。" : "本次检查失败，保留上次发现的更新。")
                .font(.caption).foregroundStyle(.secondary)
        }
        Button("检查更新") { Task { await updates.check(force: true) } }
            .disabled(updates.checking).accessibilityIdentifier("checkReleaseUpdate")
        Text("更新由你决定，点击新版本可前往 GitHub Releases。")
            .font(.caption).foregroundStyle(.secondary)
            .task { await updates.check() }
    }
}
