#if os(macOS)
import AppKit
import Foundation
import Observation
import SwiftUI

/// The agent sessions as the 「Agents」 view shows them: the latest reading of the source (`rosetta sessions --json`
/// by default, see AgentBoardSource), when it was read, and what the person said they no longer need. The source is
/// run off the main thread with a time limit; a reading that fails keeps the last good one on screen.
@MainActor @Observable
final class AgentDesk {
    static let shared = AgentDesk()

    private(set) var source: AgentBoardSource?
    private(set) var board: AgentBoard?
    private(set) var readAt: Date?
    /// Why the last reading failed (nil when it worked).
    private(set) var failure: String?
    private(set) var reading = false
    /// Leftovers and questions the person said are not needed (AgentBoardSummary's keys).
    private(set) var dismissed: Set<String>
    /// Where each session on the board lives (its app), worked out once per reading.
    private(set) var places: [String: AgentSession.Place] = [:]
    /// What waits for the person that they have already seen in the tab (AgentBoardSummary.waitingKeys); the rail
    /// shows a dot only for what is new.
    private(set) var seen: Set<String>

    private let dismissedURL: URL
    private let home = FileManager.default.homeDirectoryForCurrentUser.path

    private init() {
        var name = "agents-dismissed.json"
        if ProcessInfo.processInfo.environment["ASMO_TEST_STORE"] != nil { name = "agents-dismissed-test.json" }
        dismissedURL = AppPaths.support.appendingPathComponent(name)
        dismissed = Set((try? JSONDecoder().decode([String].self, from: Data(contentsOf: dismissedURL))) ?? [])
        seen = Set(UserDefaults.standard.stringArray(forKey: Self.seenKey) ?? [])
        findSource()
    }

    private var timer: Timer?
    private var openedKey: String {
        ProcessInfo.processInfo.environment["ASMO_TEST_STORE"] != nil ? "agentsViewOpened.test" : "agentsViewOpened"
    }

    /// Called once the app is up. Once the person has opened the view, the source is read now and every five minutes,
    /// so the rail's count stays near the truth (the view itself reads every minute while it shows). Before that,
    /// nothing is run: someone who never opens the view never has the source run for them.
    func start() {
        guard timer == nil, source != nil, UserDefaults.standard.bool(forKey: openedKey) else { return }
        Task { @MainActor in await self.refresh() }
        timer = Timer.scheduledTimer(withTimeInterval: 300, repeats: true) { _ in
            Task { @MainActor in await AgentDesk.shared.refresh() }
        }
    }

    /// The view was opened: from now on it is kept fresh in the background too.
    func opened() {
        guard !UserDefaults.standard.bool(forKey: openedKey) else { return }
        UserDefaults.standard.set(true, forKey: openedKey)
        start()
    }

    /// Whether anything describes the sessions (the view is offered only then).
    var available: Bool { source != nil }

    /// Looks for the source again (after the setting changed, or Rosetta was installed).
    func findSource() {
        var found = AgentBoardSource.resolve(setting: UserDefaults.standard.string(forKey: AgentBoardSource.settingKey),
                                             environment: ProcessInfo.processInfo.environment, home: home)
        // Someone who doesn't work with agents never sees the view.
        if found?.kind == .builtin, !LocalSessionsScanner.anyRecent(home: home) { found = nil }
        if found != source {
            source = found
            board = nil
            readAt = nil
            failure = nil
        }
    }

    /// Reads the source now (one reading at a time; asking during one waits for it).
    func refresh() async {
        guard let source, !reading else { return }
        reading = true
        defer { reading = false }
        do {
            let data = try await source.read(home: home)
            let read = try AgentBoard.decode(data)
            places = Dictionary(read.sessions.map { ($0.id, AgentJumper.place($0)) }, uniquingKeysWith: { a, _ in a })
            // What finished leaves, and what is new arrives, gently.
            withAnimation(.easeInOut(duration: 0.45)) { board = read }
            readAt = .now
            failure = nil
        } catch let failure as AgentBoardSource.Failure {
            self.failure = failure.message
        } catch {
            self.failure = String(localized: "读到的不是会话列表")
        }
    }

    /// Whether hand-offs can be ticked here (the source says how).
    var canTick: Bool { board?.handoffDone != nil && board?.handoffUndo != nil }
    var canHandOff: Bool { board?.handoffAdd != nil }

    /// Ticks a hand-off off (or back on) through the source; shown at once, confirmed by the next reading. Says
    /// what went wrong, if anything.
    func toggle(_ handoff: AgentHandoff) async -> String? {
        guard let board, let i = board.handoffs.firstIndex(where: { $0.id == handoff.id }),
              let argv = AgentBoard.command(handoff.done ? board.handoffUndo : board.handoffDone, ["id": handoff.id]) else { return nil }
        self.board?.handoffs[i].done.toggle()
        do {
            _ = try await AgentBoardSource.run(argv, home: home)
        } catch {
            if let j = self.board?.handoffs.firstIndex(where: { $0.id == handoff.id }) { self.board?.handoffs[j].done = handoff.done }
            return (error as? AgentBoardSource.Failure)?.message ?? error.localizedDescription
        }
        await refresh()
        return nil
    }

    /// Leaves the person something a session left unfinished, as a hand-off under that session.
    func handOff(_ text: String, from session: AgentSession) async -> String? {
        guard let argv = AgentBoard.command(board?.handoffAdd, ["text": text, "project": AgentBoardSummary.projectName(session),
                                                                "session": "\(session.client):\(session.id)", "cwd": session.cwd,
                                                                "id": ""]) else { return nil }
        do {
            _ = try await AgentBoardSource.run(argv, home: home)
        } catch {
            return (error as? AgentBoardSource.Failure)?.message ?? error.localizedDescription
        }
        await refresh()
        return nil
    }

    private static var seenKey: String {
        ProcessInfo.processInfo.environment["ASMO_TEST_STORE"] != nil ? "agentsSeen.test" : "agentsSeen"
    }

    /// The tab showed these: the rail's dot goes until something new waits. Only what still waits is kept.
    func markSeen(_ keys: Set<String>) {
        guard keys != seen else { return }
        seen = keys
        UserDefaults.standard.set(Array(keys).sorted(), forKey: Self.seenKey)
    }

    func dismiss(_ keys: [String]) {
        dismissed.formUnion(keys)
        save()
    }

    func undismiss(_ keys: [String]) {
        dismissed.subtract(keys)
        save()
    }

    private func save() {
        // Kept to a few thousand (sessions older than the source's window never come back anyway).
        let kept = Array(dismissed.sorted().prefix(3000))
        try? JSONEncoder().encode(kept).write(to: dismissedURL, options: .atomic)
    }
}
#endif
