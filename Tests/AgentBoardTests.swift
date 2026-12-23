import Foundation
import Testing
@testable import ASMOCore

struct AgentBoardTests {
    /// The shape `rosetta sessions --json` prints (trimmed), plus a malformed session and an unknown state.
    private let sample = """
    {
     "generated": "2026-11-28T21:13:27", "days": 7.0,
     "projects": ["Rosetta", "Codex 对话"],
     "counts": {"working": 1, "unfinished": 1, "waiting": 1, "total": 23},
     "errors": {"cursor": "OperationalError: database is locked"},
     "sessions": [
      {"client": "claude", "id": "d3ff75cb-b97b-43ed-81c7-72ee782db7d3", "cwd": "/Users/me/Desktop/Rosetta",
       "project": "Rosetta", "title": "rosetta-ff", "doing": "npx something", "started": "2026-10-24T19:59:24",
       "last_active": "2026-11-28T21:13:26", "state": "working",
       "todos": [{"text": "Write the view", "status": "in_progress"}, {"text": "Test it", "status": "pending"}],
       "done": 0, "total": 2, "open": ["Write the view", "Test it"], "replaced": [], "dropped": false, "waiting": "",
       "interrupted": false, "needs_you": []},
      {"client": "claude", "id": "369cfe70", "cwd": "/Users/me/Desktop/startup-os", "project": "startup-os",
       "title": "Thundertalk CLI B站视频解读", "last_active": "2026-11-28T00:46:06", "state": "ended", "todos": [],
       "open": [], "replaced": [], "dropped": false, "waiting": "在等你回复", "interrupted": false, "needs_you": []},
      {"client": "codex", "id": "019f8cbb-adad-7713", "cwd": "/Users/me/Documents/Codex/2026-07-22/x",
       "project": "Codex 对话", "title": "Audio PCOT", "last_active": "2026-11-22T11:51:38", "state": "ended",
       "todos": [{"text": "Read the rebuttals", "status": "completed"}], "open": ["Log in to OpenReview"],
       "replaced": ["Check every number", "Final read"], "dropped": true, "waiting": "", "interrupted": false,
       "needs_you": ["Log in to OpenReview"]},
      {"client": "gemini", "id": "g-1", "project": "Rosetta", "title": "Old idea", "last_active": "2026-11-27T10:00:00",
       "state": "sleeping"},
      {"client": "cursor", "title": "no id, skipped"},
      "not even an object"
     ],
     "handoffs": [
      {"id": "h1", "text": "Restart Codex", "note": "config is set", "project": "Rosetta",
       "session": "d3ff75cb-b97b-43ed-81c7-72ee782db7d3", "done": false},
      {"id": "h2", "text": "Review the README", "project": "mcp-siesta", "session": "", "done": false},
      {"id": "h3", "text": "Done already", "project": "Rosetta", "session": "gone-session", "done": true},
      {"id": "", "text": "no id, skipped"}
     ],
     "handoff_done": ["/x/rosetta", "handoff", "--done", "{id}"],
     "handoff_undo": ["/x/rosetta", "handoff", "--undo", "{id}"],
     "handoff_add": ["/x/rosetta", "handoff", "{text}", "--project", "{project}", "--session", "{session}"]
    }
    """

    private var board: AgentBoard { get throws { try AgentBoard.decode(Data(sample.utf8)) } }

    @Test func readsTheSessionsContractAndSkipsWhatItCantRead() throws {
        let board = try board
        #expect(board.sessions.map(\.id) == ["d3ff75cb-b97b-43ed-81c7-72ee782db7d3", "369cfe70", "019f8cbb-adad-7713", "g-1"])
        #expect(board.days == 7)
        #expect(board.errors["cursor"] != nil)
        #expect(board.handoffs.map(\.id) == ["h1", "h2", "h3"])
        #expect(board.handoffs[2].done)
        let first = board.sessions[0]
        #expect(first.state == .working)
        #expect(first.todos.map(\.isOpen) == [true, true])
        #expect(first.clientName == "Claude")
        // "last_active" is local time without a zone.
        let parts = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute], from: try #require(first.lastActive))
        #expect([parts.year, parts.month, parts.day, parts.hour, parts.minute] == [2026, 11, 28, 21, 13])
        #expect(board.sessions[2].needsYou == ["Log in to OpenReview"])
        #expect(board.sessions[3].state == .idle)  // an unknown state reads as idle
        #expect(board.sessions[3].cwd.isEmpty)
    }

    @Test func aBoardWithNothingButSessionsAndAZonedDateReads() throws {
        let board = try AgentBoard.decode(Data(#"{"sessions": [{"id": "a", "client": "x", "last_active": "2026-11-28T10:00:00Z"}]}"#.utf8))
        #expect(board.sessions.count == 1)
        #expect(board.sessions[0].lastActive == Date(timeIntervalSince1970: 1_795_860_000))
        #expect(board.sessions[0].clientName == "x")
        #expect(board.handoffs.isEmpty && board.handoffDone == nil)  // shown, but nothing to tick with
        #expect(throws: (any Error).self) { try AgentBoard.decode(Data("not json".utf8)) }
    }

    private func question(_ id: String, project: String? = nil, session: String? = nil, from: String = "Rosetta") -> AgentQuestion {
        AgentQuestion(id: id, from: from, title: "Keep rule \(id)?", project: project, session: session, asked: Date(timeIntervalSince1970: 0))
    }

    @Test func oneListByProjectThenSessionWithHandoffsAndQuestionsWhereTheyCameFrom() throws {
        let questions = [question("q1", project: "Rosetta", session: "g-1"), question("q2"), question("q3", project: "Keel")]
        let summary = AgentBoardSummary(board: try board, questions: questions)
        // Waiting: two open hand-offs, the session asking, three questions; the ticked hand-off doesn't count.
        #expect(summary.waitingCount == 6)
        #expect(summary.workingCount == 1)
        #expect(summary.unfinishedCount == 1)
        // No 其他: every project is a real one. A question with neither project nor session (Rosetta's memory review)
        // is in a group of its own, by asker, not inside the project of the same name.
        #expect(summary.projects.map(\.name) == ["Rosetta", "startup-os", "mcp-siesta", "Keel", "Codex 对话"])
        #expect(summary.askers.map(\.name) == ["Rosetta"] && summary.askers[0].questions.map(\.id) == ["q2"])
        let rosetta = summary.projects[0]
        #expect(rosetta.handoffs.map(\.id) == ["h3"])  // its session is gone: at the top of its project
        #expect(rosetta.questions.isEmpty)
        #expect(rosetta.entries.map(\.session.id) == ["d3ff75cb-b97b-43ed-81c7-72ee782db7d3", "g-1"])
        #expect(rosetta.entries[0].handoffs.map(\.id) == ["h1"])  // under the session that left it
        #expect(rosetta.entries[1].questions.map(\.id) == ["q1"])
        #expect(summary.projects[1].entries.first?.asking == true)
        #expect(summary.projects[2].handoffs.map(\.text) == ["Review the README"] && summary.projects[2].entries.isEmpty)
        #expect(summary.projects[3].questions.map(\.id) == ["q3"])
        let pcot = try #require(summary.projects[4].entries.first)
        #expect(pcot.leftovers.map(\.text) == ["Log in to OpenReview", "Check every number", "Final read"])
        #expect(pcot.leftovers.map(\.replaced) == [false, true, true])
        #expect(pcot.leftovers[0].forYou)
    }

    @Test func handoffCommandsAreFilledArgumentByArgumentNeverAsAShellLine() throws {
        let board = try board
        #expect(AgentBoard.command(board.handoffDone, ["id": "h1"]) == ["/x/rosetta", "handoff", "--done", "h1"])
        let add = AgentBoard.command(board.handoffAdd, ["text": "log in; rm -rf ~", "project": "Codex 对话", "session": "codex:019f"])
        #expect(add == ["/x/rosetta", "handoff", "log in; rm -rf ~", "--project", "Codex 对话", "--session", "codex:019f"])
        #expect(AgentBoard.command(nil, ["id": "h1"]) == nil)
    }

    @Test func dismissedLeftoversAndQuestionsStayGoneUntilAskedAgain() throws {
        let board = try board
        func pcot(_ dismissed: Set<String>) -> AgentBoardSummary.Entry? {
            AgentBoardSummary(board: board, dismissed: dismissed).projects
                .flatMap(\.entries).first { $0.session.title == "Audio PCOT" }
        }
        let leftovers = try #require(pcot([])).leftovers
        var dismissed = Set(leftovers.prefix(2).map(\.id))
        #expect(pcot(dismissed)?.leftovers.map(\.text) == ["Final read"])
        dismissed.insert(leftovers[2].id)
        dismissed.insert(AgentBoardSummary.askKey(board.sessions[1]))
        let none = AgentBoardSummary(board: board, dismissed: dismissed)
        #expect(none.unfinishedCount == 0)
        #expect(none.waitingCount == 2)  // the two open hand-offs only
        #expect(pcot(dismissed)?.leftovers.isEmpty == true)  // the session itself still shows, under its project
        // The same session asking again later shows again.
        var later = board
        later.sessions[1].lastActive = Date(timeIntervalSince1970: 1_900_000_000)
        #expect(AgentBoardSummary(board: later, dismissed: dismissed).waitingCount == 3)
    }

    @Test func aLiveSessionGoesToItsTabOrAppAndAStoppedOneIsResumedInATerminal() throws {
        let live = AgentSession(client: "claude", id: "abc", cwd: "/w", pid: 42)
        #expect(AgentJump.plan(live, host: ("com.apple.Terminal", 7), tty: "/dev/ttys004", iTermRunning: false) == .tab(.terminal, tty: "/dev/ttys004"))
        #expect(AgentJump.plan(live, host: ("com.googlecode.iterm2", 7), tty: "/dev/ttys004", iTermRunning: true) == .tab(.iTerm, tty: "/dev/ttys004"))
        // In the Claude app: the session itself, by the app's own link; another app is brought forward.
        #expect(AgentJump.plan(live, host: ("com.anthropic.claudefordesktop", 9), tty: nil, iTermRunning: false)
                == .link(URL(string: "claude://claude.ai/epitaxy/local_abc")!))
        #expect(AgentJump.plan(live, host: ("com.microsoft.VSCode", 9), tty: nil, iTermRunning: false) == .app(pid: 9))
        #expect(AgentJump.plan(live, host: nil, tty: nil, iTermRunning: false) == .resume(.terminal, command: "cd '/w' && claude --resume abc"))
        #expect(AgentJump.plan(live, host: nil, tty: nil, iTermRunning: true) == .resume(.iTerm, command: "cd '/w' && claude --resume abc"))
        #expect(AgentJump.plan(AgentSession(client: "antigravity", id: "x", cwd: "/w"), host: nil, tty: nil, iTermRunning: false) == .folder("/w"))
        #expect(AgentJump.plan(AgentSession(client: "antigravity", id: "x"), host: nil, tty: nil, iTermRunning: false) == .nothing)
        // The command goes into AppleScript as one safe string literal.
        let script = try #require(AgentJump.resume(.terminal, command: #"cd '/a "b"\c' && claude --resume abc"#).script)
        #expect(script.contains(#"do script "cd '/a \"b\"\\c' && claude --resume abc""#))
        #expect(AgentJump.folder("/w").script == nil)
        #expect(try AgentBoard.decode(Data(#"{"sessions": [{"id": "a", "client": "claude", "pid": 123}]}"#.utf8)).sessions[0].pid == 123)
    }

    @Test func aStoppedAppSessionOpensInItsAppByItsOwnLink() throws {
        let board = try AgentBoard.decode(Data(#"""
        {"sessions": [
         {"id": "abc-1", "client": "claude", "app": "claude-desktop", "cwd": "/w", "doing": "  开始吧。 "},
         {"id": "019f-2", "client": "codex", "app": "codex-desktop"},
         {"id": "x y", "client": "claude", "app": "claude-desktop", "cwd": "/w"},
         {"id": "c-3", "client": "claude", "app": "cli", "cwd": "/w"}
        ]}
        """#.utf8))
        let s = board.sessions
        #expect(s[0].doing == "开始吧。" && s[0].place == .claudeDesktop && s[0].place.label == "Claude 桌面版")
        #expect(AgentJump.plan(s[0], host: nil, tty: nil, iTermRunning: false) == .link(URL(string: "claude://claude.ai/epitaxy/local_abc-1")!))
        #expect(AgentJump.plan(s[1], host: nil, tty: nil, iTermRunning: false) == .link(URL(string: "codex://threads/019f-2")!))
        // An id that isn't plain is never put into a link (or a command): its folder opens instead.
        #expect(AgentJump.plan(s[2], host: nil, tty: nil, iTermRunning: false) == .folder("/w"))
        // A terminal session that stopped is resumed in a terminal, as before.
        #expect(AgentJump.plan(s[3], host: nil, tty: nil, iTermRunning: false) == .resume(.terminal, command: "cd '/w' && claude --resume c-3"))
        #expect(AgentSession.Place(bundleID: "com.openai.codex") == .codexDesktop)
    }

    @Test func theTabShowsWhoIsAtWorkAndOnlyWhatStillWaits() throws {
        var board = try board
        let now = try #require(AgentBoard.date("2026-11-29T12:00:00"))
        board.handoffs += [
            AgentHandoff(id: "h4", text: "Old and nobody picked it up", project: "Spill", created: now.addingTimeInterval(-4 * 86_400)),
            AgentHandoff(id: "h5", text: "Yesterday's", project: "Spill", created: now.addingTimeInterval(-86_400)),
        ]
        let layout = AgentsLayout(AgentBoardSummary(board: board, questions: [question("q2")]), now: now)
        #expect(layout.workingProjects == ["Rosetta"])
        #expect(layout.working.map(\.session.id) == ["d3ff75cb-b97b-43ed-81c7-72ee782db7d3"])
        #expect(layout.working[0].handoffs.map(\.id) == ["h1"])
        // Stopped with something for the person: asking, or left unfinished.
        #expect(Set(layout.waiting.map(\.session.id)) == ["369cfe70", "019f8cbb-adad-7713"])
        #expect(layout.idle.map(\.session.id) == ["g-1"])
        // Done hand-offs aren't shown; one nobody picked up for three days is gone by itself.
        #expect(Set(layout.loose.map(\.id)) == ["h2", "h5"])
        #expect(layout.waitingKeys.contains("h:h1") && layout.waitingKeys.contains("q:q2") && !layout.waitingKeys.contains("h:h4"))
        #expect(!layout.waitingKeys.contains("h:h3"))
    }

    @Test func aRankedSourceShowsItsTopItemsAndFoldsTheRestUnderOneLine() throws {
        let json = sample.replacingOccurrences(of: "\"handoff_done\"", with: """
        "handoffs_ranked": true,
         "handoffs_more": [
          {"id": "m1", "text": "Folded one", "project": "Spill", "session": "", "done": false, "type": "review", "rank": 8},
          {"id": "m2", "text": "Folded, done", "project": "Spill", "done": true},
          {"text": "no id, skipped"}
         ],
         "handoff_done"
        """)
        var board = try AgentBoard.decode(Data(json.utf8))
        #expect(board.ranked && board.moreHandoffs.map(\.id) == ["m1", "m2"])
        let now = try #require(AgentBoard.date("2026-11-29T12:00:00"))
        board.handoffs.append(AgentHandoff(id: "h4", text: "Old but still ranked", project: "Spill",
                                           created: now.addingTimeInterval(-9 * 86_400)))
        let summary = AgentBoardSummary(board: board)
        let layout = AgentsLayout(summary, now: now)
        // The source closes stale items itself: an old one it still ranks is not hidden by age here.
        #expect(Set(layout.loose.map(\.id)) == ["h2", "h4"])
        // Past the cap: one fold, never under a session, no unseen dot for it; done ones not at all.
        #expect(layout.more.map(\.id) == ["m1"] && layout.ranked)
        #expect(!layout.waitingKeys.contains("h:m1"))
        #expect(summary.waitingCount == AgentBoardSummary(board: try self.board).waitingCount + 2)
        // A source that doesn't rank keeps the old three-day rule.
        #expect(!(try self.board).ranked)
    }

    @Test func resumeCommandsAreOnlyMadeFromPlainIdsAndQuoteTheFolder() throws {
        let board = try board
        #expect(board.sessions[0].resumeCommand == "cd '/Users/me/Desktop/Rosetta' && claude --resume d3ff75cb-b97b-43ed-81c7-72ee782db7d3")
        #expect(board.sessions[2].resumeCommand == "cd '/Users/me/Documents/Codex/2026-07-22/x' && codex resume 019f8cbb-adad-7713")
        #expect(board.sessions[3].resumeCommand == "gemini --resume g-1")
        #expect(AgentSession(client: "antigravity", id: "abc").resumeCommand == nil)
        #expect(AgentSession(client: "claude", id: "x; rm -rf ~").resumeCommand == nil)
        #expect(AgentSession(client: "claude", id: "a1", cwd: "/tmp/it's").resumeCommand == "cd '/tmp/it'\\''s' && claude --resume a1")
        #expect(AgentSession(client: "other", id: "a1", resume: "other continue a1").resumeCommand == "other continue a1")
    }

    @Test func theSourceIsTheTestOverrideThenTheSettingThenRosetta() {
        let home = "/Users/me"
        let rosetta: (String) -> Bool = { $0 == "/Users/me/.rosetta/bin/rosetta" }
        #expect(AgentBoardSource.resolve(setting: nil, environment: [:], home: home, isExecutable: rosetta)?.kind
                == .program("/Users/me/.rosetta/bin/rosetta", ["sessions", "--json"]))
        #expect(AgentBoardSource.resolve(setting: nil, environment: [:], home: home, isExecutable: { _ in false }, exists: { _ in false }) == nil)
        // No Rosetta, but Claude Code or Codex is there: their sessions are read here.
        #expect(AgentBoardSource.resolve(setting: nil, environment: [:], home: home, isExecutable: { _ in false },
                                         exists: { $0 == "/Users/me/.codex/sessions" })?.kind == .builtin)
        #expect(AgentBoardSource.resolve(setting: "off", environment: [:], home: home, isExecutable: rosetta) == nil)
        #expect(AgentBoardSource.resolve(setting: "~/state/board.json", environment: [:], home: home, isExecutable: rosetta)?.kind
                == .file("/Users/me/state/board.json"))
        #expect(AgentBoardSource.resolve(setting: "my-board --json", environment: [:], home: home, isExecutable: rosetta)?.kind
                == .shell("my-board --json"))
        #expect(AgentBoardSource.resolve(setting: "my-board", environment: ["ASMO_AGENTS_SOURCE": "/tmp/fixture.json"], home: home)?.kind
                == .file("/tmp/fixture.json"))
    }

    /// The view is offered to people who work with agents, not to everyone who once had one installed.
    @Test func aFolderLeftBehindIsNotAnAgentInUse() throws {
        let home = FileManager.default.temporaryDirectory.appendingPathComponent("asmo-agents-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: home) }
        let folder = home.appendingPathComponent(".claude/projects/-Users-me-x")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        #expect(!LocalSessionsScanner.anyRecent(home: home.path))
        let file = folder.appendingPathComponent("a.jsonl")
        try Data("{}".utf8).write(to: file)
        #expect(LocalSessionsScanner.anyRecent(home: home.path))
        try FileManager.default.setAttributes([.modificationDate: Date.now.addingTimeInterval(-400 * 86_400)], ofItemAtPath: file.path)
        #expect(!LocalSessionsScanner.anyRecent(home: home.path))
    }

    @Test func readingACommandIsBoundedInTimeAndSaysWhyItFailed() async throws {
        let home = FileManager.default.homeDirectoryForCurrentUser.path
        let echo = AgentBoardSource(kind: .shell(#"printf '{"sessions": []}'"#))
        #expect(try AgentBoard.decode(await echo.read(home: home)).sessions.isEmpty)

        let started = Date.now
        await #expect(throws: AgentBoardSource.Failure(message: "no answer within 1 s")) {
            try await AgentBoardSource(kind: .shell("sleep 30")).read(home: home, timeout: 1)
        }
        #expect(Date.now.timeIntervalSince(started) < 5)

        await #expect(throws: AgentBoardSource.Failure(message: "nope")) {
            try await AgentBoardSource(kind: .shell("echo nope >&2; exit 3")).read(home: home)
        }
        await #expect(throws: (any Error).self) {
            try await AgentBoardSource(kind: .file("/nonexistent/board.json")).read(home: home)
        }
    }
}

struct DrawnLineTests {
    @Test func aCopyOfADrawnDateOrEventLineIsNeverAToDo() {
        #expect(DrawnLine.copied("✦ New Event") == "New Event")
        #expect(DrawnLine.copied("✦奶奶生日") == "奶奶生日")
        #expect(DrawnLine.copied("  ◆ 组会") == "组会")
        #expect(DrawnLine.copied("买 ✦ 星星贴纸") == nil)
        #expect(DrawnLine.copied("明天交材料") == nil)
    }
}

struct EventKitGateTests {
    @Test func testRunsOnTheMacNeverTouchThePersonsCalendarsAndLists() {
        #expect(EventKitGate.allowed(environment: [:], simulator: false))
        #expect(!EventKitGate.allowed(environment: ["ASMO_TEST_STORE": "1"], simulator: false))
        #expect(!EventKitGate.allowed(environment: ["ASMO_TEST_STORE": "demo"], simulator: false))
        #expect(!EventKitGate.allowed(environment: ["ASMO_UI_TEST": "1"], simulator: false))
        // The mirror's old opt-in for test runs no longer opens the real store.
        #expect(!EventKitGate.allowed(environment: ["ASMO_TEST_STORE": "1", "ASMO_TEST_MIRROR": "1"], simulator: false))
        #expect(EventKitGate.allowed(environment: ["ASMO_TEST_STORE": "demo"], simulator: true))
    }
}

struct DateMirrorTests {
    private let mom = DateMirror.Face(title: "妈生日", month: 11, day: 21)

    @Test func eachSideTakesTheOthersChangesAndDeletes() {
        let written = DateMirror.Written(face: mom, identifier: "e1")
        // New here: written there.
        #expect(DateMirror.decide(here: mom, written: nil, there: nil, gone: false) == .create)
        // In step: nothing.
        #expect(DateMirror.decide(here: mom, written: written, there: mom, gone: false) == .none)
        // Renamed or moved on the phone: taken here.
        let moved = DateMirror.Face(title: "妈妈生日", month: 11, day: 22)
        #expect(DateMirror.decide(here: mom, written: written, there: moved, gone: false) == .pull(moved))
        // Changed here: written there.
        let edited = DateMirror.Face(title: "妈生日", month: 11, day: 20)
        #expect(DateMirror.decide(here: edited, written: written, there: mom, gone: false) == .update)
        // Changed on both sides: 逐日's wins.
        #expect(DateMirror.decide(here: edited, written: written, there: moved, gone: false) == .update)
        // Deleted on the phone while unchanged here: deleted here.
        #expect(DateMirror.decide(here: mom, written: written, there: nil, gone: true) == .deleteHere)
        // Deleted there but changed here since: written again.
        #expect(DateMirror.decide(here: edited, written: written, there: nil, gone: true) == .create)
        // Not found where it was looked for, though the event still exists: rewritten in place, never deleted here.
        #expect(DateMirror.decide(here: mom, written: written, there: nil, gone: false) == .update)
    }

    @Test func aBirthdayContactsAlreadyShowsIsNotWrittenTwice() {
        #expect(DateMirror.inContacts("lzl生日", contacts: ["LZL’s Birthday"]))
        #expect(DateMirror.inContacts("Mom's birthday", contacts: ["Mom’s Birthday", "Ann’s Birthday"]))
        #expect(!DateMirror.inContacts("妈生日", contacts: ["Ann’s Birthday"]))
        #expect(!DateMirror.inContacts("生日", contacts: ["Ann’s Birthday"]))
        #expect(!DateMirror.inContacts("结婚纪念日", contacts: []))
    }
}
