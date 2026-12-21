import Foundation

/// Where 逐日's updates come from, and which one to use: the rules the updater follows, without the network.
///
/// Three places publish the same zip: GitHub Releases, our mirror on Cloudflare R2 (dl.entropinia.com) and a
/// copy on ModelScope, whose CDN is inside mainland China (.github/workflows/modelscope.yml keeps it in step).
/// Mainland China tries ModelScope, then R2, then GitHub; everywhere else GitHub, then R2, then ModelScope.
/// All three are asked, and the newest version any of them lists wins, so a mirror that hasn't caught up yet
/// never hides a newer release. The SHA-256 comes from a mirror's manifest (GitHub doesn't publish one), and the
/// app still checks the new version is signed by the same developer before putting it in.
public enum UpdateSource: String, CaseIterable, Sendable {
    case github, r2, modelscope

    /// Best first, for where the Mac is.
    public static func order(inMainlandChina: Bool) -> [UpdateSource] {
        inMainlandChina ? [.modelscope, .r2, .github] : [.github, .r2, .modelscope]
    }
}

/// What one source says the latest release is.
public struct UpdateListing: Equatable, Sendable {
    public var source: UpdateSource
    public var version: String
    public var zip: URL
    public var sha256: String?
    public var page: URL?
    public var notes: String

    public init(source: UpdateSource, version: String, zip: URL, sha256: String?, page: URL?, notes: String = "") {
        self.source = source
        self.version = version
        self.zip = zip
        self.sha256 = sha256
        self.page = page
        self.notes = notes
    }
}

/// The release to install and every place to download it from, best first, each with the checksum to hold it to.
public struct UpdatePick: Equatable, Sendable {
    public struct Download: Equatable, Sendable {
        public var source: UpdateSource
        public var zip: URL
        public var sha256: String?
    }

    public var version: String
    public var page: URL
    public var notes: String
    public var downloads: [Download]
}

public enum UpdateSources {
    public static let githubAPI = URL(string: "https://api.github.com/repos/realAllenSong/ASMO/releases/latest")!
    public static let r2Manifest = URL(string: "https://dl.entropinia.com/asmo/latest.json")!
    public static let modelscopeManifest =
        URL(string: "https://modelscope.cn/models/oulasong/ASMO-Releases/resolve/master/latest.json")!
    /// Files on ModelScope must sit in this repo; anything else in its manifest is ignored.
    static let modelscopePrefix = "/models/oulasong/ASMO-Releases/"
    public static let releasesPage = URL(string: "https://github.com/realAllenSong/ASMO/releases/latest")!

    /// Mainland China time zones (the IANA names macOS uses, plus old aliases). Hong Kong, Macau and Taipei
    /// are left out: GitHub and R2 are fast there.
    public static let mainlandChinaTimeZones: Set<String> = [
        "Asia/Shanghai", "Asia/Chongqing", "Asia/Chungking", "Asia/Harbin", "Asia/Urumqi", "Asia/Kashgar", "PRC"
    ]

    public static func isMainlandChina(timeZone identifier: String) -> Bool {
        mainlandChinaTimeZones.contains(identifier)
    }

    /// The country in Cloudflare's /cdn-cgi/trace ("loc=CN"), or nil if it isn't there.
    public static func traceCountry(_ body: String) -> String? {
        body.split(whereSeparator: \.isNewline).first { $0.hasPrefix("loc=") }
            .map { String($0.dropFirst(4)).trimmingCharacters(in: .whitespaces) }
            .flatMap { $0.isEmpty ? nil : $0 }
    }

    /// Mainland China if the network shows up there; when that can't be told, the Mac's time zone decides.
    public static func inMainlandChina(traceCountry: String?, timeZone: String) -> Bool {
        if let traceCountry { return traceCountry == "CN" }
        return isMainlandChina(timeZone: timeZone)
    }

    // MARK: Reading each source

    /// GitHub's releases/latest API.
    public static func github(_ data: Data) -> UpdateListing? {
        guard let body = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let tag = body["tag_name"] as? String,
              let assets = body["assets"] as? [[String: Any]],
              let zip = assets.compactMap({ ($0["browser_download_url"] as? String).flatMap(URL.init(string:)) })
                  .first(where: { $0.lastPathComponent.hasSuffix("-macOS.zip") }),
              zip.scheme == "https", zip.host == "github.com" else { return nil }
        let page = (body["html_url"] as? String).flatMap(URL.init(string:))
        return UpdateListing(source: .github, version: version(fromTag: tag), zip: zip, sha256: nil, page: page,
                             notes: body["body"] as? String ?? "")
    }

    /// R2's latest.json: {"version", "tag", "html_url", "assets": {name: {"url", "size", "sha256"}}}.
    public static func r2(_ data: Data) -> UpdateListing? {
        manifest(data, source: .r2) { $0.host == "dl.entropinia.com" }
    }

    /// ModelScope's latest.json: {"tag", "source", "assets": {name: {"url", "size", "sha256"}}}. Only counts with a
    /// SHA-256, since nothing else vouches for a file there.
    public static func modelscope(_ data: Data) -> UpdateListing? {
        guard let listing = manifest(data, source: .modelscope, accepts: {
            $0.host == "modelscope.cn" && $0.path.hasPrefix(modelscopePrefix)
        }), listing.sha256 != nil else { return nil }
        return listing
    }

    private static func manifest(_ data: Data, source: UpdateSource, accepts: (URL) -> Bool) -> UpdateListing? {
        guard let body = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let version = (body["version"] as? String) ?? (body["tag"] as? String).map(version(fromTag:)),
              !version.isEmpty,
              let assets = body["assets"] as? [String: [String: Any]],
              let asset = assets.filter({ $0.key.hasSuffix("-macOS.zip") }).sorted(by: { $0.key < $1.key }).first?.value,
              let zip = (asset["url"] as? String).flatMap(URL.init(string:)),
              zip.scheme == "https", accepts(zip) else { return nil }
        let sum = (asset["sha256"] as? String).map { $0.lowercased() }
            .flatMap { $0.count == 64 && $0.allSatisfy(\.isHexDigit) ? $0 : nil }
        let page = ((body["html_url"] as? String) ?? (body["source"] as? String)).flatMap(URL.init(string:))
            .flatMap { $0.host == "github.com" ? $0 : nil }
        return UpdateListing(source: source, version: version, zip: zip, sha256: sum, page: page)
    }

    static func version(fromTag tag: String) -> String {
        tag.trimmingCharacters(in: CharacterSet(charactersIn: "vV"))
    }

    // MARK: Choosing

    /// The newest version any source lists, downloadable from every source that lists that version, in the order
    /// for where the Mac is. A source without a checksum (GitHub) is held to a mirror's for the same version.
    public static func pick(_ listings: [UpdateListing], inMainlandChina: Bool) -> UpdatePick? {
        guard let newest = listings.map(\.version).max(by: { isNewer($1, than: $0) }) else { return nil }
        let same = listings.filter { !isNewer($0.version, than: newest) && !isNewer(newest, than: $0.version) }
        let rank = UpdateSource.order(inMainlandChina: inMainlandChina)
        let ordered = same.sorted { (rank.firstIndex(of: $0.source) ?? 9) < (rank.firstIndex(of: $1.source) ?? 9) }
        let shared = ordered.lazy.compactMap(\.sha256).first
        let github = same.first { $0.source == .github }
        return UpdatePick(
            version: newest,
            page: github?.page ?? ordered.lazy.compactMap(\.page).first ?? releasesPage,
            notes: github?.notes ?? "",
            downloads: ordered.map { .init(source: $0.source, zip: $0.zip, sha256: $0.sha256 ?? shared) })
    }

    /// Whether to offer `version`: newer than what runs, and newer than a version that was rolled back because it
    /// didn't start (that one isn't offered again; the next release is).
    public static func shouldOffer(_ version: String, current: String, rolledBack: String?) -> Bool {
        guard isNewer(version, than: current) else { return false }
        guard let rolledBack else { return true }
        return isNewer(version, than: rolledBack)
    }

    /// Whether `remote` (e.g. "2.15") is a later version than `local` ("2.9" is older; "2.15.0" equals "2.15").
    public static func isNewer(_ remote: String, than local: String) -> Bool {
        let a = remote.split(separator: ".").map { Int($0) ?? 0 }, b = local.split(separator: ".").map { Int($0) ?? 0 }
        for index in 0..<max(a.count, b.count) {
            let x = index < a.count ? a[index] : 0, y = index < b.count ? b[index] : 0
            if x != y { return x > y }
        }
        return false
    }
}
