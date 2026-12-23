import Foundation

/// The Agents tab without Rosetta: 逐日 reads Claude Code's and Codex's own session files on this Mac (the last
/// part of each, the few sessions of the last days) and tells who is at work, what the person last said there and
/// which app it runs in. Hand-offs and memory review need Rosetta; sessions don't.
enum LocalSessions {
    /// A session whose file changed this recently is at work.
    static let workingWithin: TimeInterval = 150
    /// Older than this, a session isn't listed.
    static let days: Double = 7

    /// One Claude Code transcript (JSON lines; the last ones are enough). Headless runs (`claude -p`, the SDK) are not
    /// sessions anyone goes back to, and are left out.
    static func claude(lines: [String], id: String, modified: Date, now: Date = .now) -> AgentSession? {
        var cwd = "", app = "", said = "", title = ""
        for line in lines {
            guard let object = json(line) else { continue }
            if let value = object["cwd"] as? String, !value.isEmpty { cwd = value }
            if let value = object["entrypoint"] as? String, !value.isEmpty { app = value }
            if object["type"] as? String == "summary", let value = object["summary"] as? String { title = value }
            if object["type"] as? String == "custom-title", let value = object["customTitle"] as? String { title = value }
            guard object["type"] as? String == "user", object["isSidechain"] as? Bool != true, object["isMeta"] as? Bool != true,
                  let message = object["message"] as? [String: Any] else { continue }
            if let text = userText(message["content"]) { said = text }
        }
        if app.hasPrefix("sdk") { return nil }
        guard !cwd.isEmpty || !said.isEmpty else { return nil }
        let place: String
        switch app {
        case "claude-desktop": place = "claude-desktop"
        case "claude-vscode": place = "claude-vscode"
        case "": place = ""
        default: place = "cli"
        }
        return AgentSession(client: "claude", id: id, cwd: cwd, project: project(cwd), title: title,
                            state: state(modified, now: now), lastActive: modified, doing: shorten(said), app: place)
    }

    /// One Codex rollout: its first line says where it runs; the last ones what was said. `codex exec` runs are left out.
    static func codex(first: String, lines: [String], id: String, modified: Date, now: Date = .now) -> AgentSession? {
        guard let meta = json(first), meta["type"] as? String == "session_meta",
              let payload = meta["payload"] as? [String: Any] else { return nil }
        let originator = (payload["originator"] as? String ?? "").lowercased()
        if originator.contains("exec") { return nil }
        let cwd = payload["cwd"] as? String ?? ""
        var said = ""
        for line in lines {
            guard let object = json(line), object["type"] as? String == "event_msg",
                  let event = object["payload"] as? [String: Any], event["type"] as? String == "user_message",
                  let text = event["message"] as? String else { continue }
            if let kept = plain(text) { said = kept }
        }
        let app = originator.contains("desktop") ? "codex-desktop" : "codex-cli"
        return AgentSession(client: "codex", id: payload["id"] as? String ?? id, cwd: cwd, project: project(cwd),
                            state: state(modified, now: now), lastActive: modified, doing: shorten(said), app: app)
    }

    /// What the person typed in one Claude Code line, if it is such a line.
    static func claudeSaid(_ line: String) -> String? {
        guard line.contains("\"type\":\"user\""), let object = json(line), object["type"] as? String == "user",
              object["isSidechain"] as? Bool != true, object["isMeta"] as? Bool != true,
              let message = object["message"] as? [String: Any] else { return nil }
        return userText(message["content"])
    }

    /// What the person typed in one Codex line, if it is such a line.
    static func codexSaid(_ line: String) -> String? {
        guard line.contains("user_message"), let object = json(line), object["type"] as? String == "event_msg",
              let event = object["payload"] as? [String: Any], event["type"] as? String == "user_message",
              let text = event["message"] as? String else { return nil }
        return plain(text)
    }

    // MARK: Pieces

    static func state(_ modified: Date, now: Date) -> AgentSession.State {
        now.timeIntervalSince(modified) < workingWithin ? .working : .idle
    }

    static func project(_ cwd: String) -> String { cwd.isEmpty ? "" : (cwd as NSString).lastPathComponent }

    static func json(_ line: String) -> [String: Any]? {
        guard line.hasPrefix("{"), let data = line.data(using: .utf8) else { return nil }
        return (try? JSONSerialization.jsonObject(with: data)) as? [String: Any]
    }

    /// What the person typed: a string, or the text parts of a list (tool results and attachments aren't).
    static func userText(_ content: Any?) -> String? {
        if let text = content as? String { return plain(text) }
        guard let parts = content as? [[String: Any]] else { return nil }
        let texts = parts.filter { $0["type"] as? String == "text" }.compactMap { $0["text"] as? String }
        guard !texts.isEmpty else { return nil }
        return plain(texts.joined(separator: " "))
    }

    /// Text the app adds itself (command echoes, reminders, caveats) isn't what the person said.
    static func plain(_ text: String) -> String? {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty || trimmed.hasPrefix("<") || trimmed.hasPrefix("Caveat:") || trimmed.hasPrefix("[Request interrupted")
            || trimmed.hasPrefix("This session is being continued from a previous conversation") {
            return nil
        }
        return trimmed
    }

    static func shorten(_ text: String, to limit: Int = 60) -> String {
        let one = text.replacingOccurrences(of: "\n", with: " ")
        return one.count > limit ? String(one.prefix(limit)) + "…" : one
    }
}

/// Reads the session files on this Mac into the Agents tab's JSON (the same shape `rosetta sessions --json` prints).
/// Only the newest files of the last days, and only their first line and last part are read.
enum LocalSessionsScanner {
    static let tailBytes = 256 * 1024
    static let limit = 40

    /// Whether an agent has worked on this Mac lately. A folder left behind by one that was tried once doesn't count.
    static func anyRecent(home: String, now: Date = .now) -> Bool {
        let since = now.addingTimeInterval(-LocalSessions.days * 86_400)
        for root in ["/.claude/projects", "/.codex/sessions"] {
            guard let files = FileManager.default.enumerator(at: URL(fileURLWithPath: home + root), includingPropertiesForKeys: [.contentModificationDateKey],
                                                             options: [.skipsHiddenFiles]) else { continue }
            for case let file as URL in files where file.pathExtension == "jsonl" {
                if let modified = try? file.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate, modified >= since { return true }
            }
        }
        return false
    }

    static func board(home: String, now: Date = .now) throws -> Data {
        let fm = FileManager.default
        let since = now.addingTimeInterval(-LocalSessions.days * 86_400)
        var found: [(url: URL, modified: Date, client: String)] = []
        func add(_ folder: URL, client: String, depth: Int) {
            guard let items = try? fm.contentsOfDirectory(at: folder, includingPropertiesForKeys: [.contentModificationDateKey, .isDirectoryKey],
                                                          options: [.skipsHiddenFiles]) else { return }
            for item in items {
                let values = try? item.resourceValues(forKeys: [.contentModificationDateKey, .isDirectoryKey])
                if values?.isDirectory == true {
                    // A folder's own date changes only when a file is added, not when a transcript in it grows.
                    if depth > 0 { add(item, client: client, depth: depth - 1) }
                } else if item.pathExtension == "jsonl", let modified = values?.contentModificationDate, modified >= since {
                    found.append((item, modified, client))
                }
            }
        }
        // ~/.claude/projects/<folder>/<session>.jsonl (subagents' files are in deeper folders and stay out);
        // ~/.codex/sessions/YYYY/MM/DD/rollout-….jsonl.
        add(URL(fileURLWithPath: home + "/.claude/projects"), client: "claude", depth: 1)
        add(URL(fileURLWithPath: home + "/.codex/sessions"), client: "codex", depth: 3)
        found.sort { $0.modified > $1.modified }

        var sessions: [[String: Any]] = []
        let local = DateFormatter()
        local.locale = Locale(identifier: "en_US_POSIX")
        local.dateFormat = "yyyy-MM-dd'T'HH:mm:ss"
        for file in found {
            guard sessions.count < limit else { break }
            let id = file.url.deletingPathExtension().lastPathComponent
            var session: AgentSession?
            if let known = cache.get(file.url.path, file.modified) {
                session = known
            } else {
                if file.client == "claude" {
                    session = LocalSessions.claude(lines: tail(file.url, until: LocalSessions.claudeSaid), id: id,
                                                   modified: file.modified, now: now)
                } else {
                    session = LocalSessions.codex(first: firstLine(file.url), lines: tail(file.url, until: LocalSessions.codexSaid), id: id,
                                                  modified: file.modified, now: now)
                }
                cache.put(file.url.path, file.modified, session)
            }
            guard var session else { continue }
            // Working or not is a matter of when, not of what was read.
            session.state = LocalSessions.state(file.modified, now: now)
            sessions.append(["client": session.client, "id": session.id, "cwd": session.cwd, "project": session.project,
                             "title": session.title, "state": session.state.rawValue,
                             "last_active": local.string(from: session.lastActive ?? file.modified),
                             "doing": session.doing, "app": session.app])
        }
        return try JSONSerialization.data(withJSONObject: ["generated": local.string(from: now), "days": LocalSessions.days,
                                                           "sessions": sessions])
    }

    /// Lines longer than this (a pasted picture, a long tool output) are skipped, never parsed.
    static let longLine = 300 * 1024
    /// How far back to look for the person's last message.
    static let reach: UInt64 = 8 << 20

    /// The file's last whole lines, read backwards a part at a time until one is something the person typed
    /// (`until` finds what they said in it), or `reach` is read. Long lines are left out.
    static func tail(_ url: URL, until: (String) -> String?) -> [String] {
        guard let handle = try? FileHandle(forReadingFrom: url) else { return [] }
        defer { try? handle.close() }
        let size = (try? handle.seekToEnd()) ?? 0
        var end = size
        var carry = Data()  // the start of a line cut at the last part's beginning
        var lines: [String] = []
        while end > 0 && size - end < reach {
            let start = end > UInt64(tailBytes) ? end - UInt64(tailBytes) : 0
            try? handle.seek(toOffset: start)
            var chunk = (try? handle.read(upToCount: Int(end - start))) ?? Data()
            chunk.append(carry)
            var parts = chunk.split(separator: 0x0A, omittingEmptySubsequences: false)
            carry = start > 0 ? Data(parts.removeFirst()) : Data()
            if carry.count > longLine { carry = Data() }  // part of a long line: never needed
            var found = false
            for part in parts.reversed() where !part.isEmpty && part.count <= longLine {
                let line = String(decoding: part, as: UTF8.self)
                lines.insert(line, at: 0)
                if !found, until(line) != nil { found = true }
            }
            if found { break }
            end = start
        }
        return lines
    }

    /// Sessions already read, by file: read again only when the file changed.
    private static let cache = Cache()

    private final class Cache: @unchecked Sendable {
        private let lock = NSLock()
        private var stored: [String: (Date, AgentSession?)] = [:]
        func get(_ path: String, _ modified: Date) -> AgentSession?? {
            lock.withLock { stored[path].flatMap { $0.0 == modified ? .some($0.1) : nil } }
        }
        func put(_ path: String, _ modified: Date, _ session: AgentSession?) {
            lock.withLock { stored[path] = (modified, session) }
        }
    }

    static func firstLine(_ url: URL) -> String {
        guard let handle = try? FileHandle(forReadingFrom: url) else { return "" }
        defer { try? handle.close() }
        var data = Data()
        while data.count < 4 << 20, let chunk = try? handle.read(upToCount: 64 * 1024), !chunk.isEmpty {
            if let newline = chunk.firstIndex(of: 0x0A) { data += chunk[chunk.startIndex..<newline]; break }
            data += chunk
        }
        return String(decoding: data, as: UTF8.self)
    }
}
