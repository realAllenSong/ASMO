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
     ]
    }
    """

    private var board: AgentBoard { get throws { try AgentBoard.decode(Data(sample.utf8)) } }

    @Test func readsTheSessionsContractAndSkipsWhatItCantRead() throws {
        let board = try board
        #expect(board.sessions.map(\.id) == ["d3ff75cb-b97b-43ed-81c7-72ee782db7d3", "369cfe70", "019f8cbb-adad-7713", "g-1"])
        #expect(board.days == 7)
        #expect(board.errors["cursor"] != nil)
        #expect(board.handoffTask == nil)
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
        let board = try AgentBoard.decode(Data(#"{"sessions": [{"id": "a", "client": "x", "last_active": "2026-11-28T10:00:00Z"}], "handoff_task": "For you"}"#.utf8))
        #expect(board.sessions.count == 1)
        #expect(board.sessions[0].lastActive == Date(timeIntervalSince1970: 1_795_860_000))
        #expect(board.sessions[0].clientName == "x")
        #expect(board.handoffTask == "For you")
        #expect(throws: (any Error).self) { try AgentBoard.decode(Data("not json".utf8)) }
    }

    @Test func oneListByProjectWithWhatWaitsFirstAndHandoffsUnderTheirProject() throws {
        let handoffs = [AgentHandoff(id: UUID(), title: "Restart Codex", note: "rosetta · mcp-siesta is set up"),
                        AgentHandoff(id: UUID(), title: "Pay the bill", note: "github.com/settings/billing"),
                        AgentHandoff(id: UUID(), title: "Done already", note: "Rosetta · x", done: true)]
        let summary = AgentBoardSummary(board: try board, handoffs: handoffs, other: "其他")
        // Waiting: two open hand-offs and the session asking; the ticked one doesn't count.
        #expect(summary.waitingCount == 3)
        #expect(summary.workingCount == 1)
        #expect(summary.unfinishedCount == 1)
        // Projects with something waiting first (Rosetta: a hand-off; startup-os: asking; 其他: a hand-off), then
        // the rest; within those, the order of latest activity, 其他 last.
        #expect(summary.projects.map(\.name) == ["Rosetta", "startup-os", "其他", "Codex 对话"])
        let rosetta = summary.projects[0]
        #expect(rosetta.handoffs.map(\.title) == ["Restart Codex", "Done already"])  // the note's project, any case
        #expect(rosetta.entries.map(\.session.id) == ["d3ff75cb-b97b-43ed-81c7-72ee782db7d3", "g-1"])  // working first
        #expect(summary.projects[1].entries.first?.asking == true)
        #expect(summary.projects[2].isOther && summary.projects[2].handoffs.map(\.title) == ["Pay the bill"])
        let pcot = try #require(summary.projects[3].entries.first)
        #expect(pcot.leftovers.map(\.text) == ["Log in to OpenReview", "Check every number", "Final read"])
        #expect(pcot.leftovers.map(\.replaced) == [false, true, true])
        #expect(pcot.leftovers[0].forYou)
    }

    @Test func dismissedLeftoversAndQuestionsStayGoneUntilAskedAgain() throws {
        let board = try board
        func pcot(_ dismissed: Set<String>) -> AgentBoardSummary.Entry? {
            AgentBoardSummary(board: board, handoffs: [], dismissed: dismissed).projects
                .flatMap(\.entries).first { $0.session.title == "Audio PCOT" }
        }
        let leftovers = try #require(pcot([])).leftovers
        var dismissed = Set(leftovers.prefix(2).map(\.id))
        #expect(pcot(dismissed)?.leftovers.map(\.text) == ["Final read"])
        dismissed.insert(leftovers[2].id)
        dismissed.insert(AgentBoardSummary.askKey(board.sessions[1]))
        let none = AgentBoardSummary(board: board, handoffs: [], dismissed: dismissed)
        #expect(none.unfinishedCount == 0)
        #expect(none.waitingCount == 0)
        #expect(pcot(dismissed)?.leftovers.isEmpty == true)  // the session itself still shows, under its project
        // The same session asking again later shows again.
        var later = board
        later.sessions[1].lastActive = Date(timeIntervalSince1970: 1_900_000_000)
        #expect(AgentBoardSummary(board: later, handoffs: [], dismissed: dismissed).waitingCount == 1)
    }

    @Test func aLiveSessionGoesToItsTabOrAppAndAStoppedOneIsResumedInATerminal() throws {
        let live = AgentSession(client: "claude", id: "abc", cwd: "/w", pid: 42)
        #expect(AgentJump.plan(live, host: ("com.apple.Terminal", 7), tty: "/dev/ttys004", iTermRunning: false) == .tab(.terminal, tty: "/dev/ttys004"))
        #expect(AgentJump.plan(live, host: ("com.googlecode.iterm2", 7), tty: "/dev/ttys004", iTermRunning: true) == .tab(.iTerm, tty: "/dev/ttys004"))
        #expect(AgentJump.plan(live, host: ("com.anthropic.claudefordesktop", 9), tty: nil, iTermRunning: false) == .app(pid: 9))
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
        #expect(AgentBoardSource.resolve(setting: nil, environment: [:], home: home, isExecutable: { _ in false }) == nil)
        #expect(AgentBoardSource.resolve(setting: "off", environment: [:], home: home, isExecutable: rosetta) == nil)
        #expect(AgentBoardSource.resolve(setting: "~/state/board.json", environment: [:], home: home, isExecutable: rosetta)?.kind
                == .file("/Users/me/state/board.json"))
        #expect(AgentBoardSource.resolve(setting: "my-board --json", environment: [:], home: home, isExecutable: rosetta)?.kind
                == .shell("my-board --json"))
        #expect(AgentBoardSource.resolve(setting: "my-board", environment: ["ASMO_AGENTS_SOURCE": "/tmp/fixture.json"], home: home)?.kind
                == .file("/tmp/fixture.json"))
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

struct AgentHandoffTests {
    private let today = PlanDate(year: 2026, month: 11, day: 28)

    private func item(_ title: String, parent: UUID? = nil, done: Bool = false, day: Int? = 28, created: Double = 0) -> AgentHandoff.Item {
        AgentHandoff.Item(id: UUID(), parent: parent, title: title, done: done,
                          day: day.map { PlanDate(year: 2026, month: 11, day: $0) }, created: Date(timeIntervalSince1970: created))
    }

    @Test func handoffsAreTheSubtasksOfOpenAndTodaysHandoffTasksTickedOnesKept() {
        let old = item("待你处理（agent 交接）", day: 26)
        let task = item("待你处理（agent 交接）", day: 28)
        let finished = item("待你处理（agent 交接）", done: true, day: 28, created: 5)
        let future = item("待你处理（agent 交接）", day: 30, created: 9)
        var items = [old, task, finished, future, item("买菜")]
        items.append(item("重启 Codex", parent: task.id, created: 2))
        items.append(item("实测 Spill", parent: task.id, created: 1))
        items.append(item("审 PR", parent: task.id, done: true, created: 3))
        items.append(item("旧的", parent: old.id, created: 1.5))
        items.append(item("昨天做完的", parent: finished.id, done: true, created: 6))
        #expect(AgentHandoff.task(in: items, prefix: AgentHandoff.defaultTask, today: today)?.id == task.id)
        // Every open hand-off task up to today, and today's done one; ticked ones stay, in the order added.
        let shown = AgentHandoff.today(in: items, prefix: AgentHandoff.defaultTask, today: today)
        #expect(shown.map(\.title) == ["实测 Spill", "旧的", "重启 Codex", "审 PR", "昨天做完的"])
        #expect(shown.map(\.done) == [false, false, false, true, true])
        #expect(AgentHandoff.today(in: [item("买菜")], prefix: AgentHandoff.defaultTask, today: today).isEmpty)
        #expect(AgentHandoff.today(in: items, prefix: "For you", today: today).isEmpty)
    }
}
