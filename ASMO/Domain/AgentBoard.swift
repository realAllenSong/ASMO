import Foundation

// The 「Agents」 view: what every coding-agent session on this Mac is doing, what it left unfinished, and what waits
// for the person. 逐日 doesn't read any agent's files itself. Something else (Rosetta's `rosetta sessions --json`, or
// any command or file that prints the same shape) describes the sessions and the hand-offs, and 逐日 only shows them
// (and, when the source says how, ticks hand-offs off through it). The contract is in the README ("The Agents view").
// Nothing agents generate is ever put on the planner's days: those are the person's own.

/// One reading of the sessions, as the source printed it. Every field but `sessions` may be missing.
struct AgentBoard: Decodable, Equatable, Sendable {
    var generated: Date?
    /// How far back the sessions go, in days.
    var days: Double?
    var sessions: [AgentSession] = []
    /// What agents left for the person: under a session when `session` names one on the board, else under `project`.
    var handoffs: [AgentHandoff] = []
    /// Hand-offs the source ranked past what the tab shows (Rosetta: past its top 7): folded under one 「其余 N 条」.
    var moreHandoffs: [AgentHandoff] = []
    /// The source ranks hand-offs and closes stale ones itself, so the tab doesn't hide old ones after three days.
    var ranked = false
    /// Clients the source couldn't read this time ("cursor": "…"), shown as one quiet line.
    var errors: [String: String] = [:]
    /// How to change hand-offs: argv templates with {id}, {text}, {project}, {session}, {cwd}. Without them the
    /// hand-offs are shown but can't be ticked here.
    var handoffDone: [String]?
    var handoffUndo: [String]?
    var handoffAdd: [String]?

    enum CodingKeys: String, CodingKey {
        case generated, days, sessions, handoffs, errors
        case moreHandoffs = "handoffs_more", ranked = "handoffs_ranked"
        case handoffDone = "handoff_done", handoffUndo = "handoff_undo", handoffAdd = "handoff_add"
    }

    init(generated: Date? = nil, days: Double? = nil, sessions: [AgentSession] = [], handoffs: [AgentHandoff] = [],
         errors: [String: String] = [:], handoffDone: [String]? = nil, handoffUndo: [String]? = nil, handoffAdd: [String]? = nil,
         moreHandoffs: [AgentHandoff] = [], ranked: Bool = false) {
        self.generated = generated
        self.days = days
        self.sessions = sessions
        self.handoffs = handoffs
        self.errors = errors
        self.handoffDone = handoffDone
        self.handoffUndo = handoffUndo
        self.handoffAdd = handoffAdd
        self.moreHandoffs = moreHandoffs
        self.ranked = ranked
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        generated = (try? c.decodeIfPresent(String.self, forKey: .generated)).flatMap { $0.flatMap(AgentBoard.date) }
        days = try? c.decodeIfPresent(Double.self, forKey: .days)
        // One malformed session or hand-off is skipped, not the whole board.
        sessions = ((try? c.decodeIfPresent([Lenient<AgentSession>].self, forKey: .sessions)) ?? nil)?.compactMap(\.value) ?? []
        handoffs = ((try? c.decodeIfPresent([Lenient<AgentHandoff>].self, forKey: .handoffs)) ?? nil)?.compactMap(\.value) ?? []
        moreHandoffs = ((try? c.decodeIfPresent([Lenient<AgentHandoff>].self, forKey: .moreHandoffs)) ?? nil)?.compactMap(\.value) ?? []
        ranked = ((try? c.decodeIfPresent(Bool.self, forKey: .ranked)) ?? nil) ?? false
        errors = (try? c.decodeIfPresent([String: String].self, forKey: .errors)) ?? nil ?? [:]
        func argv(_ key: CodingKeys) -> [String]? {
            ((try? c.decodeIfPresent([String].self, forKey: key)) ?? nil).flatMap { $0.isEmpty ? nil : $0 }
        }
        handoffDone = argv(.handoffDone)
        handoffUndo = argv(.handoffUndo)
        handoffAdd = argv(.handoffAdd)
    }

    /// A template filled in: each "{name}" inside an argument is replaced; arguments stay separate (never a shell
    /// line), so nothing in a value can become a command.
    static func command(_ template: [String]?, _ values: [String: String]) -> [String]? {
        guard let template, !template.isEmpty else { return nil }
        return template.map { part in
            values.reduce(part) { $0.replacingOccurrences(of: "{\($1.key)}", with: $1.value) }
        }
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
    /// What the person last said in it, shortened by the source ("" when unknown).
    var doing: String = ""
    /// Where the session runs, when the source knows: "claude-desktop", "claude-vscode", "cli", "codex-desktop",
    /// "codex-cli", "cursor"… (a stopped session can't be found by its process, so this is how it is opened again).
    var app: String = ""

    enum CodingKeys: String, CodingKey {
        case client, id, cwd, project, title, state, todos, open, replaced, dropped, waiting, interrupted, resume, pid, doing, app
        case lastActive = "last_active", needsYou = "needs_you"
    }

    init(client: String, id: String, cwd: String = "", project: String = "", title: String = "", state: State = .idle,
         lastActive: Date? = nil, todos: [Step] = [], open: [String] = [], replaced: [String] = [], dropped: Bool = false,
         waiting: String = "", interrupted: Bool = false, needsYou: [String] = [], resume: String? = nil, pid: Int32? = nil,
         doing: String = "", app: String = "") {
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
        self.doing = doing
        self.app = app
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
        doing = text(.doing).trimmingCharacters(in: .whitespacesAndNewlines)
        app = text(.app).lowercased()
    }

    /// The app a session lives in, as far as is known: from the source's `app`, else from the client.
    enum Place: Equatable, Sendable {
        case claudeDesktop, codexDesktop, terminal, vscode, cursor, unknown

        static let claudeID = "com.anthropic.claudefordesktop"
        static let codexID = "com.openai.codex"

        /// The app a live process runs under, by its bundle id.
        init(bundleID: String) {
            switch bundleID {
            case Self.claudeID: self = .claudeDesktop
            case Self.codexID: self = .codexDesktop
            case "com.apple.Terminal", "com.googlecode.iterm2": self = .terminal
            case "com.microsoft.VSCode": self = .vscode
            case "com.todesktop.230313mzl4w4u92": self = .cursor
            default: self = .unknown
            }
        }

        /// Its name beside the session.
        var label: String {
            switch self {
            case .claudeDesktop: String(localized: "Claude 桌面版")
            case .codexDesktop: String(localized: "Codex")
            case .terminal: String(localized: "终端")
            case .vscode: "VS Code"
            case .cursor: "Cursor"
            case .unknown: ""
            }
        }
    }

    /// Where it runs, from what the source says.
    var place: Place {
        switch app {
        case "claude-desktop": .claudeDesktop
        case "codex-desktop": .codexDesktop
        case "cli", "codex-cli", "terminal": .terminal
        case "claude-vscode", "vscode": .vscode
        case "cursor": .cursor
        default: .unknown
        }
    }

    /// The address that opens this very session in its app: the Claude app's and the Codex app's own links. Only
    /// made from a plain id.
    func link(in place: Place) -> URL? {
        guard id.allSatisfy({ $0.isASCII && ($0.isLetter || $0.isNumber || $0 == "-" || $0 == "_") }), !id.isEmpty else { return nil }
        switch place {
        case .claudeDesktop where client.lowercased() == "claude": return URL(string: "claude://claude.ai/epitaxy/local_\(id)")
        case .codexDesktop where client.lowercased() == "codex": return URL(string: "codex://threads/\(id)")
        default: return nil
        }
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

/// A hand-off: something only the person can do (install, grant a permission, review, decide), left by an agent
/// session. The source keeps them (Rosetta: `rosetta handoff`); ticking one runs the source's done/undo command.
struct AgentHandoff: Decodable, Equatable, Identifiable, Sendable {
    var id: String
    var text: String
    var note: String = ""
    var project: String = ""
    /// The id of the session on the board it belongs to ("" when none is known).
    var session: String = ""
    var done = false
    /// When it was left.
    var created: Date?

    enum CodingKeys: String, CodingKey {
        case id, text, note, project, session, done
        case created = "created_at"
    }

    init(id: String, text: String, note: String = "", project: String = "", session: String = "", done: Bool = false,
         created: Date? = nil) {
        self.id = id
        self.text = text
        self.note = note
        self.project = project
        self.session = session
        self.done = done
        self.created = created
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        func text(_ key: CodingKeys) -> String { ((try? c.decodeIfPresent(String.self, forKey: key)) ?? nil) ?? "" }
        id = text(.id)
        self.text = text(.text)
        guard !id.isEmpty, !self.text.isEmpty else {
            throw DecodingError.dataCorruptedError(forKey: .id, in: c, debugDescription: "A hand-off needs an id and a text.")
        }
        note = text(.note)
        project = text(.project)
        session = text(.session)
        done = ((try? c.decodeIfPresent(Bool.self, forKey: .done)) ?? nil) ?? false
        created = AgentBoard.date(text(.created))
    }
}

/// What the view shows, worked out from a reading, the agents' questions and what the person said they no longer
/// need: one list by project → session → its hand-offs, questions and plan.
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
        var handoffs: [AgentHandoff] = []
        var questions: [AgentQuestion] = []

        var waiting: Int { (asking ? 1 : 0) + handoffs.filter { !$0.done }.count + questions.filter(\.isOpen).count }
    }

    struct Project: Equatable, Identifiable, Sendable {
        var id: String { name }
        var name: String
        /// Hand-offs and questions that belong to the project but to no session on the board.
        var handoffs: [AgentHandoff] = []
        var questions: [AgentQuestion] = []
        var entries: [Entry] = []

        var working: Int { entries.filter { $0.session.state == .working }.count }
        /// Hand-offs not yet done, open questions and sessions asking.
        var waiting: Int {
            handoffs.filter { !$0.done }.count + questions.filter(\.isOpen).count + entries.reduce(0) { $0 + $1.waiting }
        }
        var unfinished: Int { entries.filter { !$0.leftovers.isEmpty }.count }
    }

    /// Questions that belong to no project or session (Rosetta's memory review): a group per asker, at the top.
    struct Asker: Equatable, Identifiable, Sendable {
        var id: String { name }
        var name: String
        var questions: [AgentQuestion]
        var waiting: Int { questions.filter(\.isOpen).count }
    }

    var askers: [Asker] = []
    var projects: [Project]
    /// Ranked past what the tab shows: one fold, 「其余 N 条」, not under their sessions.
    var more: [AgentHandoff] = []
    /// The source ranks and closes stale hand-offs itself.
    var ranked = false

    var workingCount: Int { projects.reduce(0) { $0 + $1.working } }
    var waitingCount: Int { projects.reduce(0) { $0 + $1.waiting } + askers.reduce(0) { $0 + $1.waiting } + more.count }
    var unfinishedCount: Int { projects.reduce(0) { $0 + $1.unfinished } }
    var isEmpty: Bool { projects.isEmpty && askers.isEmpty && more.isEmpty }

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

    /// `questions`: the agents' yes/no questions to show (open ones, and ones answered here that can still be taken
    /// back). One that names a project or session goes there; the rest (Rosetta's memory review) form a group of their
    /// own per asker, at the top, as they did beside the planner.
    init(board: AgentBoard, questions: [AgentQuestion] = [], dismissed: Set<String> = []) {
        let rank: [AgentSession.State: Int] = [.working: 0, .idle: 1, .ended: 2]
        more = board.moreHandoffs.filter { !$0.done }
        ranked = board.ranked
        var order: [String] = []
        var byName: [String: Project] = [:]
        var owners: [String: String] = [:]  // session id → project
        func project(_ name: String) {
            if byName[name] == nil { order.append(name); byName[name] = Project(name: name) }
        }
        for session in board.sessions.sorted(by: { ($0.lastActive ?? .distantPast) > ($1.lastActive ?? .distantPast) }) {
            let name = Self.projectName(session)
            project(name)
            owners[session.id] = name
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
        func attach(project name: String, session: String, _ put: (inout Entry) -> Void, else loose: (inout Project) -> Void) {
            if !session.isEmpty, let owner = owners[session], let i = byName[owner]!.entries.firstIndex(where: { $0.session.id == session }) {
                put(&byName[owner]!.entries[i])
            } else {
                project(name)
                loose(&byName[name]!)
            }
        }
        for handoff in board.handoffs {
            let name = handoff.project.isEmpty ? "—" : handoff.project
            attach(project: name, session: handoff.session, { $0.handoffs.append(handoff) }, else: { $0.handoffs.append(handoff) })
        }
        var loose: [String: [AgentQuestion]] = [:]
        var askerOrder: [String] = []
        for question in questions {
            let project = question.project ?? "", session = question.session ?? ""
            if project.isEmpty && session.isEmpty {
                if loose[question.from] == nil { askerOrder.append(question.from) }
                loose[question.from, default: []].append(question)
                continue
            }
            attach(project: project.isEmpty ? question.from : project, session: session,
                   { $0.questions.append(question) }, else: { $0.questions.append(question) })
        }
        askers = askerOrder.map { Asker(name: $0, questions: loose[$0] ?? []) }
        let projects = order.map { name -> Project in
            var project = byName[name]!
            // Within a project: what waits first, then working, then the latest.
            project.entries.sort {
                ($0.waiting > 0 ? 0 : 1, rank[$0.session.state] ?? 3, -($0.session.lastActive?.timeIntervalSince1970 ?? 0))
                    < ($1.waiting > 0 ? 0 : 1, rank[$1.session.state] ?? 3, -($1.session.lastActive?.timeIntervalSince1970 ?? 0))
            }
            return project
        }
        // What waits for the person first, then what is at work, then what was left unfinished; else latest first.
        let position = Dictionary(uniqueKeysWithValues: projects.enumerated().map { ($1.id, $0) })
        self.projects = projects.sorted {
            ($0.waiting > 0 ? 0 : 1, $0.working > 0 ? 0 : 1, $0.unfinished > 0 ? 0 : 1, position[$0.id]!)
                < ($1.waiting > 0 ? 0 : 1, $1.working > 0 ? 0 : 1, $1.unfinished > 0 ? 0 : 1, position[$1.id]!)
        }
    }
}

/// The tab as it is laid out: one sentence of who is at work, the sessions at work with what they left the person,
/// stopped sessions that still have something for the person, what sessions no longer on the board left (only for a
/// few days: what nobody picks up goes by itself), and the idle rest. Hand-offs that are done are not shown at all.
struct AgentsLayout: Equatable, Sendable {
    /// A hand-off whose session is not on the board; `session` is the project's latest session, to go on in.
    struct Loose: Equatable, Identifiable, Sendable {
        var id: String { handoff.id }
        var handoff: AgentHandoff
        var project: String
        var session: AgentSession?
    }

    var askers: [AgentBoardSummary.Asker] = []
    var working: [AgentBoardSummary.Entry] = []
    var waiting: [AgentBoardSummary.Entry] = []
    var loose: [Loose] = []
    /// What the source ranked past its cap: under one fold.
    var more: [Loose] = []
    /// The source closes stale hand-offs itself: nothing is hidden here by age.
    var ranked = false
    var idle: [AgentBoardSummary.Entry] = []

    /// How long a hand-off nobody picked up stays.
    static let keep: TimeInterval = 3 * 24 * 3600

    init(_ summary: AgentBoardSummary, now: Date = .now) {
        askers = summary.askers
        ranked = summary.ranked
        var entries: [AgentBoardSummary.Entry] = []
        var latestOf: [String: AgentSession] = [:]
        for project in summary.projects {
            for var entry in project.entries {
                entry.handoffs = entry.handoffs.filter { !$0.done }
                entries.append(entry)
            }
            let latest = project.entries.map(\.session).max { ($0.lastActive ?? .distantPast) < ($1.lastActive ?? .distantPast) }
            latestOf[project.name] = latest
            for handoff in project.handoffs where !handoff.done {
                if !summary.ranked, let created = handoff.created, now.timeIntervalSince(created) > Self.keep { continue }
                loose.append(Loose(handoff: handoff, project: project.name, session: latest))
            }
            // Questions that name a project but no session on the board: with the other questions, under the project.
            if !project.questions.isEmpty { askers.append(AgentBoardSummary.Asker(name: project.name, questions: project.questions)) }
        }
        let latestFirst: (AgentBoardSummary.Entry, AgentBoardSummary.Entry) -> Bool = {
            ($0.session.lastActive ?? .distantPast) > ($1.session.lastActive ?? .distantPast)
        }
        working = entries.filter { $0.session.state == .working }.sorted(by: latestFirst)
        let stopped = entries.filter { $0.session.state != .working }
        waiting = stopped.filter(Self.hasSomething).sorted(by: latestFirst)
        idle = stopped.filter { !Self.hasSomething($0) }.sorted(by: latestFirst)
        if !summary.ranked { loose.sort { ($0.handoff.created ?? .distantPast) > ($1.handoff.created ?? .distantPast) } }
        more = summary.more.map { Loose(handoff: $0, project: $0.project, session: latestOf[$0.project]) }
    }

    private static func hasSomething(_ entry: AgentBoardSummary.Entry) -> Bool {
        entry.asking || !entry.handoffs.isEmpty || entry.questions.contains(where: \.isOpen) || !entry.leftovers.isEmpty
    }

    /// The projects at work, in order, each once.
    var workingProjects: [String] {
        var seen = Set<String>()
        return working.map { AgentBoardSummary.projectName($0.session) }.filter { seen.insert($0).inserted }
    }

    /// Everything shown that waits for the person: the rail shows a dot when one of these hasn't been seen.
    var waitingKeys: Set<String> {
        var keys = Set<String>()
        for asker in askers { for question in asker.questions where question.isOpen { keys.insert("q:" + question.id) } }
        for entry in working + waiting {
            for handoff in entry.handoffs { keys.insert("h:" + handoff.id) }
            for question in entry.questions where question.isOpen { keys.insert("q:" + question.id) }
            if entry.asking { keys.insert(AgentBoardSummary.askKey(entry.session)) }
        }
        for item in loose { keys.insert("h:" + item.handoff.id) }
        return keys
    }

    var isEmpty: Bool { askers.isEmpty && working.isEmpty && waiting.isEmpty && loose.isEmpty && more.isEmpty && idle.isEmpty }
}

#if os(macOS)
/// Where a click on a session's 「打开」 takes the person: the terminal tab it runs in, the app it runs in, a new
/// terminal window that resumes it, or its folder. Worked out here; done by AgentJumper. Only on a click.
enum AgentJump: Equatable, Sendable {
    enum Terminal: Equatable, Sendable { case terminal, iTerm }

    /// The live session's tab, found by its terminal device ("/dev/ttys012").
    case tab(Terminal, tty: String)
    /// The session itself, opened in its app by the app's own link (the Claude app, the Codex app).
    case link(URL)
    /// The app the live session runs in (VS Code, Cursor…), brought forward.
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
            if let link = session.link(in: AgentSession.Place(bundleID: host.bundleID)) { return .link(link) }
            return .app(pid: host.pid)
        }
        // Not running: an app session is opened in its app, which keeps it.
        if let link = session.link(in: session.place) { return .link(link) }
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
        /// No Rosetta: 逐日 reads Claude Code's and Codex's session files itself (sessions only, no hand-offs).
        case builtin
    }

    var kind: Kind

    /// The setting's name; "off" hides the view even when Rosetta is installed.
    static let settingKey = "agentsSource"

    /// The source to use: ASMO_AGENTS_SOURCE (tests, screenshots), else the setting, else `rosetta sessions --json`
    /// when Rosetta is installed. Nil: nothing describes the sessions, and the view isn't offered.
    static func resolve(setting: String?, environment: [String: String], home: String,
                        isExecutable: (String) -> Bool = { FileManager.default.isExecutableFile(atPath: $0) },
                        exists: (String) -> Bool = { FileManager.default.fileExists(atPath: $0) }) -> AgentBoardSource? {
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
        // Without Rosetta, the sessions of the agents that are installed, read here.
        if exists("\(home)/.claude/projects") || exists("\(home)/.codex/sessions") { return .init(kind: .builtin) }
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

    /// Runs one of the source's own commands (an argv from the board, never a shell line), with a time limit.
    static func run(_ argv: [String], home: String, timeout: TimeInterval = 20) async throws -> Data {
        guard let program = argv.first else { throw Failure(message: "no command") }
        return try await AgentBoardSource(kind: .program(program, Array(argv.dropFirst()))).read(home: home, timeout: timeout)
    }

    /// Output past this is not a board.
    static let limit = 16 << 20

    private static func readNow(_ kind: Kind, home: String, timeout: TimeInterval) throws -> Data {
        let process = Process()
        switch kind {
        case .builtin:
            return try LocalSessionsScanner.board(home: home)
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
