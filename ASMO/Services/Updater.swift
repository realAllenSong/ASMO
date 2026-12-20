#if os(macOS)
import AppKit
import Observation
import SwiftUI

/// Updates the way Claude and ChatGPT's Mac apps do: a quiet check shortly after launch and every few hours, the new
/// version downloaded and checked in the background (same developer's signature, the mirror's checksum), then a small
/// 「重启以更新」 at the top right that swaps it in and reopens at once. Not clicked, it goes in when 逐日 quits, so
/// the next launch is the new version. Downloaded from where the network is: dl.entropinia.com in mainland China,
/// GitHub elsewhere, each the other's fallback, always checked against the mirror's SHA-256.
@MainActor
@Observable
final class Updater {
    struct Release: Equatable {
        var version: String
        var zip: URL
        var page: URL
        var notes: String
        /// The mirror says what the zip's SHA-256 is; GitHub doesn't.
        var sha256: String?
    }

    enum State: Equatable {
        case idle, checking, upToDate, downloading, installing
        /// Downloaded and checked: one click (or quitting) puts it in.
        case ready
        case failed(String)
    }

    static let shared = Updater()
    static let releasesAPI = URL(string: "https://api.github.com/repos/realAllenSong/ASMO/releases/latest")!
    static let mirror = URL(string: "https://dl.entropinia.com/asmo/latest.json")!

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
        // Where the network shows up decides where to download from: mainland China → the mirror, elsewhere →
        // GitHub (the other one if the first doesn't answer). The mirror's checksum is used either way.
        let mirrored = await Self.fromMirror()
        var found: Release?
        if await Self.inMainlandChina() ?? true {
            found = mirrored
            if found == nil { found = await Self.fromGitHub() }
        } else {
            found = await Self.fromGitHub()
            if var github = found, let mirrored, mirrored.version == github.version { github.sha256 = mirrored.sha256; found = github }
            if found == nil { found = mirrored }
        }
        guard let release = found else {
            state = .failed(String(localized: "暂时连不上更新服务器，稍后再试。"))
            return
        }
        if Self.isNewer(release.version, than: Self.currentVersion) {
            available = release
            state = .idle
        } else {
            available = nil
            state = .upToDate
        }
    }

    /// Where this network reaches the internet, as the mirror's CDN sees it (Cloudflare's trace on our own domain:
    /// nothing goes anywhere else). nil when it can't be told; a proxy abroad counts as abroad, since that is the way
    /// the download would take too.
    static func inMainlandChina() async -> Bool? {
        guard let url = URL(string: "https://dl.entropinia.com/cdn-cgi/trace") else { return nil }
        var request = URLRequest(url: url, timeoutInterval: 6)
        request.cachePolicy = .reloadIgnoringLocalCacheData
        guard let (data, response) = try? await URLSession.shared.data(for: request),
              (response as? HTTPURLResponse)?.statusCode == 200 else { return nil }
        let loc = String(decoding: data, as: UTF8.self).split(separator: "\n")
            .first { $0.hasPrefix("loc=") }.map { String($0.dropFirst(4)) }
        return loc.map { $0 == "CN" }
    }

    private static func fromMirror() async -> Release? {
        var request = URLRequest(url: mirror, timeoutInterval: 15)
        request.cachePolicy = .reloadIgnoringLocalCacheData
        guard let (data, response) = try? await URLSession.shared.data(for: request),
              (response as? HTTPURLResponse)?.statusCode == 200,
              let body = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let version = body["version"] as? String,
              let assets = body["assets"] as? [String: [String: Any]],
              let asset = assets.first(where: { $0.key.hasSuffix("-macOS.zip") })?.value,
              let zip = (asset["url"] as? String).flatMap(URL.init(string:)),
              zip.host == "dl.entropinia.com" else { return nil }
        let page = (body["html_url"] as? String).flatMap(URL.init(string:))
            ?? URL(string: "https://github.com/realAllenSong/ASMO/releases/latest")!
        let sum = (asset["sha256"] as? String).flatMap { $0.count == 64 ? $0.lowercased() : nil }
        return Release(version: version, zip: zip, page: page, notes: "", sha256: sum)
    }

    private static func fromGitHub() async -> Release? {
        var request = URLRequest(url: releasesAPI, timeoutInterval: 15)
        request.setValue("ASMO-Updater", forHTTPHeaderField: "User-Agent")
        request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        guard let (data, response) = try? await URLSession.shared.data(for: request),
              (response as? HTTPURLResponse)?.statusCode == 200,
              let body = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let tag = body["tag_name"] as? String,
              let assets = body["assets"] as? [[String: Any]],
              let zip = assets.compactMap({ ($0["browser_download_url"] as? String).flatMap(URL.init(string:)) })
                  .first(where: { $0.lastPathComponent.hasSuffix("-macOS.zip") }),
              let page = (body["html_url"] as? String).flatMap(URL.init(string:)) else { return nil }
        return Release(version: tag.trimmingCharacters(in: CharacterSet(charactersIn: "vV")), zip: zip, page: page,
                       notes: body["body"] as? String ?? "", sha256: nil)
    }

    static func isNewer(_ remote: String, than local: String) -> Bool {
        let a = remote.split(separator: ".").map { Int($0) ?? 0 }, b = local.split(separator: ".").map { Int($0) ?? 0 }
        for index in 0..<max(a.count, b.count) {
            let x = index < a.count ? a[index] : 0, y = index < b.count ? b[index] : 0
            if x != y { return x > y }
        }
        return false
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
                do {
                    let (download, _) = try await URLSession.shared.download(from: release.zip)
                    try FileManager.default.moveItem(at: download, to: zip)
                    if let sum = release.sha256, try Self.sha256(of: zip) != sum { throw Failure(String(localized: "下载的文件不完整。")) }
                } catch {
                    // That source failed: the same version from the other one.
                    let other = release.zip.host == "dl.entropinia.com" ? await Self.fromGitHub() : await Self.fromMirror()
                    guard let other, other.version == release.version else { throw error }
                    try? FileManager.default.removeItem(at: zip)
                    let (download, _) = try await URLSession.shared.download(from: other.zip)
                    try FileManager.default.moveItem(at: download, to: zip)
                    if let sum = release.sha256 ?? other.sha256, try Self.sha256(of: zip) != sum { throw Failure(String(localized: "下载的文件不完整。")) }
                }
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
