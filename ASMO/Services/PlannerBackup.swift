#if os(macOS)
import AppKit
import CryptoKit
import Foundation
import IOKit
import SwiftData

/// The planner (to-dos, times, the days' pages, routines, important dates) kept beside the notes, in
/// `.asmo/<this Mac>/` inside the notes folder: when that folder is a Git repository, it goes to GitHub with the
/// notes, so nothing is only on this Mac. Obsidian doesn't show a folder whose name starts with a dot.
/// Written a little after each change (and on quitting); a new Mac restores from it.
@MainActor
final class PlannerBackup: ObservableObject {
    static let shared = PlannerBackup()

    enum State: Equatable { case idle, saved(Date), failed(String) }
    @Published private(set) var state: State = .idle

    private var context: ModelContext?
    private var dirty = false
    private var pending: DispatchWorkItem?
    private var observers: [NSObjectProtocol] = []
    /// Restoring writes many records at once: those saves aren't changes to back up.
    private var restoring = false

    /// Testing never writes into a notes folder unless asked (ASMO_TEST_BACKUP=1).
    private var allowed: Bool {
        let environment = ProcessInfo.processInfo.environment
        return environment["ASMO_TEST_STORE"] == nil || environment["ASMO_TEST_BACKUP"] != nil
    }

    /// This Mac (and account on it), the same after 逐日 is removed and set up again: a digest of the hardware's id, which
    /// itself stays here.
    static let macID: String = {
        let service = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("IOPlatformExpertDevice"))
        defer { IOObjectRelease(service) }
        guard let id = IORegistryEntryCreateCFProperty(service, kIOPlatformUUIDKey as CFString, kCFAllocatorDefault, 0)?
            .takeRetainedValue() as? String else { return installID }
        return SHA256.hash(data: Data(("asmo.backup." + id + "." + NSUserName()).utf8)).prefix(8).map { String(format: "%02x", $0) }.joined()
    }()

    private static let installKey = testing("backupDeviceID")
    /// Test runs share the settings with the app in use: theirs go under names of their own.
    private static func testing(_ key: String) -> String { ProcessInfo.processInfo.environment["ASMO_TEST_STORE"].map { key + "." + $0 } ?? key }

    /// This setup of 逐日.
    static var installID: String {
        let defaults = UserDefaults.standard
        if let id = defaults.string(forKey: installKey), !id.isEmpty { return id }
        let id = UUID().uuidString
        defaults.set(id, forKey: installKey)
        return id
    }

    static var deviceName: String { Host.current().localizedName ?? "Mac" }

    /// This Mac's folder inside `.asmo` of the notes folder.
    static func ownFolder(in root: URL) -> URL {
        let base = root.appendingPathComponent(PlannerSnapshot.folderName, isDirectory: true)
        let names = (try? FileManager.default.contentsOfDirectory(atPath: base.path)) ?? []
        return base.appendingPathComponent(PlannerSnapshot.ownFolder(among: names, device: deviceName, id: macID), isDirectory: true)
    }

    private var folder: URL? {
        guard allowed, let root = NotesLibrary.shared.root, FileManager.default.fileExists(atPath: root.path) else { return nil }
        let own = Self.ownFolder(in: root)
        if settled.insert(own.path).inserted { takeOver(own) }
        return own
    }
    private var settled = Set<String>()

    /// Until 2.18.2 the folder went by the setup, not the Mac: the one this setup has been writing becomes the Mac's.
    private func takeOver(_ own: URL) {
        let files = FileManager.default, base = own.deletingLastPathComponent()
        guard !files.fileExists(atPath: own.path) else { return }
        let names = (try? files.contentsOfDirectory(atPath: base.path)) ?? []
        let old = base.appendingPathComponent(PlannerSnapshot.ownFolder(among: names, device: Self.deviceName, id: Self.installID))
        guard old != own, files.fileExists(atPath: old.path) else { return }
        do { try files.moveItem(at: old, to: own); Self.claim(own) } catch {}
    }

    /// The backups this setup goes on writing although another one began them (restored from, or its own under the old name).
    private static let claimedKey = testing("backupsClaimed")
    static func claim(_ folder: URL) {
        let defaults = UserDefaults.standard
        let known = defaults.stringArray(forKey: claimedKey) ?? []
        if !known.contains(folder.path) { defaults.set(known + [folder.path], forKey: claimedKey) }
    }

    /// Whether what is in `folder` may be written over: nothing, this setup's own, or claimed.
    private static func isOurs(_ folder: URL) -> Bool {
        let file = folder.appendingPathComponent(PlannerSnapshot.fileName)
        guard FileManager.default.fileExists(atPath: file.path) else { return true }
        if (UserDefaults.standard.stringArray(forKey: claimedKey) ?? []).contains(folder.path) { return true }
        guard let data = try? Data(contentsOf: file), let snapshot = try? PlannerSnapshot.decoder().decode(PlannerSnapshot.self, from: data) else { return false }
        return snapshot.install == installID
    }
    private var ours = Set<String>()

    /// 逐日 set up again on this Mac without restoring: the backup from before stays, beside the one now beginning.
    private func makeRoom(at folder: URL) throws {
        guard !ours.contains(folder.path) else { return }
        if !Self.isOurs(folder) {
            let made = Self.savedAt(folder) ?? .now
            try FileManager.default.moveItem(at: folder, to: folder.deletingLastPathComponent()
                .appendingPathComponent(PlannerSnapshot.asideFolder(folder.lastPathComponent, exportedAt: made), isDirectory: true))
        }
        ours.insert(folder.path)
    }

    func start(_ container: ModelContainer) {
        guard context == nil else { return }
        context = container.mainContext
        observers.append(NotificationCenter.default.addObserver(forName: ModelContext.didSave, object: nil, queue: .main) { _ in
            MainActor.assumeIsolated { PlannerBackup.shared.changed() }
        })
        observers.append(NotificationCenter.default.addObserver(forName: NSApplication.willTerminateNotification, object: nil, queue: .main) { _ in
            MainActor.assumeIsolated { PlannerBackup.shared.saveIfNeeded() }
        })
        // The first launch with this: a backup now, so there is one before anything changes.
        DispatchQueue.main.asyncAfter(deadline: .now() + 6) {
            MainActor.assumeIsolated {
                let backup = PlannerBackup.shared
                if let folder = backup.folder, !FileManager.default.fileExists(atPath: folder.appendingPathComponent(PlannerSnapshot.fileName).path) {
                    backup.dirty = true
                    backup.saveIfNeeded()
                } else if let folder = backup.folder, Self.isOurs(folder), let date = Self.savedAt(folder) {
                    backup.state = .saved(date)
                }
            }
        }
    }

    /// Something in the planner was saved: backed up once writing has settled.
    private func changed() {
        guard !restoring, folder != nil else { return }
        dirty = true
        pending?.cancel()
        let work = DispatchWorkItem { MainActor.assumeIsolated { PlannerBackup.shared.saveIfNeeded() } }
        pending = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 30, execute: work)
    }

    /// Writes the backup if anything changed since the last one; the notes' sync takes it to GitHub.
    func saveIfNeeded() {
        guard dirty, !restoring else { return }
        save()
    }

    /// Writes the backup now. Returns what went wrong, if anything.
    @discardableResult
    func save() -> String? {
        pending?.cancel()
        guard let context, let folder else { return String(localized: "还没有笔记文件夹，日程没地方备份") }
        do {
            try makeRoom(at: folder)
            try Self.write(Self.snapshot(context), pages: Self.pageData(context), to: folder)
            dirty = false
            state = .saved(.now)
            NotesGit.shared.noteWritten()
            return nil
        } catch {
            let message = String(localized: "日程没能备份：") + error.localizedDescription
            state = .failed(message)
            return message
        }
    }

    /// Which imported documents' history is in the pages. It is in the backup too: without it a restored planner
    /// wrote all of it into the pages a second time.
    static var archivesInPagesKey: String { "archiveInPages." + (ProcessInfo.processInfo.environment["ASMO_TEST_STORE"] ?? "main") }

    // MARK: Reading the planner

    static func snapshot(_ context: ModelContext) throws -> PlannerSnapshot {
        var snapshot = PlannerSnapshot(exportedAt: .now, device: deviceName)
        snapshot.mac = macID
        snapshot.install = installID
        snapshot.tasks = try context.fetch(FetchDescriptor<TaskRecord>()).map {
            .init(id: $0.id, title: $0.title, note: $0.note, year: $0.year, month: $0.month, day: $0.day, hour: $0.hour, minute: $0.minute,
                  completed: $0.completed, createdAt: $0.createdAt, importKey: $0.importKey, pendingReminder: $0.pendingReminder,
                  endMinute: $0.endMinute, calendarLinked: $0.calendarLinked, linkedEventStart: $0.linkedEventStart,
                  sourceText: $0.sourceText, carriedFrom: $0.carriedFrom, parentID: $0.parentID, titleStyle: $0.titleStyle)
        }
        snapshot.dayNotes = try context.fetch(FetchDescriptor<DayNote>()).map { .init(dayKey: $0.dayKey, body: $0.body, updatedAt: $0.updatedAt) }
        snapshot.archives = try context.fetch(FetchDescriptor<ArchiveDocument>()).map {
            .init(digest: $0.digest, title: $0.title, raw: $0.raw, defaultYear: $0.defaultYear, addedAt: $0.addedAt)
        }
        let marks = Set(snapshot.archives.map(\.pageMark))
        snapshot.archivesInPages = (UserDefaults.standard.stringArray(forKey: archivesInPagesKey) ?? []).filter(marks.contains).sorted()
        snapshot.journalEdits = try context.fetch(FetchDescriptor<JournalArchiveEdit>()).map {
            .init(recordKey: $0.recordKey, body: $0.body, updatedAt: $0.updatedAt)
        }
        snapshot.receipts = try context.fetch(FetchDescriptor<ImportReceipt>()).map(\.key)
        snapshot.dates = try context.fetch(FetchDescriptor<ImportantDateRecord>()).map {
            .init(id: $0.id, title: $0.title, kind: $0.kindRaw, system: $0.systemRaw, month: $0.month, day: $0.day, year: $0.year,
                  timeZoneID: $0.timeZoneID, original: $0.original, importKey: $0.importKey,
                  alternativeMonth: $0.alternativeMonth, alternativeDay: $0.alternativeDay)
        }
        snapshot.routines = try context.fetch(FetchDescriptor<RoutineRecord>()).map {
            .init(id: $0.id, title: $0.title, weekdays: $0.weekdaysRaw, startMinute: $0.startMinute, endMinute: $0.endMinute,
                  startDay: $0.startDay, endDay: $0.endDay, order: $0.order, createdAt: $0.createdAt, monthDay: $0.monthDay)
        }
        snapshot.marks = try context.fetch(FetchDescriptor<RoutineMark>()).map {
            .init(routineID: $0.routineID, dayKey: $0.dayKey, skipped: $0.skipped, updatedAt: $0.updatedAt)
        }
        snapshot.pages = try context.fetch(FetchDescriptor<DayPage>()).map {
            .init(dayKey: $0.dayKey, updatedAt: $0.updatedAt, pendingRaw: $0.pendingRaw, hasFile: !($0.rtfd?.isEmpty ?? true),
                  anchorsRaw: $0.anchorsRaw)
        }
        snapshot.sort()
        return snapshot
    }

    static func pageData(_ context: ModelContext) throws -> [String: (data: Data, updated: Date)] {
        var pages: [String: (Data, Date)] = [:]
        for page in try context.fetch(FetchDescriptor<DayPage>()) {
            guard let data = page.rtfd, !data.isEmpty else { continue }
            // Two records for one day (an old duplicate): the later one is the page.
            if let known = pages[page.dayKey], known.1 >= page.updatedAt { continue }
            pages[page.dayKey] = (data, page.updatedAt)
        }
        return pages
    }

    /// The snapshot and the pages into `folder`: a page file is written only when its day changed; files for pages
    /// that are gone are taken away. The snapshot is written last, so a folder with one is complete.
    nonisolated static func write(_ snapshot: PlannerSnapshot, pages: [String: (data: Data, updated: Date)], to folder: URL) throws {
        let files = FileManager.default
        let pagesFolder = folder.appendingPathComponent(PlannerSnapshot.pagesFolder, isDirectory: true)
        try files.createDirectory(at: pagesFolder, withIntermediateDirectories: true)
        for (key, page) in pages {
            let url = pagesFolder.appendingPathComponent(PlannerSnapshot.pageFile(key))
            let stamp = (try? url.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate
            if let stamp, abs(stamp.timeIntervalSince(page.updated)) < 1, (try? url.resourceValues(forKeys: [.fileSizeKey]))?.fileSize == page.data.count {
                continue
            }
            try page.data.write(to: url, options: .atomic)
            try? files.setAttributes([.modificationDate: page.updated], ofItemAtPath: url.path)
        }
        let wanted = Set(pages.keys.map(PlannerSnapshot.pageFile))
        for name in (try? files.contentsOfDirectory(atPath: pagesFolder.path)) ?? [] where !wanted.contains(name) {
            try? files.removeItem(at: pagesFolder.appendingPathComponent(name))
        }
        try PlannerSnapshot.encoder().encode(snapshot).write(to: folder.appendingPathComponent(PlannerSnapshot.fileName), options: .atomic)
    }

    nonisolated static func savedAt(_ folder: URL) -> Date? {
        guard let data = try? Data(contentsOf: folder.appendingPathComponent(PlannerSnapshot.fileName)),
              let snapshot = try? PlannerSnapshot.decoder().decode(PlannerSnapshot.self, from: data) else { return nil }
        return snapshot.exportedAt
    }

    // MARK: Restoring

    /// The planner is empty (a new Mac): a backup can come in without asking.
    func plannerIsEmpty() -> Bool {
        guard let context else { return true }
        return Self.isEmpty(context)
    }

    static func isEmpty(_ context: ModelContext) -> Bool {
        ((try? context.fetchCount(FetchDescriptor<TaskRecord>())) ?? 0) == 0
            && ((try? context.fetchCount(FetchDescriptor<DayPage>())) ?? 0) == 0
            && ((try? context.fetchCount(FetchDescriptor<RoutineRecord>())) ?? 0) == 0
            && ((try? context.fetchCount(FetchDescriptor<ImportantDateRecord>())) ?? 0) == 0
    }

    /// The newest backup in a notes folder, from any Mac (this one's included).
    func newest(in root: URL) -> (folder: URL, snapshot: PlannerSnapshot)? {
        all(in: root).first
    }

    /// Every backup in a notes folder that holds something, the one to bring back first (PlannerSnapshot.ranked).
    func all(in root: URL) -> [(folder: URL, snapshot: PlannerSnapshot)] {
        PlannerSnapshot.ranked(PlannerSnapshot.backups(in: root))
    }

    /// The same, one for each Mac with its earlier ones behind it.
    func byMac(in root: URL) -> [(latest: (folder: URL, snapshot: PlannerSnapshot), earlier: [(folder: URL, snapshot: PlannerSnapshot)])] {
        PlannerSnapshot.byMac(all(in: root))
    }

    private static var pendingKey: String {
        ProcessInfo.processInfo.environment["ASMO_TEST_STORE"].map { "pendingRestore." + $0 } ?? "pendingRestore"
    }
    static var resumeKey: String {
        ProcessInfo.processInfo.environment["ASMO_TEST_STORE"].map { "restoreResume." + $0 } ?? "restoreResume"
    }
    /// What the last restore brought back (said once, in the welcome or Settings, after reopening).
    static var saidKey: String {
        ProcessInfo.processInfo.environment["ASMO_TEST_STORE"].map { "restoreSaid." + $0 } ?? "restoreSaid"
    }

    /// Restoring happens as 逐日 opens, before any window reads the planner (a page on screen while its items
    /// change under it would be written back wrong): the folder is remembered and 逐日 reopens.
    /// `resumeWelcome` is the welcome's step to come back to.
    func requestRestore(from folder: URL, resumeWelcome: Int? = nil) {
        let defaults = UserDefaults.standard
        defaults.set(folder.path, forKey: Self.pendingKey)
        if let resumeWelcome { defaults.set(resumeWelcome, forKey: Self.resumeKey) }
        defaults.synchronize()
        // Nothing more is written from this run (it would go into the backup about to be replaced).
        restoring = true
        pending?.cancel()
        Self.reopen()
    }

    /// Quits and opens again (the same copy, with the same test settings when testing).
    static func reopen() {
        // (A test's language isn't saved, so it goes along.)
        let arguments = ProcessInfo.processInfo.environment["ASMO_TEST_STORE"] == nil ? [] : ["-AppleLanguages", AppLanguage.isEnglish ? "(en)" : "(zh-Hans)"]
        let passed = arguments.isEmpty ? "" : " --args " + arguments.map { "'\($0)'" }.joined(separator: " ")
        let environment = ProcessInfo.processInfo.environment.filter { $0.key.hasPrefix("ASMO_") || $0.key == "CFFIXED_USER_HOME" }
        let envFlags = environment.map { "--env '\($0.key)=\($0.value)'" }.joined(separator: " ")
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/bin/bash")
        process.arguments = ["-c", "while /bin/kill -0 \(ProcessInfo.processInfo.processIdentifier) 2>/dev/null; do /bin/sleep 0.1; done; /usr/bin/open -n \(environment["ASMO_TEST_STORE"] == nil ? "" : "-g") \(envFlags) '\(Bundle.main.bundlePath)'\(passed)"]
        try? process.run()
        NSApp.terminate(nil)
    }

    /// As 逐日 opens: a restore asked for in the last run is done now, before the window. Returns what it said.
    @discardableResult
    static func applyPendingRestore(_ container: ModelContainer) -> String? {
        let defaults = UserDefaults.standard
        guard let path = defaults.string(forKey: pendingKey) else { return nil }
        defaults.removeObject(forKey: pendingKey)
        let said: String
        do {
            let snapshot = try restore(from: URL(fileURLWithPath: path, isDirectory: true), into: container.mainContext)
            let counts = snapshot.counts
            said = String(localized: "日程恢复好了：\(counts.tasks) 条事项、\(counts.pages) 天的页面、\(counts.dates) 个日子、\(counts.routines) 个例行（\(snapshot.device) 备份的）。")
        } catch {
            said = String(localized: "日程没能恢复：") + error.localizedDescription
        }
        defaults.set(said, forKey: saidKey)
        return said
    }

    /// Puts the backup in `folder` in place of what the planner has now. What was there is saved first to
    /// ~/Library/Application Support/ASMO/backups (nothing is lost even by restoring the wrong one).
    static func restore(from folder: URL, into context: ModelContext) throws -> PlannerSnapshot {
        let data = try Data(contentsOf: folder.appendingPathComponent(PlannerSnapshot.fileName))
        let snapshot = try PlannerSnapshot.decoder().decode(PlannerSnapshot.self, from: data)
        if !isEmpty(context) {
            let stamp = ISO8601DateFormatter().string(from: .now).replacingOccurrences(of: ":", with: "-")
            let keep = AppPaths.support.appendingPathComponent("backups/before-restore-\(stamp)", isDirectory: true)
            try Self.write(Self.snapshot(context), pages: Self.pageData(context), to: keep)
        }
        try context.delete(model: TaskRecord.self)
        try context.delete(model: DayNote.self)
        try context.delete(model: ArchiveDocument.self)
        try context.delete(model: JournalArchiveEdit.self)
        try context.delete(model: ImportReceipt.self)
        try context.delete(model: ImportantDateRecord.self)
        try context.delete(model: RoutineRecord.self)
        try context.delete(model: RoutineMark.self)
        try context.delete(model: DayPage.self)
        for item in snapshot.tasks {
            let task = TaskRecord(id: item.id, title: item.title, note: item.note, schedule: nil, importKey: item.importKey, endMinute: item.endMinute)
            task.year = item.year; task.month = item.month; task.day = item.day; task.hour = item.hour; task.minute = item.minute
            task.completed = item.completed
            task.createdAt = item.createdAt
            task.pendingReminder = item.pendingReminder
            task.calendarLinked = item.calendarLinked
            task.linkedEventStart = item.linkedEventStart
            task.sourceText = item.sourceText
            task.carriedFrom = item.carriedFrom
            task.parentID = item.parentID
            task.titleStyle = item.titleStyle
            context.insert(task)
        }
        for item in snapshot.dayNotes {
            let note = DayNote(dayKey: item.dayKey, body: item.body)
            note.updatedAt = item.updatedAt
            context.insert(note)
        }
        for item in snapshot.archives {
            let archive = ArchiveDocument(digest: item.digest, title: item.title, raw: item.raw, defaultYear: item.defaultYear)
            archive.addedAt = item.addedAt
            context.insert(archive)
        }
        for item in snapshot.journalEdits {
            let edit = JournalArchiveEdit(recordKey: item.recordKey, body: item.body)
            edit.updatedAt = item.updatedAt
            context.insert(edit)
        }
        for key in snapshot.receipts { context.insert(ImportReceipt(key: key)) }
        for item in snapshot.dates {
            let date = ImportantDateRecord(title: item.title, kind: ImportantDateKind(rawValue: item.kind) ?? .birthday,
                                           rule: ImportantDateRule(month: item.month, day: item.day, year: item.year,
                                                                   system: ImportantDateSystem(rawValue: item.system) ?? .gregorian,
                                                                   timeZoneID: item.timeZoneID),
                                           original: item.original, importKey: item.importKey)
            date.id = item.id
            date.kindRaw = item.kind
            date.systemRaw = item.system
            date.timeZoneID = item.timeZoneID
            date.alternativeMonth = item.alternativeMonth
            date.alternativeDay = item.alternativeDay
            context.insert(date)
        }
        for item in snapshot.routines {
            let routine = RoutineRecord(title: item.title, weekdays: [], monthDay: item.monthDay, startMinute: item.startMinute,
                                        endMinute: item.endMinute, startDay: item.startDay, order: item.order)
            routine.id = item.id
            routine.weekdaysRaw = item.weekdays
            routine.endDay = item.endDay
            routine.createdAt = item.createdAt
            context.insert(routine)
        }
        for item in snapshot.marks {
            let mark = RoutineMark(routineID: item.routineID, dayKey: item.dayKey, skipped: item.skipped)
            mark.updatedAt = item.updatedAt
            context.insert(mark)
        }
        let pagesFolder = folder.appendingPathComponent(PlannerSnapshot.pagesFolder, isDirectory: true)
        for item in snapshot.pages {
            let data = item.hasFile ? try? Data(contentsOf: pagesFolder.appendingPathComponent(PlannerSnapshot.pageFile(item.dayKey))) : nil
            let page = DayPage(dayKey: item.dayKey, rtfd: data)
            page.pendingRaw = item.pendingRaw
            page.anchorsRaw = item.anchorsRaw
            page.updatedAt = item.updatedAt
            context.insert(page)
        }
        try context.save()
        UserDefaults.standard.set(snapshot.historyAlreadyInPages, forKey: archivesInPagesKey)
        // This Mac's own backup from before: it goes on, instead of a second one beginning next to it.
        let root = folder.deletingLastPathComponent().deletingLastPathComponent()
        if ownFolder(in: root).standardizedFileURL.path == folder.standardizedFileURL.path { claim(ownFolder(in: root)) }
        return snapshot
    }
}

/// Getting a notes repository onto this Mac: `git clone`, signing in to GitHub with what this Mac already has
/// (Keychain, SSH, the GitHub CLI) or with a token typed once (kept in the Keychain by Git, not by 逐日).
enum NotesClone {
    enum Failure: Error, Equatable {
        /// Apple's command line tools (which bring Git) aren't installed.
        case noGit
        /// The repository is private (or not there) and this Mac isn't signed in to it.
        case signIn
        /// Something is already at the place to clone into.
        case occupied
        case other(String)
    }

    /// Git can run (the command line tools are installed; /usr/bin/git without them only offers to install them).
    static var hasGit: Bool {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/xcode-select")
        process.arguments = ["-p"]
        process.standardOutput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice
        do { try process.run() } catch { return false }
        process.waitUntilExit()
        return process.terminationStatus == 0
    }

    /// Asks macOS to install the command line tools (its own window).
    static func installGit() {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/xcode-select")
        process.arguments = ["--install"]
        try? process.run()
    }

    /// The GitHub CLI, when it is installed and signed in: Git can sign in through it.
    private static var githubCLI: String? {
        for path in ["/opt/homebrew/bin/gh", "/usr/local/bin/gh"] where FileManager.default.isExecutableFile(atPath: path) {
            if run(path, ["auth", "status"]).code == 0 { return path }
        }
        return nil
    }

    /// Where a repository goes unless another place is chosen: ~/Documents/<name>.
    static func defaultPlace(for cloneURL: String) -> URL {
        FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Documents", isDirectory: true)
            .appendingPathComponent(RepoAddress.name(cloneURL), isDirectory: true)
    }

    /// Clones `cloneURL` into `place`. With a token, Git keeps it in the Keychain for github.com first, so pushing
    /// later works too. A place that is already a clone of the same repository is used as it is (pulled).
    static func clone(_ cloneURL: String, into place: URL, token: String?) async -> Result<URL, Failure> {
        await Task.detached(priority: .userInitiated) { () -> Result<URL, Failure> in
            guard hasGit else { return .failure(.noGit) }
            let files = FileManager.default
            if files.fileExists(atPath: place.path) {
                let contents = (try? files.contentsOfDirectory(atPath: place.path)) ?? []
                if contents.contains(".git") {
                    let remote = run("/usr/bin/git", ["-C", place.path, "remote", "get-url", "origin"]).output.trimmingCharacters(in: .whitespacesAndNewlines)
                    guard RepoAddress.cloneURL(remote) == RepoAddress.cloneURL(cloneURL) || remote == cloneURL else { return .failure(.occupied) }
                    _ = run("/usr/bin/git", ["-C", place.path, "pull", "--no-rebase", "--no-edit"])
                    return .success(place)
                }
                if !contents.filter({ $0 != ".DS_Store" }).isEmpty { return .failure(.occupied) }
                try? files.removeItem(at: place)
            }
            try? files.createDirectory(at: place.deletingLastPathComponent(), withIntermediateDirectories: true)
            var helper: [String] = []
            if let token = token?.trimmingCharacters(in: .whitespacesAndNewlines), !token.isEmpty,
               let host = URL(string: cloneURL)?.host {
                // Stored by Git's own Keychain helper, as `git push` would after a sign-in.
                _ = run("/usr/bin/git", ["-c", "credential.helper=osxkeychain", "credential", "approve"],
                        input: "protocol=https\nhost=\(host)\nusername=x-access-token\npassword=\(token)\n\n")
                helper = ["-c", "credential.helper=", "-c", "credential.helper=osxkeychain"]
            } else if let gh = githubCLI, cloneURL.contains("github.com") {
                helper = ["-c", "credential.helper=", "-c", "credential.helper=!\(gh) auth git-credential"]
            }
            let result = run("/usr/bin/git", helper + ["clone", cloneURL, place.path])
            guard result.code == 0 else {
                try? files.removeItem(at: place)
                let said = result.output
                if said.contains("Authentication failed") || said.contains("could not read Username") || said.contains("terminal prompts disabled")
                    || said.contains("Repository not found") || said.contains("Permission denied") || said.contains("403") {
                    return .failure(.signIn)
                }
                return .failure(.other(String(said.suffix(300))))
            }
            // Pushes later sign in the same way the clone did.
            if helper.count == 4 {
                _ = run("/usr/bin/git", ["-C", place.path, "config", "credential.helper", String(helper[3].dropFirst("credential.helper=".count))])
            }
            return .success(place)
        }.value
    }

    @discardableResult
    nonisolated private static func run(_ tool: String, _ arguments: [String], input: String? = nil) -> (code: Int32, output: String) {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: tool)
        process.arguments = arguments
        var environment = ProcessInfo.processInfo.environment
        environment["GIT_TERMINAL_PROMPT"] = "0"
        process.environment = environment
        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = pipe
        let feed = Pipe()
        process.standardInput = input == nil ? FileHandle.nullDevice : feed
        do { try process.run() } catch { return (-1, error.localizedDescription) }
        if let input {
            feed.fileHandleForWriting.write(Data(input.utf8))
            try? feed.fileHandleForWriting.close()
        }
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        return (process.terminationStatus, String(decoding: data, as: UTF8.self))
    }
}
#endif
