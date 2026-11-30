#if os(macOS)
import AppKit
import Foundation

/// Brings notes in from other apps, into 「导入/<app>」 in the notes folder, as plain Markdown that Obsidian opens
/// too: a Notion export (its zip or the unzipped folder), Apple Notes (read through Notes itself, after macOS asks
/// once), Evernote exports (.enex). Nothing in the other app is changed. Folders of Markdown (Logseq, Bear's export,
/// Typora, iA Writer) need no import: 逐日 opens them as they are.
enum NotesImporter {
    enum Source: String, CaseIterable, Sendable {
        case notion, appleNotes = "apple-notes", evernote

        var label: String {
            switch self {
            case .notion: "Notion"
            case .appleNotes: String(localized: "Apple 备忘录")
            case .evernote: String(localized: "印象笔记")
            }
        }
    }

    struct Report: Sendable {
        var folder: URL
        var notes = 0
        var attachments = 0
        /// Locked notes, or ones Notes wouldn't give.
        var skipped = 0

        var json: [String: Any] {
            ["folder": folder.path, "notes": notes, "attachments": attachments, "skipped": skipped]
        }

        var sentence: String {
            var text = String(localized: "导入了 \(notes) 篇笔记")
            if attachments > 0 { text += String(localized: "、\(attachments) 个附件") }
            if skipped > 0 { text += String(localized: "；\(skipped) 篇上了锁或读不到，没有导入") }
            return text + String(localized: "，在「\(folder.lastPathComponent)」里。")
        }
    }

    struct Failure: LocalizedError {
        let message: String
        var errorDescription: String? { message }
    }

    /// Asks for the export (Notion's zip or folder, Evernote's .enex files; nothing for Apple Notes), imports it, and
    /// says what happened. Nil when the person cancelled the choice.
    @MainActor
    static func chooseAndRun(_ source: Source, into root: URL) async -> String? {
        var paths: [URL] = []
        if source != .appleNotes {
            let panel = NSOpenPanel()
            panel.message = source == .notion ? String(localized: "选 Notion 导出的 zip（或解压后的文件夹）")
                : String(localized: "选印象笔记导出的 .enex 文件")
            panel.canChooseDirectories = source == .notion
            panel.canChooseFiles = true
            panel.allowsMultipleSelection = source == .evernote
            guard panel.runModal() == .OK else { return nil }
            paths = panel.urls
        }
        do {
            let report = try await run(source, paths: paths, into: root)
            NotesLibrary.shared.reload()
            return report.sentence
        } catch {
            return error.localizedDescription
        }
    }

    /// Runs an import off the main thread. `path`: the Notion zip or folder, or the .enex files (Apple Notes needs none).
    static func run(_ source: Source, paths: [URL], into root: URL) async throws -> Report {
        try await withCheckedThrowingContinuation { continuation in
            DispatchQueue.global(qos: .userInitiated).async {
                continuation.resume(with: Result {
                    switch source {
                    case .notion:
                        guard let path = paths.first else { throw Failure(message: String(localized: "选一个 Notion 导出的 zip 或文件夹。")) }
                        return try notion(path, into: root)
                    case .evernote:
                        guard !paths.isEmpty else { throw Failure(message: String(localized: "选一个或几个 .enex 文件。")) }
                        return try evernote(paths, into: root)
                    case .appleNotes:
                        return try appleNotes(into: root)
                    }
                })
            }
        }
    }

    // MARK: Where it goes

    /// 「导入/Notion」, or 「导入/Notion 2」 when that is taken.
    private static func destination(_ name: String, in root: URL) -> URL {
        let base = root.appendingPathComponent("导入", isDirectory: true)
        var folder = base.appendingPathComponent(name, isDirectory: true)
        var n = 2
        while FileManager.default.fileExists(atPath: folder.path) {
            folder = base.appendingPathComponent("\(name) \(n)", isDirectory: true)
            n += 1
        }
        return folder
    }

    /// Writes notes (and their attachments, in 「附件」 beside them) under `base`; two notes with one title keep apart.
    private static func write(_ notes: [ImportedNote], under base: URL, report: inout Report) throws {
        let fm = FileManager.default
        var taken = Set<String>()
        for note in notes {
            let folder = note.folder.isEmpty ? base
                : note.folder.split(separator: "/").reduce(base) { $0.appendingPathComponent(NoteImports.fileName(String($1)), isDirectory: true) }
            try fm.createDirectory(at: folder, withIntermediateDirectories: true)
            var name = note.title
            var n = 2
            while taken.contains(folder.appendingPathComponent(name).path.lowercased()) {
                name = "\(note.title) \(n)"; n += 1
            }
            taken.insert(folder.appendingPathComponent(name).path.lowercased())
            let file = folder.appendingPathComponent(name + ".md")
            try (note.markdown + "\n").write(to: file, atomically: true, encoding: .utf8)
            var dates: [FileAttributeKey: Any] = [:]
            if let created = note.created { dates[.creationDate] = created }
            if let modified = note.modified ?? note.created { dates[.modificationDate] = modified }
            if !dates.isEmpty { try? fm.setAttributes(dates, ofItemAtPath: file.path) }
            if !note.attachments.isEmpty {
                let attachments = folder.appendingPathComponent(NoteImports.attachmentsFolder, isDirectory: true)
                try fm.createDirectory(at: attachments, withIntermediateDirectories: true)
                for (name, data) in note.attachments {
                    try data.write(to: attachments.appendingPathComponent(name))
                    report.attachments += 1
                }
            }
            report.notes += 1
        }
    }

    // MARK: Notion

    private static func notion(_ path: URL, into root: URL) throws -> Report {
        let fm = FileManager.default
        var top = path
        var scratch: URL?
        defer { if let scratch { try? fm.removeItem(at: scratch) } }
        if path.pathExtension.lowercased() == "zip" {
            let unzipped = fm.temporaryDirectory.appendingPathComponent("asmo-notion-\(UUID().uuidString)", isDirectory: true)
            scratch = unzipped
            try unzip(path, to: unzipped)
            // Big workspaces come as a zip of zips (Part-1.zip, …).
            for inner in (try? fm.contentsOfDirectory(at: unzipped, includingPropertiesForKeys: nil)) ?? []
            where inner.pathExtension.lowercased() == "zip" {
                try unzip(inner, to: unzipped)
                try? fm.removeItem(at: inner)
            }
            top = unzipped
        }
        var files: [String] = []
        if let walker = fm.enumerator(at: top, includingPropertiesForKeys: [.isRegularFileKey]) {
            for case let url as URL in walker where (try? url.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile) == true {
                files.append(String(url.standardizedFileURL.path.dropFirst(top.standardizedFileURL.path.count + 1)))
            }
        }
        guard files.contains(where: { $0.lowercased().hasSuffix(".md") || $0.lowercased().hasSuffix(".csv") }) else {
            throw Failure(message: String(localized: "这不像 Notion 的导出：里面没有 Markdown 或 CSV。导出时格式选「Markdown & CSV」。"))
        }
        let base = destination("Notion", in: root)
        var report = Report(folder: base)
        for (source, target) in NotionImport.plan(files) {
            let from = top.appendingPathComponent(source)
            let to = base.appendingPathComponent(target)
            try fm.createDirectory(at: to.deletingLastPathComponent(), withIntermediateDirectories: true)
            let lower = source.lowercased()
            if lower.hasSuffix(".md") {
                let text = (try? String(contentsOf: from, encoding: .utf8)) ?? ""
                try NotionImport.rewrite(text).write(to: to, atomically: true, encoding: .utf8)
                report.notes += 1
            } else if lower.hasSuffix(".csv") {
                let text = (try? String(contentsOf: from, encoding: .utf8)) ?? ""
                try NotionImport.table(csv: text, title: (target as NSString).lastPathComponent.replacingOccurrences(of: ".md", with: ""))
                    .write(to: to, atomically: true, encoding: .utf8)
                report.notes += 1
            } else {
                try? fm.removeItem(at: to)
                try fm.copyItem(at: from, to: to)
                report.attachments += 1
            }
        }
        return report
    }

    private static func unzip(_ zip: URL, to folder: URL) throws {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/ditto")
        process.arguments = ["-x", "-k", zip.path, folder.path]
        process.standardOutput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice
        try process.run()
        process.waitUntilExit()
        guard process.terminationStatus == 0 else { throw Failure(message: String(localized: "解不开这个 zip。")) }
    }

    // MARK: Evernote

    private static func evernote(_ files: [URL], into root: URL) throws -> Report {
        let base = destination(String(localized: "印象笔记"), in: root)
        var report = Report(folder: base)
        for file in files {
            let data = try Data(contentsOf: file)
            // Each export is a notebook: its notes go in a folder of its name.
            let notes = try NoteImports.evernote(data, folder: files.count > 1 ? file.deletingPathExtension().lastPathComponent : "")
            try write(notes, under: base, report: &report)
        }
        return report
    }

    // MARK: Apple Notes

    /// Every note in every folder, as Notes gives it (asks once for permission to read Notes). Locked notes and the
    /// recently deleted are left out.
    private static let notesScript = #"""
    const Notes = Application('Notes');
    const out = [];
    const accounts = Notes.accounts();
    for (const account of accounts) {
      for (const folder of account.folders()) {
        let name = '';
        try { name = folder.name(); } catch (e) { continue; }
        if (/recently deleted|最近删除/i.test(name)) continue;
        let path = name;
        try {
          let parent = folder.container();
          while (parent && parent.class() === 'folder') { path = parent.name() + '/' + path; parent = parent.container(); }
        } catch (e) {}
        if (accounts.length > 1) path = account.name() + '/' + path;
        let names = [], bodies = [], created = [], modified = [], locked = [];
        try {
          names = folder.notes.name(); created = folder.notes.creationDate(); modified = folder.notes.modificationDate();
          locked = folder.notes.passwordProtected();
        } catch (e) { continue; }
        for (let i = 0; i < names.length; i++) {
          if (locked[i]) { out.push({ locked: true }); continue; }
          let body = '';
          try { body = folder.notes[i].body(); } catch (e) { out.push({ locked: true }); continue; }
          out.push({ folder: path, name: names[i], body: body,
                     created: created[i] ? created[i].toISOString() : null, modified: modified[i] ? modified[i].toISOString() : null });
        }
      }
    }
    JSON.stringify(out);
    """#

    private static func appleNotes(into root: URL) throws -> Report {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/osascript")
        process.arguments = ["-l", "JavaScript", "-e", notesScript]
        let output = Pipe(), errors = Pipe()
        process.standardOutput = output
        process.standardError = errors
        try process.run()
        let data = output.fileHandleForReading.readDataToEndOfFile()
        let said = errors.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        guard process.terminationStatus == 0 else {
            let reason = String(decoding: said, as: UTF8.self)
            if reason.contains("-1743") || reason.lowercased().contains("not authorized") {
                throw Failure(message: String(localized: "macOS 没允许逐日读取「备忘录」。到 系统设置 › 隐私与安全性 › 自动化 里打开 逐日 › 备忘录，再试一次。"))
            }
            throw Failure(message: String(localized: "没能从「备忘录」读到笔记：\(reason.prefix(200))"))
        }
        guard let rows = (try? JSONSerialization.jsonObject(with: data)) as? [[String: Any]] else {
            throw Failure(message: String(localized: "「备忘录」给的内容读不懂。"))
        }
        let base = destination(String(localized: "Apple 备忘录"), in: root)
        var report = Report(folder: base)
        let iso = ISO8601DateFormatter()
        iso.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        var notes: [ImportedNote] = []
        for row in rows {
            if row["locked"] as? Bool == true { report.skipped += 1; continue }
            notes.append(NoteImports.appleNote(folder: row["folder"] as? String ?? "", name: row["name"] as? String ?? "",
                                               body: row["body"] as? String ?? "",
                                               created: (row["created"] as? String).flatMap(iso.date),
                                               modified: (row["modified"] as? String).flatMap(iso.date)))
        }
        guard !notes.isEmpty || report.skipped > 0 else { throw Failure(message: String(localized: "「备忘录」里没有笔记。")) }
        try write(notes, under: base, report: &report)
        return report
    }
}
#endif
