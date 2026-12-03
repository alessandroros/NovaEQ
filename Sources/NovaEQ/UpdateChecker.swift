import AppKit
import Foundation

/// Checks GitHub once a day for a newer NovaEQ release.
///
/// This is NovaEQ's only network request: one anonymous GET to the public GitHub API,
/// and it can be turned off in Settings.
@MainActor
final class UpdateChecker: ObservableObject {
    struct Release: Equatable { let version: String; let url: URL }

    static let shared = UpdateChecker()

    @Published private(set) var available: Release?
    @Published private(set) var enabled: Bool

    let currentVersion = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0"
    /// Installed with Homebrew: updating means `brew upgrade`, not downloading the zip
    let installedWithBrew = ["/opt/homebrew/Caskroom/novaeq", "/usr/local/Caskroom/novaeq"]
        .contains { FileManager.default.fileExists(atPath: $0) }
    static let brewCommand = "brew upgrade --cask novaeq"

    private static let latestURL = URL(string: "https://api.github.com/repos/alessandroros/NovaEQ/releases/latest")!
    private var timer: Timer?

    private init() {
        let args = CommandLine.arguments
        enabled = UserDefaults.standard.object(forKey: "checkForUpdates") as? Bool ?? true
        if args.contains("--demo-update") {
            // screenshots / design work: pretend a newer release exists
            available = Release(version: "9.9.9", url: URL(string: "https://github.com/alessandroros/NovaEQ/releases")!)
            return
        }
        guard !args.contains("--demo") else { return }
        // first check shortly after launch, then once a day
        Task { try? await Task.sleep(for: .seconds(10)); await check() }
        timer = Timer.scheduledTimer(withTimeInterval: 24 * 3600, repeats: true) { [weak self] _ in
            Task { await self?.check() }
        }
    }

    func setEnabled(_ on: Bool) {
        enabled = on
        UserDefaults.standard.set(on, forKey: "checkForUpdates")
        if on { Task { await check() } } else { available = nil }
    }

    func check() async {
        guard enabled else { return }
        var request = URLRequest(url: Self.latestURL, timeoutInterval: 15)
        request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        request.setValue("NovaEQ/\(currentVersion)", forHTTPHeaderField: "User-Agent")
        guard let (data, response) = try? await URLSession.shared.data(for: request),
              (response as? HTTPURLResponse)?.statusCode == 200,
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let tag = json["tag_name"] as? String,
              let page = (json["html_url"] as? String).flatMap(URL.init(string:))
        else { return } // offline or rate-limited: try again tomorrow
        let version = tag.hasPrefix("v") ? String(tag.dropFirst()) : tag
        available = Self.isNewer(version, than: currentVersion) ? Release(version: version, url: page) : nil
    }

    /// Opens the release page, or for Homebrew installs copies the upgrade command
    func install() {
        guard let available else { return }
        if installedWithBrew {
            NSPasteboard.general.clearContents()
            NSPasteboard.general.setString(Self.brewCommand, forType: .string)
        } else {
            NSWorkspace.shared.open(available.url)
        }
    }

    /// Numeric comparison of dotted versions: 1.10.0 > 1.9.2
    static func isNewer(_ a: String, than b: String) -> Bool {
        let x = a.split(separator: ".").map { Int($0) ?? 0 }, y = b.split(separator: ".").map { Int($0) ?? 0 }
        for i in 0..<max(x.count, y.count) {
            let l = i < x.count ? x[i] : 0, r = i < y.count ? y[i] : 0
            if l != r { return l > r }
        }
        return false
    }
}
