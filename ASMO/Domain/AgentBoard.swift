import Foundation

// The 「Agents」 view: what every coding-agent session on this Mac is doing, what it left unfinished, and what waits
// for the person. 逐日 doesn't read any agent's files itself. Something else (Rosetta's `rosetta sessions --json`, or
// any command or file that prints the same shape) describes the sessions, and 逐日 only shows them. The contract is
// written down in docs/agents-board.md.

/// One reading of the sessions, as the source printed it. Every field but `sessions` may be missing.
struct AgentBoard: Decodable, Equatable, Sendable {
    var generated: Date?
    /// How far back the sessions go, in days.
    var days: Double?
    var sessions: [AgentSession] = []
    /// Clients the source couldn't read this time ("cursor": "…"), shown as one quiet line.
    var errors: [String: String] = [:]
    /// The start of the title of the planner task whose subtasks are hand-offs ("待你处理" by default).
    var handoffTask: String?

    enum CodingKeys: String, CodingKey { case generated, days, sessions, errors, handoffTask = "handoff_task" }

    init(generated: Date? = nil, days: Double? = nil, sessions: [AgentSession] = [], errors: [String: String] = [:],
         handoffTask: String? = nil) {
        self.generated = generated
        self.days = days
        self.sessions = sessions
        self.errors = errors
        self.handoffTask = handoffTask
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        generated = (try? c.decodeIfPresent(String.self, forKey: .generated)).flatMap { $0.flatMap(AgentBoard.date) }
        days = try? c.decodeIfPresent(Double.self, forKey: .days)
        // One malformed session is skipped, not the whole board.
        sessions = ((try? c.decodeIfPresent([Lenient<AgentSession>].self, forKey: .sessions)) ?? nil)?.compactMap(\.value) ?? []
        errors = (try? c.decodeIfPresent([String: String].self, forKey: .errors)) ?? nil ?? [:]
        handoffTask = (try? c.decodeIfPresent(String.self, forKey: .handoffTask)) ?? nil
    }

    static func decode(_ data: Data) throws -> AgentBoard {
        try JSONDecoder().decode(AgentBoard.self, from: data)
    }

    /// "2026-11-28T21:13:26" (local time, as Rosetta writes it) or a full ISO 8601 date with a zone.
    static func date(_ text: String) -> Date? {
        if let zoned = try? Date(text, strategy: .iso8601) { return zoned }
        let local = DateFormatter()
        local.locale = Locale(identifier: "en_US_POSIX")
        local.timeZone = .current
        for format in ["yyyy-MM-dd'T'HH:mm:ss", "yyyy-MM-dd'T'HH:mm:ss.SSS", "yyyy-MM-dd'T'HH:mm"] {
            local.dateFormat = format
            if let date = local.date(from: text) { return date }
        }
        return nil
    }
}

/// Decodes a value or nothing, so one bad element doesn't lose the array around it.
private struct Lenient<Value: Decodable>: Decodable {
    let value: Value?
    init(from decoder: Decoder) throws { value = try? Value(from: decoder) }
}

/// One agent session (a Claude Code, Codex, Cursor, Antigravity or Gemini conversation).
struct AgentSession: Decodable, Equatable, Identifiable, Sendable {
    enum State: String, Sendable { case working, idle, ended }

    /// A step of the session's plan.
    struct Step: Decodable, Equatable, Sendable {
        var text: String
        /// "pending", "in_progress" or "completed".
        var status: String
        var isDone: Bool { status == "completed" }
        var isOpen: Bool { status == "pending" || status == "in_progress" }
    }

    /// "claude", "codex", "cursor", "antigravity", "gemini", or another client's own name.
    var client: String
    var id: String
    /// The folder the session works in.
    var cwd: String = ""
    var project: String = ""
    var title: String = ""
    var state: State = .idle
    var lastActive: Date?
    var todos: [Step] = []
    /// Plan steps still open when the session stopped.
    var open: [String] = []
    /// Steps a later plan silently left out ("换计划时没再提").
    var replaced: [String] = []
    /// Stopped with steps open or replaced.
    var dropped = false
    /// Non-empty when the session ended its turn waiting for the person ("在等你回复").
    var waiting: String = ""
    var interrupted = false
    /// Open steps that look like the person's to do (log in, approve, restart…).
    var needsYou: [String] = []
    /// The source's own command to continue the session, when it knows one better than `resumeCommand`.
    var resume: String?
    /// The session's live process, when the source knows it (used to bring its terminal tab or app forward).
    var pid: Int32?

    enum CodingKeys: String, CodingKey {
        case client, id, cwd, project, title, state, todos, open, replaced, dropped, waiting, interrupted, resume, pid
        case lastActive = "last_active", needsYou = "needs_you"
    }

    init(client: String, id: String, cwd: String = "", project: String = "", title: String = "", state: State = .idle,
         lastActive: Date? = nil, todos: [Step] = [], open: [String] = [], replaced: [String] = [], dropped: Bool = false,
         waiting: String = "", interrupted: Bool = false, needsYou: [String] = [], resume: String? = nil, pid: Int32? = nil) {
        self.client = client
        self.id = id
        self.cwd = cwd
        self.project = project
        self.title = title
        self.state = state
        self.lastActive = lastActive
        self.todos = todos
        self.open = open
        self.replaced = replaced
        self.dropped = dropped
        self.waiting = waiting
        self.interrupted = interrupted
        self.needsYou = needsYou
        self.resume = resume
        self.pid = pid
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        func text(_ key: CodingKeys) -> String { ((try? c.decodeIfPresent(String.self, forKey: key)) ?? nil) ?? "" }
        func list(_ key: CodingKeys) -> [String] { ((try? c.decodeIfPresent([String].self, forKey: key)) ?? nil) ?? [] }
        func flag(_ key: CodingKeys) -> Bool { ((try? c.decodeIfPresent(Bool.self, forKey: key)) ?? nil) ?? false }
        client = text(.client)
        id = text(.id)
        guard !id.isEmpty else {
            throw DecodingError.dataCorruptedError(forKey: .id, in: c, debugDescription: "A session needs an id.")
        }
        cwd = text(.cwd)
        project = text(.project)
        title = text(.title)
        state = State(rawValue: text(.state)) ?? .idle
        lastActive = AgentBoard.date(text(.lastActive))
        todos = ((try? c.decodeIfPresent([Lenient<Step>].self, forKey: .todos)) ?? nil)?.compactMap(\.value) ?? []
        open = list(.open)
        replaced = list(.replaced)
        dropped = flag(.dropped)
        waiting = text(.waiting)
        interrupted = flag(.interrupted)
        needsYou = list(.needsYou)
        resume = text(.resume).isEmpty ? nil : text(.resume)
        pid = ((try? c.decodeIfPresent(Int32.self, forKey: .pid)) ?? nil).flatMap { $0 > 0 ? $0 : nil }
    }

    /// The name shown for the client.
    var clientName: String {
        switch client.lowercased() {
        case "claude": "Claude"
        case "codex": "Codex"
        case "cursor": "Cursor"
        case "antigravity": "Antigravity"
        case "gemini": "Gemini"
        default: client.isEmpty ? "agent" : client
        }
    }

    /// A Terminal command that continues this session where it was, for the clients that have one. Only ever copied,
    /// never run by 逐日.
    var resumeCommand: String? {
        if let resume { return resume }
        // Ids are the clients' own UUID-like keys; anything else isn't put into a command.
        guard !id.isEmpty, id.allSatisfy({ $0.isASCII && ($0.isLetter || $0.isNumber || $0 == "-" || $0 == "_") }) else { return nil }
        let command: String
        switch client.lowercased() {
        case "claude": command = "claude --resume \(id)"
        case "codex": command = "codex resume \(id)"
        case "cursor": command = "cursor-agent --resume \(id)"
        case "gemini": command = "gemini --resume \(id)"
        default: return nil
        }
        return cwd.isEmpty ? command : "cd \(Self.quoted(cwd)) && \(command)"
    }

    static func quoted(_ path: String) -> String {
        "'" + path.replacingOccurrences(of: "'", with: "'\\''") + "'"
    }
}

/// A hand-off: something only the person can do, kept as a subtask in the planner (`rosetta handoff` puts them under
/// the day's 「待你处理」 task). Ticking it checks the subtask; ticking again unchecks it.
struct AgentHandoff: Equatable, Identifiable, Sendable {
    var id: UUID
    var title: String
    var note: String
    var done = false

    /// The project it belongs to: `rosetta handoff --project P` writes "P · how" as the note. Only a name the board
    /// knows counts, so a note that merely has a dot in it isn't taken for a project.
    func project(among names: [String]) -> String? {
        let head = note.components(separatedBy: " · ").first?.trimmingCharacters(in: .whitespaces) ?? ""
        guard !head.isEmpty else { return nil }
        return names.first { $0.caseInsensitiveCompare(head) == .orderedSame }
    }
}

extension AgentHandoff {
    /// What a planner item looks like to the hand-off rules.
    struct Item: Equatable, Sendable {
        var id: UUID
        var parent: UUID?
        var title: String
        var note = ""
        var done = false
        var day: PlanDate?
        var created = Date.distantPast
    }

    /// The default start of the hand-off task's title (what `rosetta handoff` writes).
    static let defaultTask = "待你处理"

    private static func isTask(_ item: Item, prefix: String) -> Bool {
        item.parent == nil && item.title.hasPrefix(prefix) && item.day?.day != nil
    }

    /// The open hand-off task new hand-offs go under: a top-level item, not done, whose title starts with `prefix`, on
    /// today or carried from before (the latest such day). Nil when there is none.
    static func task(in items: [Item], prefix: String, today: PlanDate) -> Item? {
        items.filter { isTask($0, prefix: prefix) && !$0.done && $0.day!.dayOnly <= today.dayOnly }
            .max { ($0.day!.dayOnly, $0.created) < ($1.day!.dayOnly, $1.created) }
    }

    /// The hand-offs to show today, in the order they were added: every subtask of an open hand-off task, and of
    /// today's (checked ones stay in place for the day, so a tick can be seen and taken back).
    static func today(in items: [Item], prefix: String, today: PlanDate) -> [AgentHandoff] {
        let tasks = Set(items.filter { item in
            guard isTask(item, prefix: prefix) else { return false }
            let day = item.day!.dayOnly
            return day == today.dayOnly || (!item.done && day <= today.dayOnly)
        }.map(\.id))
        return items.filter { $0.parent.map(tasks.contains) ?? false }.sorted { $0.created < $1.created }
            .map { AgentHandoff(id: $0.id, title: $0.title, note: $0.note, done: $0.done) }
    }
}

/// What the view shows, worked out from a reading, today's hand-offs and what the person said they no longer need:
/// one list by project, each with its hand-offs and its sessions, and each session with its plan.
struct AgentBoardSummary: Equatable, Sendable {
    /// One thing a session left unfinished.
    struct Leftover: Equatable, Identifiable, Sendable {
        var id: String { AgentBoardSummary.key(session: session, text: text) }
        var session: String
        var text: String
        /// Left out by a later plan rather than still open.
        var replaced: Bool
        /// Looks like the person's to do.
        var forYou: Bool
    }

    struct Entry: Equatable, Identifiable, Sendable {
        var id: String { session.id }
        var session: AgentSession
        /// Ended its turn on a question to the person.
        var asking: Bool
        /// What it left unfinished (open steps of a stopped session, steps a later plan dropped), minus dismissed.
        var leftovers: [Leftover]
    }

    struct Project: Equatable, Identifiable, Sendable {
        var id: String { name }
        /// The project's name, or nil for the hand-offs no project claims (shown as 其他).
        var name: String
        var isOther = false
        var handoffs: [AgentHandoff] = []
        var entries: [Entry] = []

        var working: Int { entries.filter { $0.session.state == .working }.count }
        /// Hand-offs not yet done and sessions asking.
        var waiting: Int { handoffs.filter { !$0.done }.count + entries.filter(\.asking).count }
        var unfinished: Int { entries.filter { !$0.leftovers.isEmpty }.count }
    }

    var projects: [Project]

    var workingCount: Int { projects.reduce(0) { $0 + $1.working } }
    var waitingCount: Int { projects.reduce(0) { $0 + $1.waiting } }
    var unfinishedCount: Int { projects.reduce(0) { $0 + $1.unfinished } }
    var isEmpty: Bool { projects.isEmpty }

    /// The key a dismissed leftover is remembered by.
    static func key(session: String, text: String) -> String { session + "\n" + text }

    /// The key a question a session asked is remembered by when the person says it's not needed (asked again
    /// later, it shows again).
    static func askKey(_ session: AgentSession) -> String {
        "ask\n" + session.id + "\n" + (session.lastActive.map { String(Int($0.timeIntervalSince1970)) } ?? "")
    }

    static func projectName(_ session: AgentSession) -> String {
        session.project.isEmpty ? (session.cwd as NSString).lastPathComponent : session.project
    }

    init(board: AgentBoard, handoffs: [AgentHandoff], dismissed: Set<String> = [], other: String = "其他") {
        let rank: [AgentSession.State: Int] = [.working: 0, .idle: 1, .ended: 2]
        var order: [String] = []
        var byName: [String: Project] = [:]
        for session in board.sessions.sorted(by: { ($0.lastActive ?? .distantPast) > ($1.lastActive ?? .distantPast) }) {
            let name = Self.projectName(session)
            if byName[name] == nil { order.append(name); byName[name] = Project(name: name) }
            let asking = !session.waiting.isEmpty && session.state != .working && !dismissed.contains(Self.askKey(session))
            var leftovers: [Leftover] = []
            if session.dropped, session.state != .working {
                var seen = Set<String>()
                let open = session.open.map { Leftover(session: session.id, text: $0, replaced: false, forYou: session.needsYou.contains($0)) }
                let replaced = session.replaced.map { Leftover(session: session.id, text: $0, replaced: true, forYou: false) }
                leftovers = (open + replaced).filter { !dismissed.contains($0.id) && seen.insert($0.id).inserted }
            }
            byName[name]!.entries.append(Entry(session: session, asking: asking, leftovers: leftovers))
        }
        var others: [AgentHandoff] = []
        for handoff in handoffs {
            if let name = handoff.project(among: order) { byName[name]!.handoffs.append(handoff) } else { others.append(handoff) }
        }
        var projects = order.map { name -> Project in
            var project = byName[name]!
            // Within a project: asking first, then working, then the latest.
            project.entries.sort {
                ($0.asking ? 0 : 1, rank[$0.session.state] ?? 3, -($0.session.lastActive?.timeIntervalSince1970 ?? 0))
                    < ($1.asking ? 0 : 1, rank[$1.session.state] ?? 3, -($1.session.lastActive?.timeIntervalSince1970 ?? 0))
            }
            return project
        }
        if !others.isEmpty { projects.append(Project(name: other, isOther: true, handoffs: others)) }
        // What waits for the person first, then what is at work, then what was left unfinished; else latest first.
        let position = Dictionary(uniqueKeysWithValues: projects.enumerated().map { ($1.id, $0) })
        self.projects = projects.sorted {
            ($0.waiting > 0 ? 0 : 1, $0.working > 0 ? 0 : 1, $0.unfinished > 0 ? 0 : 1, position[$0.id]!)
                < ($1.waiting > 0 ? 0 : 1, $1.working > 0 ? 0 : 1, $1.unfinished > 0 ? 0 : 1, position[$1.id]!)
        }
    }
}

#if os(macOS)
/// Where a click on a session's 「打开」 takes the person: the terminal tab it runs in, the app it runs in, a new
/// terminal window that resumes it, or its folder. Worked out here; done by AgentJumper. Only on a click.
enum AgentJump: Equatable, Sendable {
    enum Terminal: Equatable, Sendable { case terminal, iTerm }

    /// The live session's tab, found by its terminal device ("/dev/ttys012").
    case tab(Terminal, tty: String)
    /// The app the live session runs in (the Claude app, VS Code, Cursor…), brought forward.
    case app(pid: Int32)
    /// No live process: a new terminal window in its folder, continuing it.
    case resume(Terminal, command: String)
    case folder(String)
    case nothing

    static let terminalID = "com.apple.Terminal"
    static let iTermID = "com.googlecode.iterm2"

    /// `host`: the app the session's live process runs under; `tty`: its terminal device.
    static func plan(_ session: AgentSession, host: (bundleID: String, pid: Int32)?, tty: String?, iTermRunning: Bool) -> AgentJump {
        if let host {
            if let tty, host.bundleID == terminalID { return .tab(.terminal, tty: tty) }
            if let tty, host.bundleID == iTermID { return .tab(.iTerm, tty: tty) }
            return .app(pid: host.pid)
        }
        if let command = session.resumeCommand { return .resume(iTermRunning ? .iTerm : .terminal, command: command) }
        if !session.cwd.isEmpty { return .folder(session.cwd) }
        return .nothing
    }

    /// The AppleScript that does it, for the terminal cases.
    var script: String? {
        switch self {
        case .tab(.terminal, let tty):
            return """
            tell application "Terminal"
                repeat with w in windows
                    repeat with t in tabs of w
                        if tty of t is "\(Self.escaped(tty))" then
                            set selected of t to true
                            set index of w to 1
                        end if
                    end repeat
                end repeat
                activate
            end tell
            """
        case .tab(.iTerm, let tty):
            return """
            tell application id "\(Self.iTermID)"
                repeat with w in windows
                    repeat with t in tabs of w
                        repeat with s in sessions of t
                            if tty of s is "\(Self.escaped(tty))" then
                                select w
                                tell t to select
                                tell s to select
                            end if
                        end repeat
                    end repeat
                end repeat
                activate
            end tell
            """
        case .resume(.terminal, let command):
            return """
            tell application "Terminal"
                do script "\(Self.escaped(command))"
                activate
            end tell
            """
        case .resume(.iTerm, let command):
            return """
            tell application id "\(Self.iTermID)"
                set w to (create window with default profile)
                tell current session of w to write text "\(Self.escaped(command))"
                activate
            end tell
            """
        default:
            return nil
        }
    }

    /// Inside an AppleScript string literal.
    static func escaped(_ text: String) -> String {
        text.replacingOccurrences(of: "\\", with: "\\\\").replacingOccurrences(of: "\"", with: "\\\"")
            .replacingOccurrences(of: "\n", with: " ")
    }
}

#endif

#if os(macOS)
/// Where the sessions come from: a command that prints the board as JSON, or a JSON file something keeps written.
struct AgentBoardSource: Equatable, Sendable {
    enum Kind: Equatable, Sendable {
        case file(String)
        /// A program and its arguments, run directly.
        case program(String, [String])
        /// A command line the person wrote in Settings, run by /bin/sh.
        case shell(String)
    }

    var kind: Kind

    /// The setting's name; "off" hides the view even when Rosetta is installed.
    static let settingKey = "agentsSource"

    /// The source to use: ASMO_AGENTS_SOURCE (tests, screenshots), else the setting, else `rosetta sessions --json`
    /// when Rosetta is installed. Nil: nothing describes the sessions, and the view isn't offered.
    static func resolve(setting: String?, environment: [String: String], home: String,
                        isExecutable: (String) -> Bool = { FileManager.default.isExecutableFile(atPath: $0) }) -> AgentBoardSource? {
        for written in [environment["ASMO_AGENTS_SOURCE"], setting] {
            let text = (written ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            if text.isEmpty { continue }
            if text.lowercased() == "off" { return nil }
            let expanded = text.hasPrefix("~/") ? home + text.dropFirst(1) : text
            if expanded.hasPrefix("/"), expanded.lowercased().hasSuffix(".json"), !expanded.contains(" ") { return .init(kind: .file(expanded)) }
            return .init(kind: .shell(text))
        }
        for place in ["\(home)/.local/bin/rosetta", "\(home)/.rosetta/bin/rosetta", "/opt/homebrew/bin/rosetta", "/usr/local/bin/rosetta"]
        where isExecutable(place) {
            return .init(kind: .program(place, ["sessions", "--json"]))
        }
        return nil
    }

    struct Failure: LocalizedError, Equatable {
        let message: String
        var errorDescription: String? { message }
    }

    /// What the source says now. Runs on a plain thread with a time limit, never on the caller's.
    func read(home: String, timeout: TimeInterval = 20) async throws -> Data {
        let kind = kind
        return try await withCheckedThrowingContinuation { continuation in
            DispatchQueue.global(qos: .utility).async {
                continuation.resume(with: Result { try Self.readNow(kind, home: home, timeout: timeout) })
            }
        }
    }

    /// Output past this is not a board.
    static let limit = 16 << 20

    private static func readNow(_ kind: Kind, home: String, timeout: TimeInterval) throws -> Data {
        let process = Process()
        switch kind {
        case .file(let path):
            guard let data = FileManager.default.contents(atPath: path) else { throw Failure(message: "can't read \(path)") }
            return data
        case .program(let path, let arguments):
            process.executableURL = URL(fileURLWithPath: path)
            process.arguments = arguments
        case .shell(let line):
            process.executableURL = URL(fileURLWithPath: "/bin/sh")
            process.arguments = ["-c", line]
        }
        // An app opened from the Dock has a bare PATH; the tools a source needs (uv, python, node) live in these.
        var environment = ProcessInfo.processInfo.environment
        let extra = ["\(home)/.local/bin", "/opt/homebrew/bin", "/usr/local/bin"]
        environment["PATH"] = (extra + [environment["PATH"] ?? "/usr/bin:/bin:/usr/sbin:/sbin"]).joined(separator: ":")
        environment["NO_COLOR"] = "1"
        process.environment = environment
        process.currentDirectoryURL = URL(fileURLWithPath: home)
        let output = Pipe(), errors = Pipe()
        process.standardOutput = output
        process.standardError = errors
        process.standardInput = FileHandle.nullDevice
        do { try process.run() } catch { throw Failure(message: error.localizedDescription) }
        let late = Box<Bool>(false)
        DispatchQueue.global().asyncAfter(deadline: .now() + timeout) { [process] in
            guard process.isRunning else { return }
            late.value = true
            process.terminate()
            DispatchQueue.global().asyncAfter(deadline: .now() + 2) { if process.isRunning { kill(process.processIdentifier, SIGKILL) } }
        }
        // Both pipes are drained while it runs, so a chatty command never stalls on a full pipe.
        let said = Box(Data())
        let group = DispatchGroup()
        group.enter()
        DispatchQueue.global().async {
            said.value = errors.fileHandleForReading.readDataToEndOfFile()
            group.leave()
        }
        let data = output.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        group.wait()
        if late.value { throw Failure(message: "no answer within \(Int(timeout)) s") }
        guard process.terminationStatus == 0 else {
            let reason = String(decoding: said.value.prefix(300), as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
            throw Failure(message: reason.isEmpty ? "exit \(process.terminationStatus)" : reason)
        }
        guard data.count <= limit else { throw Failure(message: "output too large") }
        return data
    }
}

/// A value shared with the threads that read a command's output.
private final class Box<Value>: @unchecked Sendable {
    private let lock = NSLock()
    private var stored: Value
    init(_ value: Value) { stored = value }
    var value: Value {
        get { lock.withLock { stored } }
        set { lock.withLock { stored = newValue } }
    }
}
#endif
