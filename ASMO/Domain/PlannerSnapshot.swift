import Foundation

/// Everything in the planner, as plain values: what goes into the notes repository as a backup (`.asmo/<this Mac>/`)
/// and what a new Mac restores from. The days' free pages are kept beside it, one file each (`pages/<day>.rtfd`),
/// so a change to one day rewrites one small file.
public struct PlannerSnapshot: Codable, Equatable, Sendable {
    public static let currentVersion = 1

    public var version = PlannerSnapshot.currentVersion
    public var exportedAt: Date
    /// The Mac it came from ("Allen's MacBook Pro").
    public var device: String
    /// The same for this Mac whatever it is called and however often 逐日 is set up on it (nil before 2.18.2).
    public var mac: String?
    /// The setup of 逐日 that wrote it: one set up again is a new one until it restores this backup.
    public var install: String?
    public var tasks: [Task] = []
    public var dayNotes: [DayNote] = []
    public var archives: [Archive] = []
    /// The imported documents (`Archive.pageMark`) whose history is written in the pages already. Nil in a backup from
    /// before 2.17.1, which didn't say.
    public var archivesInPages: [String]?
    public var journalEdits: [JournalEdit] = []
    public var receipts: [String] = []
    public var dates: [ImportantDate] = []
    public var routines: [Routine] = []
    public var marks: [Mark] = []
    /// The days that have a free page (the page itself is in `pages/<dayKey>.rtfd`).
    public var pages: [Page] = []

    public init(exportedAt: Date, device: String) {
        self.exportedAt = exportedAt
        self.device = device
    }

    /// The documents whose history must not be written into the pages again after this is restored. A backup that
    /// doesn't say was made by a Mac, which writes the history in as soon as a document is imported.
    public var historyAlreadyInPages: [String] {
        archivesInPages ?? (pages.contains(where: \.hasFile) ? archives.map(\.pageMark) : [])
    }

    public struct Task: Codable, Equatable, Sendable {
        public var id: UUID
        public var title: String
        public var note: String
        public var year, month, day, hour, minute: Int?
        public var completed: Bool
        public var createdAt: Date
        public var importKey: String?
        public var pendingReminder: Date?
        public var endMinute: Int?
        public var calendarLinked: Bool
        public var linkedEventStart: Date?
        public var sourceText: String?
        public var carriedFrom: String?
        public var parentID: UUID?
        public var titleStyle: String?

        public init(id: UUID, title: String, note: String, year: Int?, month: Int?, day: Int?, hour: Int?, minute: Int?,
                    completed: Bool, createdAt: Date, importKey: String?, pendingReminder: Date?, endMinute: Int?,
                    calendarLinked: Bool, linkedEventStart: Date?, sourceText: String?, carriedFrom: String?,
                    parentID: UUID?, titleStyle: String?) {
            self.id = id; self.title = title; self.note = note
            self.year = year; self.month = month; self.day = day; self.hour = hour; self.minute = minute
            self.completed = completed; self.createdAt = createdAt; self.importKey = importKey
            self.pendingReminder = pendingReminder; self.endMinute = endMinute; self.calendarLinked = calendarLinked
            self.linkedEventStart = linkedEventStart; self.sourceText = sourceText; self.carriedFrom = carriedFrom
            self.parentID = parentID; self.titleStyle = titleStyle
        }
    }

    public struct DayNote: Codable, Equatable, Sendable {
        public var dayKey: String
        public var body: String
        public var updatedAt: Date
        public init(dayKey: String, body: String, updatedAt: Date) { self.dayKey = dayKey; self.body = body; self.updatedAt = updatedAt }
    }

    public struct Archive: Codable, Equatable, Sendable {
        public var digest: String
        public var title: String
        public var raw: String
        public var defaultYear: Int
        public var addedAt: Date
        public init(digest: String, title: String, raw: String, defaultYear: Int, addedAt: Date) {
            self.digest = digest; self.title = title; self.raw = raw; self.defaultYear = defaultYear; self.addedAt = addedAt
        }
        public var pageMark: String { Self.pageMark(digest: digest, defaultYear: defaultYear) }
        public static func pageMark(digest: String, defaultYear: Int) -> String { digest + ":" + String(defaultYear) }
    }

    public struct JournalEdit: Codable, Equatable, Sendable {
        public var recordKey: String
        public var body: String
        public var updatedAt: Date
        public init(recordKey: String, body: String, updatedAt: Date) { self.recordKey = recordKey; self.body = body; self.updatedAt = updatedAt }
    }

    public struct ImportantDate: Codable, Equatable, Sendable {
        public var id: UUID
        public var title: String
        public var kind: String
        public var system: String
        public var month: Int
        public var day: Int
        public var year: Int?
        public var timeZoneID: String?
        public var original: String
        public var importKey: String?
        public var alternativeMonth: Int?
        public var alternativeDay: Int?
        public init(id: UUID, title: String, kind: String, system: String, month: Int, day: Int, year: Int?, timeZoneID: String?,
                    original: String, importKey: String?, alternativeMonth: Int?, alternativeDay: Int?) {
            self.id = id; self.title = title; self.kind = kind; self.system = system; self.month = month; self.day = day
            self.year = year; self.timeZoneID = timeZoneID; self.original = original; self.importKey = importKey
            self.alternativeMonth = alternativeMonth; self.alternativeDay = alternativeDay
        }
    }

    public struct Routine: Codable, Equatable, Sendable {
        public var id: UUID
        public var title: String
        public var weekdays: String
        public var startMinute: Int?
        public var endMinute: Int?
        public var startDay: String
        public var endDay: String?
        public var order: Int
        public var createdAt: Date
        public var monthDay: Int?
        public init(id: UUID, title: String, weekdays: String, startMinute: Int?, endMinute: Int?, startDay: String, endDay: String?,
                    order: Int, createdAt: Date, monthDay: Int?) {
            self.id = id; self.title = title; self.weekdays = weekdays; self.startMinute = startMinute; self.endMinute = endMinute
            self.startDay = startDay; self.endDay = endDay; self.order = order; self.createdAt = createdAt; self.monthDay = monthDay
        }
    }

    public struct Mark: Codable, Equatable, Sendable {
        public var routineID: UUID
        public var dayKey: String
        public var skipped: Bool
        public var updatedAt: Date
        public init(routineID: UUID, dayKey: String, skipped: Bool, updatedAt: Date) {
            self.routineID = routineID; self.dayKey = dayKey; self.skipped = skipped; self.updatedAt = updatedAt
        }
    }

    public struct Page: Codable, Equatable, Sendable {
        public var dayKey: String
        public var updatedAt: Date
        public var pendingRaw: String?
        /// The page has text (a file beside it); an empty page is only listed.
        public var hasFile: Bool
        /// Where the page's paragraphs stand among the day's items (older backups: none, drawn after the items).
        public var anchorsRaw: String?
        public init(dayKey: String, updatedAt: Date, pendingRaw: String?, hasFile: Bool, anchorsRaw: String? = nil) {
            self.dayKey = dayKey; self.updatedAt = updatedAt; self.pendingRaw = pendingRaw; self.hasFile = hasFile
            self.anchorsRaw = anchorsRaw
        }
    }

    /// The same order every time (by id or day), so a backup that didn't change is byte for byte the same.
    public mutating func sort() {
        tasks.sort { $0.id.uuidString < $1.id.uuidString }
        dayNotes.sort { $0.dayKey < $1.dayKey }
        archives.sort { $0.digest < $1.digest }
        journalEdits.sort { $0.recordKey < $1.recordKey }
        receipts.sort()
        dates.sort { $0.id.uuidString < $1.id.uuidString }
        routines.sort { $0.id.uuidString < $1.id.uuidString }
        marks.sort { ($0.dayKey, $0.routineID.uuidString) < ($1.dayKey, $1.routineID.uuidString) }
        pages.sort { $0.dayKey < $1.dayKey }
    }

    /// Nothing written yet (a planner with this in it is as good as empty).
    public var isEmpty: Bool {
        tasks.isEmpty && dates.isEmpty && routines.isEmpty && pages.isEmpty && archives.isEmpty && dayNotes.isEmpty
    }

    /// "169 条待办 · 1673 天的页面 · 23 个日子 · 4 个例行" — counts, for saying what a backup holds.
    public var counts: (tasks: Int, pages: Int, dates: Int, routines: Int) {
        (tasks.count, pages.filter(\.hasFile).count, dates.count, routines.count)
    }

    // MARK: Files

    public static let folderName = ".asmo"
    public static let fileName = "planner.json"
    public static let pagesFolder = "pages"

    /// The page file's name for a day ("2026-12-08.rtfd").
    public static func pageFile(_ dayKey: String) -> String { dayKey + ".rtfd" }

    /// A folder name for this Mac inside `.asmo`: its name made safe for a path, and a short id so two Macs with
    /// the same name stay apart ("Allens-MacBook-Pro-3f2a").
    public static func deviceFolder(name: String, id: String) -> String {
        let allowed = CharacterSet.alphanumerics.union(CharacterSet(charactersIn: "-_"))
        var safe = String(name.unicodeScalars.map { allowed.contains($0) ? Character($0) : "-" })
        while safe.contains("--") { safe = safe.replacingOccurrences(of: "--", with: "-") }
        safe = safe.trimmingCharacters(in: CharacterSet(charactersIn: "-"))
        if safe.isEmpty { safe = "Mac" }
        let short = String(id.lowercased().filter { $0.isHexDigit }.prefix(4))
        return short.isEmpty ? safe : safe + "-" + short
    }

    public static func encoder() -> JSONEncoder {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        // Seconds as written by the planner (fractions kept: an ISO date would round them away).
        encoder.dateEncodingStrategy = .deferredToDate
        return encoder
    }

    public static func decoder() -> JSONDecoder {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .deferredToDate
        return decoder
    }

    /// The newest first, but one with next to nothing in it (逐日 set up again without restoring keeps a backup of its
    /// own, newer than the real one) goes behind those with a planner in them. Empty ones are left out.
    public static func ranked(_ backups: [(folder: URL, snapshot: PlannerSnapshot)]) -> [(folder: URL, snapshot: PlannerSnapshot)] {
        func size(_ one: PlannerSnapshot) -> Int { one.tasks.count + one.pages.count + one.dates.count + one.routines.count + one.dayNotes.count }
        let kept = backups.filter { !$0.snapshot.isEmpty }.sorted { $0.snapshot.exportedAt > $1.snapshot.exportedAt }
        let most = kept.map { size($0.snapshot) }.max() ?? 0
        let slight = { (one: (folder: URL, snapshot: PlannerSnapshot)) in size(one.snapshot) * 10 < most }
        return kept.filter { !slight($0) } + kept.filter(slight)
    }

    /// This Mac's folder among those in `.asmo`: the one with its id, also when the Mac has been renamed since.
    public static func ownFolder(among names: [String], device: String, id: String) -> String {
        let named = deviceFolder(name: device, id: id)
        let end = "-" + id.lowercased().filter(\.isHexDigit).prefix(4)
        if names.contains(named) || end.count < 5 { return named }
        return names.sorted().first { $0.hasSuffix(end) } ?? named
    }

    /// Where a backup goes that a new setup of 逐日 on this Mac didn't restore, before it writes its own: kept, under
    /// the day it was made.
    public static func asideFolder(_ name: String, exportedAt: Date) -> String {
        let format = DateFormatter()
        format.locale = Locale(identifier: "en_US_POSIX")
        format.dateFormat = "yyyyMMdd-HHmmss"
        return name + "-" + format.string(from: exportedAt)
    }

    /// Ranked backups, Mac by Mac: the one to bring back for each, and its earlier ones. Those that don't say which Mac
    /// go by its name.
    public static func byMac(_ ranked: [(folder: URL, snapshot: PlannerSnapshot)])
        -> [(latest: (folder: URL, snapshot: PlannerSnapshot), earlier: [(folder: URL, snapshot: PlannerSnapshot)])] {
        func same(_ a: PlannerSnapshot, _ b: PlannerSnapshot) -> Bool {
            if let one = a.mac, let other = b.mac { return one == other }
            return a.device == b.device
        }
        var macs: [(latest: (folder: URL, snapshot: PlannerSnapshot), earlier: [(folder: URL, snapshot: PlannerSnapshot)])] = []
        for one in ranked {
            if let at = macs.firstIndex(where: { same($0.latest.snapshot, one.snapshot) }) { macs[at].earlier.append(one) }
            else { macs.append((one, [])) }
        }
        return macs
    }

    /// The backups in a notes folder (one per Mac that wrote one), newest first.
    public static func backups(in root: URL) -> [(folder: URL, snapshot: PlannerSnapshot)] {
        let base = root.appendingPathComponent(folderName, isDirectory: true)
        let names = (try? FileManager.default.contentsOfDirectory(atPath: base.path)) ?? []
        return names.compactMap { name -> (URL, PlannerSnapshot)? in
            let folder = base.appendingPathComponent(name, isDirectory: true)
            guard let data = try? Data(contentsOf: folder.appendingPathComponent(fileName)),
                  let snapshot = try? decoder().decode(PlannerSnapshot.self, from: data),
                  snapshot.version <= currentVersion else { return nil }
            return (folder, snapshot)
        }
        .sorted { $0.1.exportedAt > $1.1.exportedAt }
    }
}

/// What someone types for their notes repository, as something `git clone` takes: "owner/name" and GitHub web
/// addresses become https clone URLs; ssh and other hosts are kept as written.
public enum RepoAddress {
    public static func cloneURL(_ typed: String) -> String? {
        var text = typed.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty, !text.contains(" ") else { return nil }
        if text.hasPrefix("git@") || text.hasPrefix("ssh://") { return text }
        if text.hasPrefix("github.com/") { text = "https://" + text }
        if !text.contains("://") {
            let parts = text.split(separator: "/")
            guard parts.count == 2, parts.allSatisfy({ !$0.isEmpty }) else { return nil }
            return "https://github.com/\(parts[0])/\(parts[1].hasSuffix(".git") ? String(parts[1].dropLast(4)) : String(parts[1])).git"
        }
        guard let url = URL(string: text), let host = url.host, url.scheme == "https" || url.scheme == "http" else { return nil }
        let path = url.path.split(separator: "/").map(String.init)
        if host == "github.com" {
            // A page inside the repository (…/tree/main/x) still means the repository.
            guard path.count >= 2 else { return nil }
            let name = path[1].hasSuffix(".git") ? String(path[1].dropLast(4)) : path[1]
            return "https://github.com/\(path[0])/\(name).git"
        }
        return text
    }

    /// The repository's name, for the folder it is cloned into ("oula-obsidian").
    public static func name(_ cloneURL: String) -> String {
        let last = cloneURL.split(whereSeparator: { $0 == "/" || $0 == ":" }).last.map(String.init) ?? "notes"
        let name = last.hasSuffix(".git") ? String(last.dropLast(4)) : last
        return name.isEmpty ? "notes" : name
    }
}

/// The notes open as tabs (paths inside the notes folder), Shimo-like: opening a note that isn't open adds a tab
/// beside the one in front; there are at most `limit`, the one used longest ago going first.
public struct NoteTabList: Equatable, Sendable {
    public private(set) var paths: [String]
    /// Most recently in front first.
    public private(set) var used: [String]
    public var limit: Int

    public init(paths: [String] = [], limit: Int = 10) {
        var seen = Set<String>()
        self.paths = paths.filter { seen.insert($0).inserted }
        self.used = self.paths
        self.limit = limit
    }

    /// `path` comes to the front: its tab if open, or a new one right after `after` (the tab that was in front).
    public mutating func open(_ path: String, after: String?) {
        touch(path)
        guard !paths.contains(path) else { return }
        if let after, let index = paths.firstIndex(of: after) { paths.insert(path, at: index + 1) } else { paths.append(path) }
        while paths.count > limit, let oldest = used.last(where: { $0 != path }) { remove(oldest) }
    }

    /// Closes a tab; returns the tab to show instead when it was the one in front (the one to its right, else left).
    @discardableResult
    public mutating func close(_ path: String, current: String?) -> String? {
        guard let index = paths.firstIndex(of: path) else { return current }
        remove(path)
        guard current == path else { return current }
        if paths.isEmpty { return nil }
        return paths[min(index, paths.count - 1)]
    }

    /// Every tab but this one.
    public mutating func closeOthers(_ path: String) {
        for other in paths where other != path { remove(other) }
    }

    /// A note renamed or moved: its tab follows it.
    public mutating func rename(_ old: String, to new: String) {
        guard old != new else { return }
        if paths.contains(new) { remove(old); touch(new); return }
        if let index = paths.firstIndex(of: old) { paths[index] = new }
        if let index = used.firstIndex(of: old) { used[index] = new }
    }

    /// Notes that are gone (deleted, moved away) lose their tabs.
    public mutating func keep(where exists: (String) -> Bool) {
        for path in paths where !exists(path) { remove(path) }
    }

    /// The tab before or after `current` (wrapping round).
    public func neighbour(of current: String?, forward: Bool) -> String? {
        guard !paths.isEmpty else { return nil }
        guard let current, let index = paths.firstIndex(of: current) else { return forward ? paths.first : paths.last }
        return paths[(index + (forward ? 1 : -1) + paths.count) % paths.count]
    }

    private mutating func touch(_ path: String) {
        used.removeAll { $0 == path }
        used.insert(path, at: 0)
    }

    private mutating func remove(_ path: String) {
        paths.removeAll { $0 == path }
        used.removeAll { $0 == path }
    }
}
