import Foundation

/// The notes folder as read from disk: its tree of folders and notes, every note, and when each was last changed.
/// Reading it touches every folder, and a folder can hang (iCloud downloading, a slow or gone disk), so it is read
/// off the main thread by `NotesScanQueue`, never by the interface or the agent door.
struct NotesScan: Equatable, Sendable {
    struct Node: Identifiable, Hashable, Sendable {
        /// The path inside the folder ("个人/账号.md").
        var id: String
        var name: String
        var url: URL
        var isFolder: Bool
        var children: [Node]?
    }

    var root: URL
    var tree: [Node] = []
    /// Every note, in the order they were found.
    var notes: [URL] = []
    var stamps: [URL: Date] = [:]
    /// When the reading began (a note written after this keeps the stamp its writer noted).
    var started = Date.distantPast

    /// Folders that are the tools', not the writer's.
    static let hidden: Set<String> = [".obsidian", ".git", ".trash", ".github", "node_modules"]

    /// Reads the folder (blocking: call it off the main thread).
    static func read(_ root: URL) -> NotesScan {
        var scan = NotesScan(root: root, started: .now)
        try? FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        var all: [URL] = []
        scan.tree = walk(root, base: root.standardizedFileURL.path, into: &all)
        scan.notes = all
        scan.stamps = Dictionary(all.map { ($0, modified($0)) }, uniquingKeysWith: { first, _ in first })
        return scan
    }

    private static func walk(_ folder: URL, base: String, into all: inout [URL]) -> [Node] {
        let items = (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: [.isDirectoryKey],
                                                                  options: [.skipsHiddenFiles])) ?? []
        var folders: [Node] = []
        var files: [Node] = []
        for item in items {
            let name = item.lastPathComponent
            if hidden.contains(name) { continue }
            let isFolder = (try? item.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) ?? false
            if isFolder {
                let children = walk(item, base: base, into: &all)
                // A folder with no notes in it (pictures only) isn't shown.
                guard !children.isEmpty else { continue }
                folders.append(Node(id: path(of: item, base: base), name: name, url: item, isFolder: true, children: children))
            } else if item.pathExtension.lowercased() == "md" {
                all.append(item)
                files.append(Node(id: path(of: item, base: base), name: title(of: item), url: item, isFolder: false, children: nil))
            }
        }
        let order: (Node, Node) -> Bool = { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
        return folders.sorted(by: order) + files.sorted(by: order)
    }

    /// A note's name: its file name without ".md" (and without ".excalidraw" for a drawing).
    static func title(of url: URL) -> String {
        var name = url.deletingPathExtension().lastPathComponent
        if name.hasSuffix(".excalidraw") { name = String(name.dropLast(".excalidraw".count)) }
        return name
    }

    /// The path inside the folder whose standardized path is `base`.
    static func path(of url: URL, base: String) -> String {
        let full = url.standardizedFileURL.path
        return full.hasPrefix(base + "/") ? String(full.dropFirst(base.count + 1)) : url.lastPathComponent
    }

    /// Whether something other than the app changed the notes between two readings. Notes that came or went count only
    /// when `noticeNew` (a reading asked for by the app after making or moving one doesn't). A known note with another
    /// date always counts: this reading's dates replace the old ones, so no later reading would find that change.
    static func changed(from before: [URL: Date], to after: [URL: Date], noticeNew: Bool) -> Bool {
        if noticeNew, before.count != after.count { return true }
        return after.contains { note, date in before[note].map { $0 != date } ?? noticeNew }
    }

    /// Read from the file each time: a URL keeps resource values it was asked for, so the time of a file just written
    /// would otherwise come back as it was before (and the write be taken for someone else's a moment later).
    static func modified(_ url: URL) -> Date {
        var fresh = url
        fresh.removeAllCachedResourceValues()
        return (try? fresh.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast
    }
}

/// Reads the notes folder in the background, one reading at a time. Asking while a reading is under way asks for one
/// more after it (asks in between fold into that one), so a folder that hangs never piles readings up, and never
/// holds up the main thread: the last reading stays in use until the next one comes back.
@MainActor
final class NotesScanQueue {
    typealias Reader = @Sendable (URL) -> NotesScan

    /// Called on the main actor with each finished reading, and whether changes made elsewhere should be noticed.
    var apply: (NotesScan, _ noticeChanges: Bool) -> Void = { _, _ in }

    private let reader: Reader
    private var running: (root: URL, token: Int)?
    private var pending: (root: URL, notice: Bool)?
    private var token = 0
    private var waiters: [Int: CheckedContinuation<Bool, Never>] = [:]
    private var nextWaiter = 0

    init(reader: @escaping Reader = { NotesScan.read($0) }) {
        self.reader = reader
    }

    /// Whether a reading is under way.
    var busy: Bool { running != nil }

    /// Asks for a reading of `root`. Returns at once; the result comes through `apply`.
    func request(_ root: URL, noticeChanges: Bool = false) {
        if let running, running.root == root {
            pending = (root, noticeChanges || (pending?.notice ?? false))
            return
        }
        // Nothing under way, or another folder now (a reading of the old one that hangs mustn't hold up the new one).
        pending = nil
        start(root, notice: noticeChanges)
    }

    /// Waits until no reading is under way or asked for, at most `seconds`. Says whether it finished in time.
    func settled(within seconds: Double) async -> Bool {
        guard busy || pending != nil else { return true }
        nextWaiter += 1
        let id = nextWaiter
        return await withCheckedContinuation { continuation in
            waiters[id] = continuation
            Task { @MainActor [weak self] in
                try? await Task.sleep(for: .seconds(seconds))
                self?.wake(id, false)
            }
        }
    }

    private func wake(_ id: Int, _ value: Bool) {
        waiters.removeValue(forKey: id)?.resume(returning: value)
    }

    private func start(_ root: URL, notice: Bool) {
        token += 1
        let mine = token
        running = (root, mine)
        let reader = reader
        // A plain dispatch thread, not the concurrency pool: a reading stuck in the file system must not tie up the
        // threads every task shares.
        DispatchQueue.global(qos: .utility).async {
            let scan = reader(root)
            Task { @MainActor [weak self] in self?.finished(scan, token: mine, notice: notice) }
        }
    }

    private func finished(_ scan: NotesScan, token finished: Int, notice: Bool) {
        // A reading of a folder no longer shown (it was changed meanwhile) is dropped.
        guard running?.token == finished else { return }
        running = nil
        apply(scan, notice)
        if let next = pending {
            pending = nil
            start(next.root, notice: next.notice)
        } else {
            for id in Array(waiters.keys) { wake(id, true) }
        }
    }
}
