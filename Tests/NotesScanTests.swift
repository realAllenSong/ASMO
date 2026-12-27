import Foundation
import Testing
@testable import ASMOCore

struct NotesScanTests {
    private func folder() throws -> URL {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("asmo-notes-\(UUID().uuidString)", isDirectory: true)
        let files = ["b.md", "a.md", "Sub/c.md", "Pictures/only.png", ".obsidian/app.md", "Drawings/想法.excalidraw.md"]
        for file in files {
            let url = root.appendingPathComponent(file)
            try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            try Data("x".utf8).write(to: url)
        }
        return root
    }

    @Test func readsFoldersFirstThenNotesAndSkipsToolsAndPictureFolders() throws {
        let root = try folder()
        defer { try? FileManager.default.removeItem(at: root) }
        let scan = NotesScan.read(root)
        #expect(scan.tree.map(\.id) == ["Drawings", "Sub", "a.md", "b.md"])
        #expect(scan.tree.first?.children?.first?.name == "想法")
        #expect(Set(scan.notes.map(\.lastPathComponent)) == ["a.md", "b.md", "c.md", "想法.excalidraw.md"])
        #expect(scan.stamps.count == 4)
    }

    /// A reading that hangs (a folder on an iCloud Desktop, 35 minutes once) must not hold up the main actor, must
    /// not start a second reading beside it, and a caller waiting for it gives up in time.
    @MainActor @Test func aHungReadingNeitherBlocksNorPilesUp() async throws {
        let gate = DispatchSemaphore(value: 0)
        let reads = Counter()
        let queue = NotesScanQueue { root in
            let n = reads.increment(onMain: Thread.isMainThread)
            if n == 1 { gate.wait() }
            return NotesScan(root: root, notes: [root.appendingPathComponent("\(n).md")], started: .now)
        }
        var applied: [(Int, Bool)] = []
        queue.apply = { scan, notice in applied.append((Int(scan.notes[0].deletingPathExtension().lastPathComponent)!, notice)) }
        let root = URL(fileURLWithPath: "/tmp/notes", isDirectory: true)

        let asked = Date.now
        queue.request(root)
        queue.request(root, noticeChanges: true)
        queue.request(root)
        #expect(Date.now.timeIntervalSince(asked) < 0.5)  // asking returns at once
        #expect(await queue.settled(within: 0.2) == false)  // gives up on the hung reading
        #expect(reads.value == 1)  // no second reading beside the hung one
        #expect(applied.isEmpty)

        gate.signal()
        #expect(await queue.settled(within: 5))
        // The hung reading lands, then exactly one more for the asks made meanwhile (noticing changes, as one asked).
        #expect(reads.value == 2)
        #expect(!reads.sawMain)  // read off the main thread
        #expect(applied.map(\.0) == [1, 2])
        #expect(applied.map(\.1) == [false, true])
    }

    @MainActor @Test func aReadingOfAFolderNoLongerShownIsDropped() async throws {
        let gate = DispatchSemaphore(value: 0)
        let queue = NotesScanQueue { root in
            if root.lastPathComponent == "old" { gate.wait() }
            return NotesScan(root: root, started: .now)
        }
        var applied: [String] = []
        queue.apply = { scan, _ in applied.append(scan.root.lastPathComponent) }
        queue.request(URL(fileURLWithPath: "/tmp/old"))
        queue.request(URL(fileURLWithPath: "/tmp/new"))  // the folder changed: not held up by the old one
        #expect(await queue.settled(within: 5))
        #expect(applied == ["new"])
        gate.signal()
        try await Task.sleep(for: .milliseconds(200))
        #expect(applied == ["new"])
    }
}

private final class Counter: @unchecked Sendable {
    private let lock = NSLock()
    private var count = 0
    private var main = false
    var value: Int { lock.withLock { count } }
    var sawMain: Bool { lock.withLock { main } }
    func increment(onMain: Bool) -> Int { lock.withLock { count += 1; main = main || onMain; return count } }
}

/// Which readings of the notes folder say that something else changed a note.
struct NotesChangedElsewhereTests {
    let a = URL(fileURLWithPath: "/n/a.md"), b = URL(fileURLWithPath: "/n/b.md")
    let old = Date(timeIntervalSince1970: 100), new = Date(timeIntervalSince1970: 100.001)

    @Test(arguments: [true, false]) func aKnownNoteWithAnotherDateAlwaysCounts(_ noticeNew: Bool) {
        #expect(NotesScan.changed(from: [a: old, b: old], to: [a: new, b: old], noticeNew: noticeNew))
        #expect(NotesScan.changed(from: [a: .distantPast], to: [a: old], noticeNew: noticeNew))
        #expect(!NotesScan.changed(from: [a: old], to: [a: old], noticeNew: noticeNew))
    }

    @Test func aNoteThatCameOrWentCountsOnlyWhenLookedFor() {
        for (before, after) in [([a: old], [a: old, b: new]), ([a: old, b: old], [a: old]), ([a: old], [b: old]), ([:], [a: old])] {
            #expect(NotesScan.changed(from: before, to: after, noticeNew: true))
            #expect(!NotesScan.changed(from: before, to: after, noticeNew: false))
        }
    }
}
