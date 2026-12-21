import Foundation

/// 「已更新到 X」: once, after 逐日 is updated, a few plain lines of what the person can now do.
///
/// The lines are the "### Highlights" (「### 亮点」) part of each release in CHANGELOG.md / CHANGELOG.zh.md, kept in
/// the app as ASMO/Resources/WhatsNew.json (script/whats-new.py writes it, release.sh runs it, and a test fails if it
/// falls behind the changelogs), so they show offline and in the app's language.
public enum WhatsNew {
    /// One release's highlights, in both languages.
    public struct Entry: Codable, Equatable, Sendable {
        public var version: String
        public var en: [String]
        public var zh: [String]

        public init(version: String, en: [String], zh: [String]) {
            self.version = version
            self.en = en
            self.zh = zh
        }

        /// In the app's language; the other one if this one has none.
        public func lines(chinese: Bool) -> [String] {
            let own = chinese ? zh : en
            return own.isEmpty ? (chinese ? en : zh) : own
        }
    }

    /// What to show now, and the version to remember as seen.
    public struct Decision: Equatable, Sendable {
        /// Releases to tell about, newest first; empty means show nothing.
        public var entries: [Entry]
        /// Stored as the last version seen (when shown and closed, or at once when there is nothing to show).
        public var record: String
    }

    /// At most this many lines in one popup, when several versions were skipped.
    public static let maxLines = 6

    /// - lastSeen: the version recorded last time, nil if never.
    /// - usedBefore: whether this Mac used 逐日 before (the welcome was finished). A fresh install records quietly.
    public static func decide(lastSeen: String?, current: String, usedBefore: Bool, entries: [Entry]) -> Decision {
        let known = entries.filter { !$0.en.isEmpty || !$0.zh.isEmpty }
        guard let lastSeen else {
            // Never recorded: a new install says nothing; someone updating from a version before this popup existed
            // hears about this version only.
            let now = usedBefore ? known.filter { same($0.version, current) } : []
            return Decision(entries: now, record: current)
        }
        // Same version, or an older one opened again: nothing, and the newer version stays the one seen.
        guard isNewer(current, than: lastSeen) else { return Decision(entries: [], record: lastSeen) }
        let between = known
            .filter { isNewer($0.version, than: lastSeen) && !isNewer($0.version, than: current) }
            .sorted { isNewer($0.version, than: $1.version) }
        return Decision(entries: between, record: current)
    }

    /// The lines for the popup: newest release first, at most `maxLines`, every release that fits keeping its own.
    public static func lines(_ entries: [Entry], chinese: Bool, limit: Int = maxLines) -> [String] {
        var out: [String] = []
        for entry in entries {
            for line in entry.lines(chinese: chinese) where out.count < limit && !out.contains(line) { out.append(line) }
        }
        return out
    }

    /// "2.16" is newer than "2.15.1"; "2.16.0" is the same as "2.16".
    public static func isNewer(_ a: String, than b: String) -> Bool {
        let x = parts(a), y = parts(b)
        for index in 0..<max(x.count, y.count) {
            let p = index < x.count ? x[index] : 0, q = index < y.count ? y[index] : 0
            if p != q { return p > q }
        }
        return false
    }

    static func same(_ a: String, _ b: String) -> Bool { !isNewer(a, than: b) && !isNewer(b, than: a) }

    private static func parts(_ version: String) -> [Int] {
        version.trimmingCharacters(in: CharacterSet(charactersIn: "vV ")).split(separator: ".").map { Int($0) ?? 0 }
    }

    /// Seconds without a key press before the popup may show.
    public static let quietSeconds: Double = 6

    /// Whether now is a moment to show it: the window is open, nothing else is open over the page, the person isn't
    /// writing in focus mode, an update isn't going in, and no key was pressed for a little while. (It is marked seen
    /// only when closed, so showing it while 逐日 is behind another app loses nothing: it is there when they come back.)
    public static func canShow(windowOpen: Bool, otherSheetOpen: Bool, focusWriting: Bool, installing: Bool,
                               secondsSinceTyping: Double) -> Bool {
        windowOpen && !otherSheetOpen && !focusWriting && !installing && secondsSinceTyping >= quietSeconds
    }

    // MARK: Reading

    /// The highlights of each release in a changelog: under "## <version> · <date>", the bullets of its
    /// "### Highlights" or 「### 亮点」 part. Releases without one are left out.
    public static func highlights(changelog: String) -> [(version: String, lines: [String])] {
        var out: [(String, [String])] = []
        var version: String?
        var inHighlights = false
        var lines: [String] = []
        func flush() {
            if let version, !lines.isEmpty { out.append((version, lines)) }
            lines = []
        }
        for raw in changelog.components(separatedBy: .newlines) {
            let line = raw.trimmingCharacters(in: .whitespaces)
            if line.hasPrefix("## ") {
                flush()
                let title = line.dropFirst(3)
                version = title.split(separator: "·").first.map { $0.trimmingCharacters(in: .whitespaces) }
                inHighlights = false
            } else if line.hasPrefix("### ") {
                let name = line.dropFirst(4).trimmingCharacters(in: .whitespaces).lowercased()
                inHighlights = name == "highlights" || name == "亮点"
            } else if inHighlights, line.hasPrefix("- ") {
                lines.append(String(line.dropFirst(2)).trimmingCharacters(in: .whitespaces))
            }
        }
        flush()
        return out
    }

    /// Both changelogs' highlights as entries, newest first, as WhatsNew.json holds them.
    public static func entries(english: String, chinese: String) -> [Entry] {
        let en = highlights(changelog: english), zh = highlights(changelog: chinese)
        var versions: [String] = []
        for version in en.map(\.version) + zh.map(\.version) where !versions.contains(where: { same($0, version) }) {
            versions.append(version)
        }
        return versions.sorted { isNewer($0, than: $1) }.map { version in
            Entry(version: version,
                  en: en.first { same($0.version, version) }?.lines ?? [],
                  zh: zh.first { same($0.version, version) }?.lines ?? [])
        }
    }

    public static func decode(_ data: Data) -> [Entry] {
        (try? JSONDecoder().decode([Entry].self, from: data)) ?? []
    }
}
