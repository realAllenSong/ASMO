#if os(macOS)
import AppKit
import Observation
import SwiftUI

/// Updates the way Claude and ChatGPT's Mac apps do: a quiet check shortly after launch and every few hours, the new
/// version downloaded and checked in the background (same developer's signature, a mirror's checksum), then a small
/// 「重启以更新」 at the top right that swaps it in and reopens at once. Not clicked, it goes in when 逐日 quits, so
/// the next launch is the new version. Downloaded from where the network is: in mainland China ModelScope (a CDN
/// inside China), then dl.entropinia.com, then GitHub; elsewhere GitHub, then dl.entropinia.com, then ModelScope.
/// The rules live in `UpdateSources` (ASMO/Domain), where the tests can reach them.
@MainActor
@Observable
final class Updater {
    struct Release: Equatable {
        var version: String
        var page: URL
        var notes: String
        /// Every place that has this version, best first, each with the SHA-256 to hold the zip to (from a mirror's
        /// manifest; nil only when no mirror lists this version yet).
        var downloads: [UpdatePick.Download]
        /// The first place it will be downloaded from.
        var zip: URL { downloads[0].zip }
    }

    enum State: Equatable {
        case idle, checking, upToDate, downloading, installing
        /// Downloaded and checked: one click (or quitting) puts it in.
        case ready
        case failed(String)
    }

    static let shared = Updater()

    var available: Release?
    var state: State = .idle
    /// The new app, downloaded and checked, waiting to be put in.
    private var staged: URL?
    private var swapping = false

    static var currentVersion: String { Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0" }

    /// Shortly after launch, then every four hours while the app stays open. A newer version downloads on its own.
    func checkInBackground() {
        Task {
            try? await Task.sleep(for: .seconds(8))
            while !Task.isCancelled {
                await check()
                if available != nil, staged == nil { prepare() }
                try? await Task.sleep(for: .seconds(4 * 3600))
            }
        }
    }

    func check() async {
        guard state != .downloading, state != .installing, state != .ready else { return }
        state = .checking
        // All three sources are asked at once and the newest version any of them lists wins, so a mirror that is
        // behind never hides a newer release; where the Mac is only decides which one it is downloaded from first.
        async let china = Self.inMainlandChina()
        async let github = Self.listing(UpdateSources.githubAPI, read: UpdateSources.github)
        async let r2 = Self.listing(UpdateSources.r2Manifest, read: UpdateSources.r2)
        async let modelscope = Self.listing(UpdateSources.modelscopeManifest, read: UpdateSources.modelscope)
        let listings = [await github, await r2, await modelscope].compactMap { $0 }
        guard let pick = UpdateSources.pick(listings, inMainlandChina: await china), !pick.downloads.isEmpty else {
            state = .failed(String(localized: "暂时连不上更新服务器，稍后再试。"))
            return
        }
        if Self.isNewer(pick.version, than: Self.currentVersion) {
            available = Release(version: pick.version, page: pick.page, notes: pick.notes, downloads: pick.downloads)
            state = .idle
        } else {
            available = nil
            state = .upToDate
        }
    }

    /// Where this network reaches the internet, as the mirror's CDN sees it (Cloudflare's trace on our own domain:
    /// nothing goes anywhere else); a proxy abroad counts as abroad, since that is the way the download would take
    /// too. When the trace doesn't answer, a Mac set to a mainland China time zone counts as in China.
    static func inMainlandChina() async -> Bool {
        var country: String?
        if let url = URL(string: "https://dl.entropinia.com/cdn-cgi/trace") {
            var request = URLRequest(url: url, timeoutInterval: 6)
            request.cachePolicy = .reloadIgnoringLocalCacheData
            if let (data, response) = try? await URLSession.shared.data(for: request),
               (response as? HTTPURLResponse)?.statusCode == 200 {
                country = UpdateSources.traceCountry(String(decoding: data, as: UTF8.self))
            }
        }
        return UpdateSources.inMainlandChina(traceCountry: country, timeZone: TimeZone.current.identifier)
    }

    /// One source's idea of the latest release; nil if it doesn't answer in time or answers with something else.
    private static func listing(_ url: URL, read: (Data) -> UpdateListing?) async -> UpdateListing? {
        var request = URLRequest(url: url, timeoutInterval: 15)
        request.cachePolicy = .reloadIgnoringLocalCacheData
        request.setValue("ASMO-Updater", forHTTPHeaderField: "User-Agent")
        if url.host == "api.github.com" { request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept") }
        guard let (data, response) = try? await URLSession.shared.data(for: request),
              (response as? HTTPURLResponse)?.statusCode == 200 else { return nil }
        return read(data)
    }

    static func isNewer(_ remote: String, than local: String) -> Bool {
        UpdateSources.isNewer(remote, than: local)
    }

    /// Where it can be put in by itself: a build signed by the developer, in a folder 逐日 may write to.
    private var canSwap: Bool {
        Self.teamIdentifier(of: Bundle.main.bundleURL) != nil
            && FileManager.default.isWritableFile(atPath: Bundle.main.bundleURL.deletingLastPathComponent().path)
    }

    /// Downloads and checks the release in the background; when it's done, 「重启以更新」 shows.
    func prepare() {
        guard let release = available, staged == nil, state != .downloading else { return }
        guard let team = Self.teamIdentifier(of: Bundle.main.bundleURL), canSwap else { return }
        state = .downloading
        Task {
            do {
                let folder = AppPaths.caches.appendingPathComponent("updates/\(release.version)", isDirectory: true)
                try? FileManager.default.removeItem(at: folder)
                try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
                let zip = folder.appendingPathComponent("ASMO.zip")
                // Each place in turn until one gives a zip that matches its checksum.
                var lastError: Error = Failure(String(localized: "暂时连不上更新服务器，稍后再试。"))
                var got = false
                for source in release.downloads {
                    do {
                        try? FileManager.default.removeItem(at: zip)
                        let (download, _) = try await URLSession.shared.download(from: source.zip)
                        try FileManager.default.moveItem(at: download, to: zip)
                        if let sum = source.sha256, try Self.sha256(of: zip) != sum {
                            throw Failure(String(localized: "下载的文件不完整。"))
                        }
                        got = true
                        break
                    } catch {
                        lastError = error
                    }
                }
                guard got else { throw lastError }
                try Self.run("/usr/bin/ditto", ["-x", "-k", zip.path, folder.path])
                try? FileManager.default.removeItem(at: zip)
                let fresh = folder.appendingPathComponent("ASMO.app")
                guard FileManager.default.fileExists(atPath: fresh.path) else { throw Failure(String(localized: "下载的文件里没有 逐日。")) }
                try Self.run("/usr/bin/codesign", ["--verify", "--deep", "--strict", fresh.path])
                guard Self.teamIdentifier(of: fresh) == team else { throw Failure(String(localized: "新版本的签名和当前的不一致，已停止更新。")) }
                staged = fresh
                state = .ready
            } catch {
                state = .failed((error as? Failure)?.message ?? error.localizedDescription)
            }
        }
    }

    /// 「重启以更新」: the downloaded version goes in and opens now. Before it's downloaded (Settings), it downloads
    /// first; a build that can't be swapped opens the release page.
    func install() {
        guard let release = available else { return }
        guard canSwap else { NSWorkspace.shared.open(release.page); return }
        guard let staged else { prepare(); return }
        state = .installing
        do {
            try Self.swap(target: Bundle.main.bundleURL, fresh: staged, reopen: true)
            swapping = true
            NSApp.terminate(nil)
        } catch {
            state = .failed(error.localizedDescription)
        }
    }

    /// 逐日 is quitting with a downloaded version waiting: it goes in now, and the next launch is the new version.
    func installOnQuit() {
        guard !swapping, let staged else { return }
        swapping = true
        try? Self.swap(target: Bundle.main.bundleURL, fresh: staged, reopen: false)
    }

    private static func sha256(of file: URL) throws -> String {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/shasum")
        process.arguments = ["-a", "256", file.path]
        let pipe = Pipe()
        process.standardOutput = pipe
        try process.run()
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        return String(decoding: data, as: UTF8.self).split(separator: " ").first.map(String.init)?.lowercased() ?? ""
    }

    private struct Failure: Error {
        let message: String
        init(_ message: String) { self.message = message }
    }

    /// A small script waits for this app to quit, moves the new one into place (the old one comes back if that
    /// fails), clears the download quarantine and, for 「重启以更新」, opens it.
    private static func swap(target: URL, fresh: URL, reopen: Bool) throws {
        let quote = { (path: String) in "'" + path.replacingOccurrences(of: "'", with: "'\\''") + "'" }
        let old = target.path + ".old"
        let script = """
        while /bin/kill -0 \(ProcessInfo.processInfo.processIdentifier) 2>/dev/null; do /bin/sleep 0.2; done
        /bin/rm -rf \(quote(old))
        if /bin/mv \(quote(target.path)) \(quote(old)) && /bin/mv \(quote(fresh.path)) \(quote(target.path)); then
            /bin/rm -rf \(quote(old))
        else
            [ -e \(quote(target.path)) ] || /bin/mv \(quote(old)) \(quote(target.path))
        fi
        /usr/bin/xattr -dr com.apple.quarantine \(quote(target.path)) 2>/dev/null
        /bin/rm -rf \(quote(fresh.deletingLastPathComponent().path))
        \(reopen ? "/usr/bin/open " + quote(target.path) : "")
        """
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/bin/bash")
        process.arguments = ["-c", script]
        try process.run()
    }

    private static func run(_ tool: String, _ arguments: [String]) throws {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: tool)
        process.arguments = arguments
        process.standardOutput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice
        try process.run()
        process.waitUntilExit()
        guard process.terminationStatus == 0 else { throw Failure(String(localized: "更新文件没有通过检查。")) }
    }

    /// The developer team that signed an app, or nil for an unsigned / locally signed build.
    static func teamIdentifier(of app: URL) -> String? {
        var code: SecStaticCode?
        guard SecStaticCodeCreateWithPath(app as CFURL, [], &code) == errSecSuccess, let code else { return nil }
        var info: CFDictionary?
        guard SecCodeCopySigningInformation(code, SecCSFlags(rawValue: kSecCSSigningInformation), &info) == errSecSuccess,
              let values = info as? [String: Any] else { return nil }
        return values[kSecCodeInfoTeamIdentifier as String] as? String
    }
}

/// 「重启以更新」, top right, once a new version is downloaded and checked: a click puts it in and reopens 逐日.
struct UpdateBadge: View {
    let theme: PlannerTheme
    @State private var updater = Updater.shared

    var body: some View {
        if updater.state == .ready || updater.state == .installing, let release = updater.available {
            Button { updater.install() } label: {
                HStack(spacing: 5) {
                    Image(systemName: "arrow.down.circle.fill").font(.system(size: 12, weight: .semibold))
                    Text(updater.state == .installing ? String(localized: "正在更新…") : String(localized: "重启以更新"))
                        .font(.system(size: 12, weight: .medium))
                }
                .foregroundStyle(theme.accent)
                .padding(.horizontal, 10).frame(height: 26)
                .background(theme.accent.opacity(0.12), in: Capsule())
                .contentShape(Capsule())
            }
            .buttonStyle(.plain)
            .disabled(updater.state == .installing)
            .help(String(localized: "逐日 \(release.version) 已下载好：重启就是新版本，你的数据不受影响"))
            .transition(.opacity)
        }
    }
}
#endif
