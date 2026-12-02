import Foundation
import AppKit
import Observation
import Security
import os

private let log = Logger(subsystem: "io.github.dhanwanthparameswar.basilisk", category: "updates")

/// In-app updates from the project's GitHub Releases.
///
/// Checks `releases/latest` once a day (and on demand). Installing downloads the release's .zip,
/// checks the app inside is signed by the same Developer ID team and has the same bundle id as
/// this app, swaps it in place of the running bundle and relaunches. Nothing runs unverified, and if
/// the app can't replace itself (read-only location, App Translocation) it opens the release page.
@MainActor
@Observable
final class Updater {
    static let shared = Updater()

    struct Release: Equatable {
        let version: String
        let notes: String
        let page: URL
        let download: URL?
    }

    enum State: Equatable {
        case idle
        case checking
        case upToDate
        case available(Release)
        case downloading(Double)
        case installing
        case failed(String)
    }

    private(set) var state: State = .idle
    /// Set when a check finds an update the user hasn't dismissed; the window shows it as a sheet.
    var prompt: Release?
    /// Result of a check the user asked for (up to date / failed), shown as an alert.
    var message: String?
    private(set) var lastChecked: Date? = UserDefaults.standard.object(forKey: "lastUpdateCheck") as? Date

    var autoCheck: Bool {
        get { access(keyPath: \.autoCheck); return UserDefaults.standard.object(forKey: "autoCheckUpdates") as? Bool ?? true }
        set { withMutation(keyPath: \.autoCheck) { UserDefaults.standard.set(newValue, forKey: "autoCheckUpdates") } }
    }

    static let repo = "DhanwanthParameswar/basilisk-v4-pro-macos"
    private static let teamID = "Q6VZV3RC8P"
    static var currentVersion: String { Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0" }

    private var timer: Timer?
    private var downloadObservation: NSKeyValueObservation?

    var available: Release? {
        if case .available(let r) = state { return r }
        return nil
    }

    // MARK: - Checking

    /// Starts the daily background check (first one shortly after launch).
    func startAutomaticChecks() {
        timer?.invalidate()
        let t = Timer(timeInterval: 3600, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.checkIfDue() }
        }
        t.tolerance = 600
        RunLoop.main.add(t, forMode: .common)
        timer = t
        Task {
            try? await Task.sleep(for: .seconds(8))
            checkIfDue()
        }
    }

    private func checkIfDue() {
        guard autoCheck else { return }
        if let last = lastChecked, Date().timeIntervalSince(last) < 20 * 3600 { return }
        Task { await check(userInitiated: false) }
    }

    func check(userInitiated: Bool) async {
        switch state {
        case .checking, .downloading, .installing: return
        default: break
        }
        state = .checking
        do {
            let release = try await fetchLatest()
            lastChecked = Date()
            UserDefaults.standard.set(lastChecked, forKey: "lastUpdateCheck")
            if Self.isNewer(release.version, than: Self.currentVersion) {
                state = .available(release)
                let skipped = UserDefaults.standard.string(forKey: "skippedUpdateVersion")
                if userInitiated || skipped != release.version { prompt = release }
                log.info("update available: \(release.version, privacy: .public)")
            } else {
                state = .upToDate
                if userInitiated { message = "You're up to date. Basilisk \(Self.currentVersion) is the latest version." }
            }
        } catch {
            state = userInitiated ? .failed("Couldn't check for updates: \(error.localizedDescription)") : .idle
            if userInitiated { message = "Couldn't check for updates: \(error.localizedDescription)" }
            log.error("update check failed: \(error.localizedDescription, privacy: .public)")
        }
    }

    func skip(_ release: Release) {
        UserDefaults.standard.set(release.version, forKey: "skippedUpdateVersion")
        prompt = nil
    }

    private func fetchLatest() async throws -> Release {
        // BASILISK_UPDATE_FEED points at a stand-in release JSON for testing; downloads are still verified.
        let feed = ProcessInfo.processInfo.environment["BASILISK_UPDATE_FEED"].flatMap(URL.init(string:))
            ?? URL(string: "https://api.github.com/repos/\(Self.repo)/releases/latest")!
        var req = URLRequest(url: feed)
        req.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        req.setValue("Basilisk-macOS/\(Self.currentVersion)", forHTTPHeaderField: "User-Agent")
        req.cachePolicy = .reloadIgnoringLocalCacheData
        req.timeoutInterval = 20
        let (data, response) = try await URLSession.shared.data(for: req)
        guard (response as? HTTPURLResponse).map({ $0.statusCode == 200 }) ?? feed.isFileURL else { throw UpdateError.server }

        struct Asset: Decodable { let name: String; let browser_download_url: URL }
        struct Payload: Decodable { let tag_name: String; let body: String?; let html_url: URL; let assets: [Asset]; let draft: Bool; let prerelease: Bool }
        let p = try JSONDecoder().decode(Payload.self, from: data)
        guard !p.draft, !p.prerelease else { throw UpdateError.server }
        let zip = p.assets.first { $0.name.hasSuffix(".zip") && $0.name.localizedCaseInsensitiveContains("basilisk") }
            ?? p.assets.first { $0.name.hasSuffix(".zip") }
        let version = p.tag_name.trimmingCharacters(in: CharacterSet(charactersIn: "vV"))
        return Release(version: version, notes: p.body ?? "", page: p.html_url, download: zip?.browser_download_url)
    }

    /// Numeric dotted comparison: 1.10 > 1.9, 1.3.1 > 1.3.
    static func isNewer(_ a: String, than b: String) -> Bool {
        let pa = a.split(separator: ".").map { Int($0) ?? 0 }, pb = b.split(separator: ".").map { Int($0) ?? 0 }
        for i in 0..<max(pa.count, pb.count) {
            let x = i < pa.count ? pa[i] : 0, y = i < pb.count ? pb[i] : 0
            if x != y { return x > y }
        }
        return false
    }

    // MARK: - Installing

    /// Where the running app lives, if it can replace itself there.
    private var replaceableBundle: URL? {
        let url = Bundle.main.bundleURL
        guard url.pathExtension == "app",
              !url.path.contains("/AppTranslocation/"),
              FileManager.default.isWritableFile(atPath: url.deletingLastPathComponent().path) else { return nil }
        return url
    }

    func install(_ release: Release) async {
        guard let download = release.download, let target = replaceableBundle else {
            prompt = nil
            NSWorkspace.shared.open(release.page)
            state = .available(release)
            return
        }
        state = .downloading(0)
        let work = FileManager.default.temporaryDirectory.appendingPathComponent("basilisk-update-\(UUID().uuidString)")
        do {
            try FileManager.default.createDirectory(at: work, withIntermediateDirectories: true)
            let zip = try await fetch(download, into: work)
            state = .installing
            let unpacked = work.appendingPathComponent("unpacked")
            try await Self.run("/usr/bin/ditto", ["-x", "-k", zip.path, unpacked.path])
            guard let app = try FileManager.default.contentsOfDirectory(at: unpacked, includingPropertiesForKeys: nil)
                    .first(where: { $0.pathExtension == "app" }) else { throw UpdateError.badArchive }
            try verify(app, expecting: release.version)
            try? await Self.run("/usr/bin/xattr", ["-dr", "com.apple.quarantine", app.path])

            // Swap the bundles; the old one goes to the Trash rather than being deleted outright.
            let backup = work.appendingPathComponent("previous.app")
            try FileManager.default.moveItem(at: target, to: backup)
            do {
                try FileManager.default.moveItem(at: app, to: target)
            } catch {
                try? FileManager.default.moveItem(at: backup, to: target)
                throw error
            }
            try? FileManager.default.trashItem(at: backup, resultingItemURL: nil)
            log.info("installed \(release.version, privacy: .public), relaunching")
            relaunch(target)
        } catch {
            try? FileManager.default.removeItem(at: work)
            state = .available(release)
            prompt = nil
            message = "The update couldn't be installed: \(error.localizedDescription)"
            log.error("install failed: \(error.localizedDescription, privacy: .public)")
        }
    }

    private func fetch(_ url: URL, into dir: URL) async throws -> URL {
        try await withCheckedThrowingContinuation { (cont: CheckedContinuation<URL, Error>) in
            let task = URLSession.shared.downloadTask(with: url) { tmp, response, error in
                if let error { cont.resume(throwing: error); return }
                guard let tmp, (response as? HTTPURLResponse).map({ $0.statusCode == 200 }) ?? url.isFileURL else {
                    cont.resume(throwing: UpdateError.server); return
                }
                let dest = dir.appendingPathComponent("update.zip")
                do { try FileManager.default.moveItem(at: tmp, to: dest); cont.resume(returning: dest) }
                catch { cont.resume(throwing: error) }
            }
            downloadObservation = task.progress.observe(\.fractionCompleted) { [weak self] p, _ in
                let f = p.fractionCompleted
                Task { @MainActor in
                    if case .downloading = self?.state { self?.state = .downloading(f) }
                }
            }
            task.resume()
        }
    }

    /// The new app must be validly signed by our Developer ID team, carry our bundle id and be the
    /// version the release claims.
    private func verify(_ app: URL, expecting version: String) throws {
        var code: SecStaticCode?
        guard SecStaticCodeCreateWithPath(app as CFURL, [], &code) == errSecSuccess, let code else {
            throw UpdateError.untrusted
        }
        let bundleID = Bundle.main.bundleIdentifier ?? "io.github.dhanwanthparameswar.basilisk"
        let text = "anchor apple generic and identifier \"\(bundleID)\" and certificate leaf[subject.OU] = \"\(Self.teamID)\""
        var requirement: SecRequirement?
        guard SecRequirementCreateWithString(text as CFString, [], &requirement) == errSecSuccess, let requirement,
              SecStaticCodeCheckValidity(code, SecCSFlags(rawValue: kSecCSCheckAllArchitectures | kSecCSStrictValidate),
                                         requirement) == errSecSuccess else {
            throw UpdateError.untrusted
        }
        let info = NSDictionary(contentsOf: app.appendingPathComponent("Contents/Info.plist"))
        guard let v = info?["CFBundleShortVersionString"] as? String, v == version || Self.isNewer(v, than: Self.currentVersion) else {
            throw UpdateError.badArchive
        }
    }

    private func relaunch(_ app: URL) {
        let pid = ProcessInfo.processInfo.processIdentifier
        let script = "while /bin/kill -0 \(pid) 2>/dev/null; do /bin/sleep 0.2; done; /usr/bin/open \"$0\""
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/bin/sh")
        p.arguments = ["-c", script, app.path]
        try? p.run()
        // AppKit ignores terminate while a sheet is up, so dismiss ours first; exit hard if
        // something else still holds the app open.
        prompt = nil
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { NSApp.terminate(nil) }
        DispatchQueue.main.asyncAfter(deadline: .now() + 5) { exit(0) }
    }

    private static func run(_ tool: String, _ args: [String]) async throws {
        try await withCheckedThrowingContinuation { (cont: CheckedContinuation<Void, Error>) in
            let p = Process()
            p.executableURL = URL(fileURLWithPath: tool)
            p.arguments = args
            p.terminationHandler = { proc in
                proc.terminationStatus == 0 ? cont.resume() : cont.resume(throwing: UpdateError.badArchive)
            }
            do { try p.run() } catch { cont.resume(throwing: error) }
        }
    }
}

enum UpdateError: LocalizedError {
    case server, badArchive, untrusted
    var errorDescription: String? {
        switch self {
        case .server: "GitHub didn't return the release."
        case .badArchive: "The download wasn't a valid Basilisk release."
        case .untrusted: "The download isn't signed by Basilisk's developer, so it wasn't installed."
        }
    }
}
