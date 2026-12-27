#if os(macOS)
import AppKit
import Combine

/// The notes: a folder of Markdown files (an Obsidian vault works as it is: same files, same links, same picture
/// folder). 逐日 reads and writes the files themselves, so Obsidian on the phone and Git see exactly what was written.
@MainActor
final class NotesLibrary: ObservableObject {
    static let shared = NotesLibrary()

    typealias Node = NotesScan.Node

    /// The notes folder (nil until one is chosen or found).
    @Published private(set) var root: URL?
    @Published private(set) var tree: [Node] = []
    /// Every note, by path inside the folder.
    @Published private(set) var notes: [URL] = []
    /// Bumped when a note's file was written by something else (Git, Obsidian on the phone, an agent).
    @Published private(set) var changed = 0

    static let folderKey = "notesFolder"
    /// Folders that are the tools', not the writer's.
    private static let hidden = NotesScan.hidden

    private var stamps: [URL: Date] = [:]
    /// Notes written here, and when: a reading begun before a write doesn't take the write for someone else's.
    private var writes: [URL: Date] = [:]
    private var watch: Timer?
    /// The folder is read in the background, one reading at a time (a folder on an iCloud Desktop can hang for
    /// minutes; the planner and the agent door must not hang with it).
    private let scanner = NotesScanQueue()

    private init() {
        root = Self.defaultRoot()
        scanner.apply = { [weak self] scan, notice in self?.apply(scan, noticeChanges: notice) }
        reload()
        DispatchQueue.main.async { NotesGit.shared.start() }
        // Files change underneath (a Git pull, the phone, an agent): looked at every few seconds and when the app
        // comes back to the front.
        watch = Timer.scheduledTimer(withTimeInterval: 3, repeats: true) { _ in
            MainActor.assumeIsolated { NotesLibrary.shared.rescan() }
        }
        NotificationCenter.default.addObserver(forName: NSApplication.didBecomeActiveNotification, object: nil, queue: .main) { _ in
            MainActor.assumeIsolated { NotesLibrary.shared.rescan() }
        }
    }

    /// The folder chosen before. Someone new chooses one in the welcome (逐日 doesn't start reading or syncing a vault
    /// nobody pointed it to); someone who used 逐日 before the welcome existed keeps the old guess: an Obsidian vault
    /// on the Desktop or in Documents, else 逐日笔记 in Documents.
    private static func defaultRoot() -> URL? {
        // Testing (Debug, the test store) never touches the real notes: ASMO_TEST_NOTES names a copy.
        if let test = ProcessInfo.processInfo.environment["ASMO_TEST_NOTES"] { return URL(fileURLWithPath: test, isDirectory: true) }
        if let store = ProcessInfo.processInfo.environment["ASMO_TEST_STORE"] {
            if store == "fresh" { return nil }
            return AppPaths.support.appendingPathComponent(store == "demo" ? "notes-demo" : "notes-test", isDirectory: true)
        }
        if let path = UserDefaults.standard.string(forKey: folderKey), FileManager.default.fileExists(atPath: path) {
            return URL(fileURLWithPath: path, isDirectory: true)
        }
        guard Onboarding.done else { return nil }
        return vaults().first ?? FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Documents/逐日笔记", isDirectory: true)
    }

    /// Obsidian vaults on this Mac, as Obsidian itself lists them (the last opened first). Looking through the Desktop
    /// and Documents instead made macOS ask for each folder, one after another, before the welcome had said a word.
    nonisolated static func obsidianVaults() -> [URL] {
        let list = FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/Application Support/obsidian/obsidian.json")
        guard let data = try? Data(contentsOf: list) else { return [] }
        return ObsidianList.paths(data).map { URL(fileURLWithPath: $0, isDirectory: true) }
    }

    /// The old guess, only for someone who used 逐日 before the welcome existed and never chose a folder:
    /// Obsidian vaults on this Mac: on the Desktop, in Documents (and one level below) and in Obsidian's iCloud folder.
    nonisolated static func vaults() -> [URL] {
        let home = FileManager.default.homeDirectoryForCurrentUser
        let places = ["Desktop", "Documents", "Library/Mobile Documents/iCloud~md~obsidian/Documents"].map { home.appendingPathComponent($0) }
        var found: [URL] = []
        func look(in folder: URL, depth: Int) {
            let children = (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: [.isDirectoryKey],
                                                                         options: [.skipsHiddenFiles])) ?? []
            for child in children where (try? child.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) == true {
                if FileManager.default.fileExists(atPath: child.appendingPathComponent(".obsidian").path) { found.append(child) }
                else if depth > 0 { look(in: child, depth: depth - 1) }
            }
        }
        for place in places { look(in: place, depth: place.lastPathComponent == "Desktop" ? 0 : 1) }
        return found
    }

    func choose(_ folder: URL) {
        if ProcessInfo.processInfo.environment["ASMO_TEST_STORE"] == nil { UserDefaults.standard.set(folder.path, forKey: Self.folderKey) }
        root = folder
        reload()
    }

    // MARK: Reading the folder

    /// Reads the folder again, in the background; the tree and the notes follow when the reading is back.
    func reload() {
        guard let root else { tree = []; notes = []; return }
        scanner.request(root)
    }

    /// Waits (at most `seconds`) for the reading under way, so an answer can use the folder as it is now. A folder
    /// that hangs leaves the last reading in use.
    func settled(within seconds: Double) async {
        _ = await scanner.settled(within: seconds)
    }

    private func apply(_ scan: NotesScan, noticeChanges: Bool) {
        guard scan.root == root else { return }
        // Only a real change is published (every look would otherwise redraw everything showing the notes).
        // Written here while the folder was being read: the stamp noted at the write stands, and a new note the
        // reading came too early for stays listed (one more reading places it in the tree).
        let late = writes.filter { $0.value >= scan.started }
        let missed = late.keys.filter { scan.stamps[$0] == nil && FileManager.default.fileExists(atPath: $0.path) }
        if scan.tree != tree { tree = scan.tree }
        if scan.notes + missed != notes { notes = scan.notes + missed }
        defer { warmTexts() }
        var fresh = scan.stamps
        for url in late.keys where fresh[url] != nil || missed.contains(url) { fresh[url] = stamps[url] ?? fresh[url] }
        writes = late
        if !missed.isEmpty { scanner.request(scan.root) }
        // Written here while the folder was read, and the file says another date: looked at again now, not in 3 seconds.
        if late.keys.contains(where: { scan.stamps[$0] != nil && scan.stamps[$0] != stamps[$0] }) { scanner.request(scan.root, noticeChanges: true) }
        let before = stamps
        stamps = fresh
        if NotesScan.changed(from: before, to: stamps, noticeNew: noticeChanges) {
            changed += 1
        }
    }

    /// A note's name: its file name without ".md" (and without ".excalidraw" for a drawing).
    static func title(of url: URL) -> String { NotesScan.title(of: url) }

    /// The path inside the folder.
    func path(of url: URL) -> String {
        guard let root else { return url.lastPathComponent }
        let base = root.standardizedFileURL.path
        let full = url.standardizedFileURL.path
        return full.hasPrefix(base + "/") ? String(full.dropFirst(base.count + 1)) : url.lastPathComponent
    }

    private static func modified(_ url: URL) -> Date { NotesScan.modified(url) }

    /// A note's path in the folder without ".md", as `asmo note PATH` takes it ("项目/ASMO").
    func id(of url: URL) -> String {
        let path = path(of: url)
        return path.lowercased().hasSuffix(".md") ? String(path.dropLast(3)) : path
    }

    /// Copies the note's permanent id (`id:` in its properties, given the first time), which `asmo note ID` finds
    /// wherever the note is moved or whatever it is renamed to.
    func copyID(of url: URL) {
        guard let text = read(url) else { return }
        var id = NoteID.id(in: text)
        if id == nil {
            let made = NoteID.make()
            guard (try? write(NoteID.adding(made, to: text), to: url, outside: true)) != nil else { NSSound.beep(); return }
            id = made
        }
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(id ?? "", forType: .string)
    }

    /// The note whose permanent id this is (only notes whose properties start the file are looked at).
    func note(withID id: String) -> URL? {
        guard !id.isEmpty, !id.contains("/") else { return nil }
        for url in notes where url.pathExtension.lowercased() == "md" {
            guard let handle = try? FileHandle(forReadingFrom: url) else { continue }
            let head = (try? handle.read(upToCount: 4096)) ?? Data()
            try? handle.close()
            guard head.starts(with: Data("---".utf8)) else { continue }
            if NoteID.id(in: String(decoding: head, as: UTF8.self)) == id { return url }
        }
        return nil
    }

    /// Notes added, removed or changed by something else since the last look (noticed when the reading is back).
    private func rescan() {
        guard let root else { return }
        scanner.request(root, noticeChanges: true)
    }

    // MARK: Reading and writing notes

    func read(_ url: URL) -> String? {
        guard let data = try? Data(contentsOf: url) else { return nil }
        return String(data: data, encoding: .utf8) ?? String(decoding: data, as: UTF8.self)
    }

    /// Writes a note (only when its text changed). Its stamp is noted so the write isn't taken for someone else's.
    /// `outside`: written for someone other than the open editor (an agent through the bridge), so an open note
    /// reads it again at once (or joins it with what is being typed there).
    func write(_ text: String, to url: URL, outside: Bool = false) throws {
        if read(url) == text { return }
        defer { if outside { changed += 1 } }
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data(text.utf8).write(to: url, options: .atomic)
        // The date is what was written here only while the file still says it: a change from elsewhere that came in
        // between keeps no date, so the next look at the folder finds it (it stayed unseen in the open note before).
        let stamp = Self.modified(url)
        stamps[url] = read(url) == text ? stamp : .distantPast
        writes[url] = .now
        NotesGit.shared.noteWritten()
        if !notes.contains(url) {
            // Known at once (links to it resolve); its place in the tree follows with the reading.
            notes.append(url)
            reload()
        }
    }

    func modifiedDate(_ url: URL) -> Date { Self.modified(url) }

    // MARK: Making, renaming, moving, removing

    /// A new note in `folder` (the notes folder by default), named "未命名" (then "未命名 2", …).
    func create(in folder: URL? = nil, name: String = String(localized: "未命名"), text: String = "") throws -> URL {
        guard let base = folder ?? root else { throw Failure(message: "No notes folder.") }
        let url = free(base, name: name, ext: "md")
        try write(text, to: url)
        reload()
        return url
    }

    func createFolder(in folder: URL? = nil, name: String = String(localized: "新文件夹")) throws -> URL {
        guard let base = folder ?? root else { throw Failure(message: "No notes folder.") }
        let url = free(base, name: name, ext: nil)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        // An empty folder isn't shown until it holds a note: give it one to start with.
        _ = try create(in: url)
        return url
    }

    private func free(_ folder: URL, name: String, ext: String?) -> URL {
        func candidate(_ index: Int) -> URL {
            let stem = index == 1 ? name : "\(name) \(index)"
            let url = folder.appendingPathComponent(stem)
            return ext.map { url.appendingPathExtension($0) } ?? url
        }
        var index = 1
        while FileManager.default.fileExists(atPath: candidate(index).path) { index += 1 }
        return candidate(index)
    }

    /// Renames a note (or folder). Links to a renamed note ("[[Old]]", "[[Old|shown]]", "[[Old#Part]]") follow it,
    /// as Obsidian does.
    @discardableResult
    func rename(_ url: URL, to name: String) throws -> URL {
        let clean = name.trimmingCharacters(in: .whitespacesAndNewlines).replacingOccurrences(of: "/", with: "-")
        guard !clean.isEmpty else { throw Failure(message: "A name is needed.") }
        let isFolder = (try? url.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) ?? false
        var target = url.deletingLastPathComponent().appendingPathComponent(clean)
        if !isFolder { target.appendPathExtension(url.pathExtension.isEmpty ? "md" : url.pathExtension) }
        guard target.standardizedFileURL != url.standardizedFileURL else { return url }
        // Only the case changes ("small talk" → "Small Talk"): the same file to this file system, renamed in two steps.
        let caseOnly = target.standardizedFileURL.path.lowercased() == url.standardizedFileURL.path.lowercased()
        guard caseOnly || !FileManager.default.fileExists(atPath: target.path) else { throw Failure(message: "「\(clean)」 already exists.") }
        if caseOnly {
            let step = url.deletingLastPathComponent().appendingPathComponent(UUID().uuidString)
            try FileManager.default.moveItem(at: url, to: step)
            try FileManager.default.moveItem(at: step, to: target)
        } else {
            try FileManager.default.moveItem(at: url, to: target)
        }
        if !isFolder { relink(from: Self.title(of: url), to: Self.title(of: target)) }
        reload()
        NotesGit.shared.noteWritten()
        return target
    }

    func move(_ url: URL, into folder: URL) throws -> URL {
        let target = folder.appendingPathComponent(url.lastPathComponent)
        guard target.standardizedFileURL != url.standardizedFileURL else { return url }
        guard !FileManager.default.fileExists(atPath: target.path) else {
            throw Failure(message: "「\(url.lastPathComponent)」 is already there.")
        }
        try FileManager.default.moveItem(at: url, to: target)
        reload()
        NotesGit.shared.noteWritten()
        return target
    }

    /// To the Trash (never deleted outright).
    func trash(_ url: URL) throws {
        try FileManager.default.trashItem(at: url, resultingItemURL: nil)
        reload()
        NotesGit.shared.noteWritten()
    }

    private func relink(from old: String, to new: String) {
        guard old != new else { return }
        let escaped = NSRegularExpression.escapedPattern(for: old)
        guard let regex = try? NSRegularExpression(pattern: #"(!?\[\[)"# + escaped + #"((?:[#|][^\]]*)?\]\])"#) else { return }
        let replacement = "$1" + NSRegularExpression.escapedTemplate(for: new) + "$2"
        for note in notes {
            guard let text = read(note) else { continue }
            let updated = regex.stringByReplacingMatches(in: text, range: NSRange(location: 0, length: (text as NSString).length),
                                                         withTemplate: replacement)
            if updated != text { try? write(updated, to: note) }
        }
    }

    // MARK: Links and pictures

    /// The note a link names: "Note", "folder/Note", with or without ".md" (the nearest match by name, as Obsidian
    /// does: same folder first).
    func note(named link: String, from: URL? = nil) -> URL? {
        let name = NoteMarkdown.target(link)
        guard !name.isEmpty else { return nil }
        let wanted = name.lowercased().hasSuffix(".md") ? String(name.dropLast(3)) : name
        if wanted.contains("/"), let root {
            let url = root.appendingPathComponent(wanted).appendingPathExtension("md")
            if FileManager.default.fileExists(atPath: url.path) { return url }
        }
        let matches = notes.filter { Self.title(of: $0).caseInsensitiveCompare(wanted.components(separatedBy: "/").last ?? wanted) == .orderedSame
            || $0.deletingPathExtension().lastPathComponent.caseInsensitiveCompare(wanted) == .orderedSame }
        if let from, let near = matches.first(where: { $0.deletingLastPathComponent() == from.deletingLastPathComponent() }) { return near }
        return matches.first
    }

    /// A picture (or drawing) a note shows: by path next to the note or in the folder, else by name anywhere in it.
    func attachment(named name: String, from note: URL?) -> URL? {
        let clean = name.removingPercentEncoding ?? name
        if clean.hasPrefix("/"), FileManager.default.fileExists(atPath: clean) { return URL(fileURLWithPath: clean) }
        var places: [URL] = []
        if let note { places.append(note.deletingLastPathComponent().appendingPathComponent(clean)) }
        if let root {
            places.append(root.appendingPathComponent(clean))
            places.append(attachmentFolder.appendingPathComponent(clean))
        }
        if let found = places.first(where: { FileManager.default.fileExists(atPath: $0.path) }) { return found }
        guard let root else { return nil }
        let file = (clean as NSString).lastPathComponent
        let enumerator = FileManager.default.enumerator(at: root, includingPropertiesForKeys: nil,
                                                        options: [.skipsHiddenFiles, .skipsPackageDescendants])
        while let item = enumerator?.nextObject() as? URL {
            if Self.hidden.contains(item.lastPathComponent) { enumerator?.skipDescendants(); continue }
            if item.lastPathComponent == file { return item }
            // A drawing named without its extension ("![[想法]]" for "想法.excalidraw.md").
            if item.lastPathComponent == file + ".excalidraw.md" || item.lastPathComponent == file + ".md" { return item }
        }
        return nil
    }

    /// Where new pictures go: the vault's own setting (Obsidian's "attachmentFolderPath"), else 附件.
    var attachmentFolder: URL {
        guard let root else { return FileManager.default.temporaryDirectory }
        let settings = root.appendingPathComponent(".obsidian/app.json")
        if let data = try? Data(contentsOf: settings),
           let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
           let path = object["attachmentFolderPath"] as? String, !path.isEmpty, path != "/", !path.hasPrefix("./") {
            return root.appendingPathComponent(path, isDirectory: true)
        }
        return root.appendingPathComponent("附件", isDirectory: true)
    }

    /// Saves a pasted or dropped picture into the picture folder; returns its file name (for "![[name]]").
    func savePicture(_ data: Data, ext: String) throws -> String {
        let folder = attachmentFolder
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let stamp = DateFormatter()
        stamp.dateFormat = "yyyyMMddHHmmss"
        var name = "Pasted image \(stamp.string(from: .now)).\(ext)"
        var index = 2
        while FileManager.default.fileExists(atPath: folder.appendingPathComponent(name).path) {
            name = "Pasted image \(stamp.string(from: .now)) \(index).\(ext)"
            index += 1
        }
        try data.write(to: folder.appendingPathComponent(name), options: .atomic)
        return name
    }

    /// A new, empty drawing in the drawings folder (画板 or Excalidraw when there is one).
    func createDrawing() throws -> URL {
        guard let root else { throw Failure(message: "No notes folder.") }
        let folder = ["画板", "Excalidraw"].map { root.appendingPathComponent($0) }
            .first { FileManager.default.fileExists(atPath: $0.path) } ?? root
        let stamp = Date.now.formatted(.verbatim("\(year: .defaultDigits)-\(month: .twoDigits)-\(day: .twoDigits) \(hour: .twoDigits(clock: .twentyFourHour, hourCycle: .zeroBased)).\(minute: .twoDigits)",
                                                timeZone: .current, calendar: .current))
        var url = folder.appendingPathComponent("画板 \(stamp).excalidraw.md")
        var number = 2
        while FileManager.default.fileExists(atPath: url.path) {
            url = folder.appendingPathComponent("画板 \(stamp) \(number).excalidraw.md")
            number += 1
        }
        try write(ExcalidrawFile.blank, to: url)
        reload()
        return url
    }

    // MARK: The home page

    /// Notes opened lately, newest first (kept between launches).
    private(set) var opened: [String] = UserDefaults.standard.stringArray(forKey: "notesOpened") ?? []

    /// When each of those was last opened (seconds since 1970, by path).
    private(set) var openedAt: [String: Double] = UserDefaults.standard.dictionary(forKey: "notesOpenedAt") as? [String: Double] ?? [:]

    func noteOpened(_ url: URL) {
        let key = path(of: url)
        opened.removeAll { $0 == key }
        opened.insert(key, at: 0)
        opened = Array(opened.prefix(40))
        openedAt[key] = Date.now.timeIntervalSince1970
        openedAt = openedAt.filter { opened.contains($0.key) }
        if ProcessInfo.processInfo.environment["ASMO_TEST_STORE"] == nil {
            UserDefaults.standard.set(opened, forKey: "notesOpened")
            UserDefaults.standard.set(openedAt, forKey: "notesOpenedAt")
        }
    }

    /// When a note was last opened here (nil: not lately).
    func lastOpened(_ url: URL) -> Date? {
        openedAt[path(of: url)].map { Date(timeIntervalSince1970: $0) }
    }

    /// The notes to go on with: the ones opened lately, then the ones written lately.
    func recent(_ count: Int) -> [URL] {
        var result: [URL] = []
        let byPath = Dictionary(notes.map { (path(of: $0), $0) }, uniquingKeysWith: { a, _ in a })
        for key in opened { if let url = byPath[key] { result.append(url) } }
        for url in notes.sorted(by: { modifiedDate($0) > modifiedDate($1) }) where !result.contains(url) { result.append(url) }
        return Array(result.prefix(count))
    }

    private var readable: [String: (stamp: Date, lines: [String])] = [:]

    /// A note's lines as read: marks taken off, headings, pictures, properties, code and empty lines left out.
    func readableLines(_ url: URL) -> [String] {
        let stamp = modifiedDate(url)
        if let known = readable[url.path], known.stamp == stamp { return known.lines }
        let text = read(url) ?? ""
        var lines: [String] = []
        for line in NoteMarkdown.lines(text) {
            switch line.kind {
            case .text, .bullet, .task, .quote: break
            default: continue
            }
            var words = (text as NSString).substring(with: line.range)
            if let marker = line.marker { words = (text as NSString).substring(with: NSRange(location: NSMaxRange(marker), length: NSMaxRange(line.range) - NSMaxRange(marker))) }
            words = words.replacingOccurrences(of: #"!\[\[[^\]]*\]\]|!\[[^\]]*\]\([^)]*\)"#, with: "", options: .regularExpression)
            words = words.replacingOccurrences(of: #"\[\[([^\]|#]*)(#[^\]|]*)?\|?([^\]]*)\]\]"#, with: "$1$3", options: .regularExpression)
            words = words.replacingOccurrences(of: #"\[([^\]]*)\]\([^)]*\)"#, with: "$1", options: .regularExpression)
            // "> [!tip] Title": the kind of callout isn't part of what it says.
            if line.kind == .quote { words = words.replacingOccurrences(of: #"^\s*>?\s*\[![^\]]+\][+-]?"#, with: "", options: .regularExpression) }
            words = words.replacingOccurrences(of: #"\*\*|__|~~|==|`"#, with: "", options: .regularExpression)
            words = words.trimmingCharacters(in: .whitespaces)
            if !words.isEmpty { lines.append(words) }
        }
        readable[url.path] = (stamp, lines)
        return lines
    }

    /// The first words of a note, for a card.
    func excerpt(_ url: URL, length: Int = 120) -> String {
        var result = ""
        for line in readableLines(url) {
            result += (result.isEmpty ? "" : "  ") + line
            if result.count >= length { break }
        }
        return String(result.prefix(length))
    }

    /// One line from a note worth reading again (long enough to say something), chosen by `seed`.
    func quote(_ url: URL, seed: Int) -> String? {
        let all = readableLines(url)
        // A sentence: long enough, mostly words (no drawings in box characters, no bare links, nothing secret).
        func sayable(_ line: String) -> Bool {
            guard line.count >= 18, line.count <= 240, !line.hasPrefix("http") else { return false }
            if line.range(of: #"[\x{2500}-\x{257F}→←↑↓┐┘└┌|]"#, options: .regularExpression) != nil { return false }
            if line.range(of: #"(?i)密码|password|pwd|账号|token|key\s*[:：]"#, options: .regularExpression) != nil { return false }
            let letters = line.unicodeScalars.filter { CharacterSet.letters.contains($0) }.count
            return Double(letters) / Double(line.unicodeScalars.count) > 0.6
        }
        let candidates = all.indices.filter { sayable(all[$0]) }
        guard !candidates.isEmpty else { return nil }
        // The line and what follows it, a short passage.
        var index = candidates[abs(seed) % candidates.count]
        var passage = all[index]
        while passage.count < 90, index + 1 < all.count, sayable(all[index + 1]) || all[index + 1].count >= 6 {
            index += 1
            if all[index].range(of: #"(?i)密码|password|pwd"#, options: .regularExpression) != nil { break }
            passage += "\n" + all[index]
        }
        return passage
    }

    // MARK: Searching

    struct Hit: Identifiable {
        var id: String { url.path + "#\(line)" }
        var url: URL
        var title: String
        var line: Int
        var snippet: String
    }

    /// Notes whose name contains every word, best first.
    func named(_ query: String) -> [URL] {
        let words = query.lowercased().split(separator: " ").map(String.init)
        // The stamps the last reading of the folder took (asking the disk twice per comparison took long).
        guard !words.isEmpty else { return notes.sorted { (stamps[$0] ?? .distantPast) > (stamps[$1] ?? .distantPast) } }
        let q = query.lowercased()
        return notes.filter { url in
            let name = path(of: url).lowercased()
            return words.allSatisfy(name.contains)
        }.map { ($0, Self.title(of: $0).lowercased()) }.sorted { a, b in
            if a.1.hasPrefix(q) != b.1.hasPrefix(q) { return a.1.hasPrefix(q) }
            return a.1.count < b.1.count
        }.map(\.0)
    }

    /// Lines of notes containing the text (up to `limit`).
    func search(_ query: String, limit: Int = 200) -> [Hit] {
        Self.search(query, in: notes.map { ($0, stamps[$0]) }, texts: texts, limit: limit)
    }

    /// The same, read away from the main thread: typing in a search box never waits for the notes to be read.
    /// The notes' words are kept in memory, read again only when a note's file changed.
    func searchInBackground(_ query: String, limit: Int = 200) async -> [Hit] {
        let list = notes.map { ($0, stamps[$0]) }
        let texts = texts
        return await Task.detached(priority: .userInitiated) {
            Self.search(query, in: list, texts: texts, limit: limit)
        }.value
    }

    /// The words of every note, kept between searches (a search of 800 notes otherwise read them all from disk at
    /// every key typed).
    private let texts = NoteTexts()

    nonisolated private static func search(_ query: String, in list: [(URL, Date?)], texts: NoteTexts, limit: Int) -> [Hit] {
        let wanted = query.trimmingCharacters(in: .whitespaces)
        guard !wanted.isEmpty else { return [] }
        let needle = Array(NoteTexts.folded(wanted).utf8)
        var hits: [Hit] = []
        for (url, stamp) in list {
            if Task.isCancelled { return hits }
            // A note that doesn't hold the words at all is passed over at once.
            guard let note = texts.note(url, stamp: stamp), NoteTexts.holds(note.whole, needle) else { continue }
            for (index, line) in note.folded.enumerated() where NoteTexts.holds(line, needle) {
                hits.append(Hit(url: url, title: NotesScan.title(of: url), line: index,
                                snippet: String(note.lines[index].trimmingCharacters(in: .whitespacesAndNewlines).prefix(160))))
                if hits.count >= limit { return hits }
            }
        }
        return hits
    }

    /// Reads every note's words into memory in the background, so the first search is as quick as the next ones.
    private func warmTexts() {
        let list = notes.map { ($0, stamps[$0]) }
        let texts = texts
        Task.detached(priority: .utility) { for (url, stamp) in list { _ = texts.note(url, stamp: stamp) } }
    }

    struct Failure: LocalizedError {
        let message: String
        var errorDescription: String? { message }
    }
}

/// The notes' words in memory, each with the modification stamp it was read at (a changed stamp reads it again),
/// kept also folded (no case, accents or full-width forms) as bytes: a search compares bytes, about a hundred times
/// quicker than comparing the text case- and accent-blind at every key typed.
final class NoteTexts: @unchecked Sendable {
    struct Note {
        var stamp: Date
        var lines: [String]
        var folded: [[UInt8]]
        var whole: [UInt8]
    }

    private let lock = NSLock()
    private var kept: [URL: Note] = [:]

    func note(_ url: URL, stamp: Date?) -> Note? {
        let stamp = stamp ?? NotesScan.modified(url)
        lock.lock()
        let found = kept[url]
        lock.unlock()
        if let found, found.stamp == stamp { return found }
        guard let data = try? Data(contentsOf: url) else { return nil }
        let text = String(data: data, encoding: .utf8) ?? String(decoding: data, as: UTF8.self)
        let lines = text.split(separator: "\n", omittingEmptySubsequences: false).map { String($0) }
        let folded = lines.map { Array(Self.folded($0).utf8) }
        let note = Note(stamp: stamp, lines: lines, folded: folded, whole: Array(folded.joined(separator: [10])))
        lock.lock()
        kept[url] = note
        lock.unlock()
        return note
    }

    static func folded(_ text: String) -> String {
        text.folding(options: [.caseInsensitive, .diacriticInsensitive, .widthInsensitive], locale: nil)
    }

    static func holds(_ bytes: [UInt8], _ wanted: [UInt8]) -> Bool {
        guard !wanted.isEmpty, bytes.count >= wanted.count else { return false }
        return bytes.withUnsafeBytes { hay in
            wanted.withUnsafeBytes { memmem(hay.baseAddress, hay.count, $0.baseAddress, $0.count) != nil }
        }
    }
}
#endif

#if os(macOS)
/// Whether this Mac's user has been through the welcome. Someone who used 逐日 before it existed counts as having
/// been (their Calendar copy, notes folder or notes are there already).
enum Onboarding {
    static var key: String { ProcessInfo.processInfo.environment["ASMO_TEST_STORE"] == "fresh" ? "onboardingDone.fresh" : "onboardingDone" }

    static var done: Bool {
        let defaults = UserDefaults.standard
        if let value = defaults.object(forKey: key) as? Bool { return value }
        if let store = ProcessInfo.processInfo.environment["ASMO_TEST_STORE"] { return store != "fresh" }
        let used = defaults.string(forKey: "appleMirror.calendar.main") != nil || defaults.string(forKey: NotesLibrary.folderKey) != nil
            || defaults.string(forKey: "lastNote") != nil || FileManager.default.fileExists(atPath: AppPaths.support.appendingPathComponent("ASMO.store").path)
        if used { defaults.set(true, forKey: key) }
        return used
    }

    static func finish() { UserDefaults.standard.set(true, forKey: key) }


    /// Called before the planner's store is opened for the first time: opening it makes the file that otherwise
    /// says "used before", so a new Mac would skip the welcome.
    static func decideBeforeOpening() {
        let defaults = UserDefaults.standard
        #if DEBUG
        // ASMO_TEST_FIRST=1 on the fresh store: a first launch again, whatever earlier test runs chose.
        let environment = ProcessInfo.processInfo.environment
        if environment["ASMO_TEST_FIRST"] != nil, environment["ASMO_TEST_STORE"] == "fresh",
           defaults.object(forKey: "restoreResume.fresh") == nil {  // (not when a restore has just reopened it)
            for name in ["onboardingDone", "hiddenLines", "eventSources", "importantSources", "examplePage", "restoreSaid", "restoreResume", "archiveInPages"] {
                defaults.removeObject(forKey: name + ".fresh")
            }
        }
        #endif
        guard defaults.object(forKey: key) == nil, ProcessInfo.processInfo.environment["ASMO_TEST_STORE"] == nil else { return }
        if !done { defaults.set(false, forKey: key) }
    }
}

/// Keeps a notes folder that is a Git repository in step with its remote, as the Obsidian Git plugin did (the phone
/// reads the notes through it): pulls on launch and every ten minutes, commits and pushes two minutes after 逐日
/// last wrote a note, and on quitting. A pull that conflicts is undone and said, never left half-merged.
@MainActor
final class NotesGit: ObservableObject {
    static let shared = NotesGit()

    enum State: Equatable { case idle, syncing, done(Date), failed(String) }
    @Published private(set) var state: State = .idle

    private var pendingPush: DispatchWorkItem?
    private var timer: Timer?
    private var running = false

    /// Testing uses a copy of the notes whose remote is the real one: no syncing there unless asked for.
    private var allowed: Bool {
        let environment = ProcessInfo.processInfo.environment
        return environment["ASMO_TEST_STORE"] == nil || environment["ASMO_TEST_GIT"] != nil
    }

    private var root: URL? {
        guard allowed, let root = NotesLibrary.shared.root,
              FileManager.default.fileExists(atPath: root.appendingPathComponent(".git").path) else { return nil }
        return root
    }

    func start() {
        guard timer == nil, root != nil else { return }
        DispatchQueue.main.asyncAfter(deadline: .now() + 4) { self.sync() }
        timer = Timer.scheduledTimer(withTimeInterval: 600, repeats: true) { _ in
            MainActor.assumeIsolated { NotesGit.shared.sync() }
        }
        NotificationCenter.default.addObserver(forName: NSApplication.willTerminateNotification, object: nil, queue: .main) { _ in
            MainActor.assumeIsolated {
                PlannerBackup.shared.saveIfNeeded()
                NotesGit.shared.syncNow(timeout: 8)
            }
        }
    }

    /// A note was written here: pushed once writing has settled.
    func noteWritten() {
        guard root != nil else { return }
        pendingPush?.cancel()
        let work = DispatchWorkItem { [weak self] in self?.sync() }
        pendingPush = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 120, execute: work)
    }

    func sync() {
        guard let root, !running else { return }
        running = true
        state = .syncing
        DispatchQueue.global(qos: .utility).async {
            let result = Self.run(in: root)
            DispatchQueue.main.async {
                MainActor.assumeIsolated {
                    let git = NotesGit.shared
                    git.running = false
                    git.state = result.map { .failed($0) } ?? .done(.now)
                    NotesLibrary.shared.reload()
                }
            }
        }
    }

    /// Quitting: commit and push now, waiting a little for it.
    private func syncNow(timeout: TimeInterval) {
        guard let root, !running else { return }
        let done = DispatchSemaphore(value: 0)
        DispatchQueue.global(qos: .userInitiated).async {
            _ = Self.run(in: root)
            done.signal()
        }
        _ = done.wait(timeout: .now() + timeout)
    }

    /// Commit what changed, merge the remote's changes, push. Returns what went wrong, if anything.
    nonisolated private static func run(in root: URL) -> String? {
        let stamp = DateFormatter()
        stamp.dateFormat = "yyyy-MM-dd HH:mm:ss"
        _ = git(["add", "-A"], in: root)
        let status = git(["status", "--porcelain"], in: root)
        if status.code == 0, !status.output.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            let commit = git(["commit", "-m", "vault backup: \(stamp.string(from: .now))"], in: root)
            if commit.code != 0 { return String(localized: "笔记没能提交：") + commit.output.suffix(200) }
        }
        let hasRemote = !git(["remote"], in: root).output.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        guard hasRemote else { return nil }
        let pull = git(["pull", "--no-rebase", "--no-edit"], in: root)
        if pull.code != 0 {
            _ = git(["merge", "--abort"], in: root)
            return String(localized: "笔记和远端有冲突，没有合并：") + pull.output.suffix(200)
        }
        let push = git(["push"], in: root)
        if push.code != 0 { return String(localized: "笔记没能推送：") + push.output.suffix(200) }
        return nil
    }

    nonisolated private static func git(_ arguments: [String], in folder: URL) -> (code: Int32, output: String) {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/git")
        process.arguments = ["-C", folder.path] + arguments
        var environment = ProcessInfo.processInfo.environment
        environment["GIT_TERMINAL_PROMPT"] = "0"
        process.environment = environment
        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = pipe
        do { try process.run() } catch { return (-1, error.localizedDescription) }
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        return (process.terminationStatus, String(decoding: data, as: UTF8.self))
    }
}
#endif
