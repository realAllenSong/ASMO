import Foundation
import Testing
@testable import ASMOCore

struct PlannerBackupTests {
    private func sample() -> PlannerSnapshot {
        var snapshot = PlannerSnapshot(exportedAt: Date(timeIntervalSince1970: 1_800_000_000), device: "Test Mac")
        let parent = UUID()
        snapshot.tasks = [
            .init(id: UUID(), title: "子条", note: "", year: 2026, month: 12, day: 8, hour: nil, minute: nil, completed: false,
                  createdAt: Date(timeIntervalSinceReferenceDate: 816_407_015.133_56), importKey: nil, pendingReminder: nil, endMinute: nil,
                  calendarLinked: false, linkedEventStart: nil, sourceText: nil, carriedFrom: "2026-12-07", parentID: parent, titleStyle: "b"),
            .init(id: parent, title: "跑步 7-8", note: "慢跑", year: 2026, month: 12, day: 8, hour: 7, minute: 0, completed: true,
                  createdAt: Date(timeIntervalSince1970: 1_800_000_000), importKey: "x", pendingReminder: nil, endMinute: 480,
                  calendarLinked: true, linkedEventStart: nil, sourceText: "跑步 7-8", carriedFrom: nil, parentID: nil, titleStyle: nil)
        ]
        snapshot.dates = [.init(id: UUID(), title: "妈生日", kind: "birthday", system: "lunar", month: 7, day: 30, year: nil,
                                timeZoneID: "Asia/Shanghai", original: "", importKey: nil, alternativeMonth: 9, alternativeDay: 1)]
        snapshot.routines = [.init(id: UUID(), title: "大眼操", weekdays: "1234567", startMinute: 480, endMinute: nil,
                                   startDay: "2026-11-01", endDay: nil, order: 0, createdAt: .init(timeIntervalSince1970: 1_790_000_000), monthDay: nil)]
        snapshot.marks = [.init(routineID: snapshot.routines[0].id, dayKey: "2026-12-08", skipped: false, updatedAt: .init(timeIntervalSince1970: 1_800_000_000))]
        snapshot.pages = [.init(dayKey: "2026-12-08", updatedAt: .init(timeIntervalSince1970: 1_800_000_000), pendingRaw: nil, hasFile: true),
                          .init(dayKey: "2026-12-01", updatedAt: .init(timeIntervalSince1970: 1_799_000_000), pendingRaw: "x", hasFile: false)]
        snapshot.receipts = ["b", "a"]
        return snapshot
    }

    @Test func roundTripsEverythingAndIsStable() throws {
        var snapshot = sample()
        snapshot.sort()
        let data = try PlannerSnapshot.encoder().encode(snapshot)
        let back = try PlannerSnapshot.decoder().decode(PlannerSnapshot.self, from: data)
        #expect(back == snapshot)
        // The same planner gives the same bytes (no change, nothing to commit).
        var again = sample()
        again.tasks.reverse()
        again.pages.reverse()
        again.sort()
        again.tasks = again.tasks.map { task in var task = task; return task }
        #expect(try PlannerSnapshot.encoder().encode(again).count == data.count)
        #expect(snapshot.pages.first?.dayKey == "2026-12-01")
        #expect(snapshot.receipts == ["a", "b"])
        #expect(snapshot.counts.pages == 1)
        #expect(!snapshot.isEmpty)
    }

    /// A restored planner used to write its imported history into the pages a second time.
    @Test func restoredHistoryIsNotWrittenAgain() throws {
        var snapshot = sample()
        snapshot.archives = [.init(digest: "d1", title: "旧日程", raw: "…", defaultYear: 2024, addedAt: .init(timeIntervalSince1970: 1)),
                             .init(digest: "d2", title: "刚导入", raw: "…", defaultYear: 2025, addedAt: .init(timeIntervalSince1970: 2))]
        // A backup from before 2.17.1 doesn't say: its pages have it.
        #expect(snapshot.historyAlreadyInPages == ["d1:2024", "d2:2025"])
        var old = try #require(JSONSerialization.jsonObject(with: PlannerSnapshot.encoder().encode(snapshot)) as? [String: Any])
        old["archivesInPages"] = nil
        let back = try PlannerSnapshot.decoder().decode(PlannerSnapshot.self, from: JSONSerialization.data(withJSONObject: old))
        #expect(back.historyAlreadyInPages.count == 2)
        // One that says is taken at its word: a document imported just before the backup still gets written.
        snapshot.archivesInPages = ["d1:2024"]
        let said = try PlannerSnapshot.decoder().decode(PlannerSnapshot.self, from: PlannerSnapshot.encoder().encode(snapshot))
        #expect(said.historyAlreadyInPages == ["d1:2024"])
        // No pages at all: nothing has been written yet.
        snapshot.archivesInPages = nil
        snapshot.pages = []
        #expect(snapshot.historyAlreadyInPages.isEmpty)
    }

    @Test func writingHistoryTwiceChangesNothing() {
        let entry = "跑步 5 公里\n  买菜  \n\n"
        let first = HistoryPage.missingLines(of: entry, in: HistoryPage.lines(of: "自己写的一行\n"))
        #expect(first == ["跑步 5 公里", "买菜"])
        let page = first.joined(separator: "\n") + "\n自己写的一行\n"
        #expect(HistoryPage.missingLines(of: entry, in: HistoryPage.lines(of: page)).isEmpty)
    }

    @Test func findsTheNewestBackupInANotesFolder() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("asmo-backup-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: root) }
        for (name, time) in [("Old-Mac-1a2b", 1_700_000_000.0), ("New-Mac-3c4d", 1_800_000_000.0)] {
            let folder = root.appendingPathComponent(".asmo/\(name)")
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            var snapshot = sample()
            snapshot.exportedAt = Date(timeIntervalSince1970: time)
            snapshot.device = name
            try PlannerSnapshot.encoder().encode(snapshot).write(to: folder.appendingPathComponent("planner.json"))
        }
        // Something else in .asmo is left alone.
        try Data("x".utf8).write(to: root.appendingPathComponent(".asmo/notes.txt"))
        let found = PlannerSnapshot.backups(in: root)
        #expect(found.map(\.snapshot.device) == ["New-Mac-3c4d", "Old-Mac-1a2b"])
        #expect(PlannerSnapshot.backups(in: root.appendingPathComponent("nothing")).isEmpty)
    }

    @Test func deviceFolderNames() {
        #expect(PlannerSnapshot.deviceFolder(name: "Allen’s MacBook Pro", id: "3F2A9C00-1111") == "Allen-s-MacBook-Pro-3f2a")
        #expect(PlannerSnapshot.deviceFolder(name: "宋的 Mac", id: "") == "宋的-Mac")
        #expect(PlannerSnapshot.deviceFolder(name: "  ", id: "ab12") == "Mac-ab12")
    }

    @Test func repositoryAddresses() {
        #expect(RepoAddress.cloneURL("realAllenSong/oula-obsidian") == "https://github.com/realAllenSong/oula-obsidian.git")
        #expect(RepoAddress.cloneURL("https://github.com/realAllenSong/oula-obsidian") == "https://github.com/realAllenSong/oula-obsidian.git")
        #expect(RepoAddress.cloneURL("https://github.com/a/b/tree/main/notes") == "https://github.com/a/b.git")
        #expect(RepoAddress.cloneURL("github.com/a/b.git") == "https://github.com/a/b.git")
        #expect(RepoAddress.cloneURL("git@github.com:a/b.git") == "git@github.com:a/b.git")
        #expect(RepoAddress.cloneURL("https://gitlab.com/a/b.git") == "https://gitlab.com/a/b.git")
        #expect(RepoAddress.cloneURL("not a repo") == nil)
        #expect(RepoAddress.cloneURL("justname") == nil)
        #expect(RepoAddress.name("https://github.com/realAllenSong/oula-obsidian.git") == "oula-obsidian")
        #expect(RepoAddress.name("git@github.com:a/notes.git") == "notes")
    }

    @Test func tabsOpenBesideTheCurrentOneAndCloseToANeighbour() {
        var tabs = NoteTabList(limit: 4)
        tabs.open("a.md", after: nil)
        tabs.open("b.md", after: "a.md")
        tabs.open("c.md", after: "a.md")
        #expect(tabs.paths == ["a.md", "c.md", "b.md"])
        // Opening one already open only brings it forward.
        tabs.open("b.md", after: "c.md")
        #expect(tabs.paths == ["a.md", "c.md", "b.md"])
        // Over the limit: the one used longest ago goes.
        tabs.open("d.md", after: "b.md")
        tabs.open("e.md", after: "d.md")
        #expect(tabs.paths.count == 4)
        #expect(!tabs.paths.contains("a.md"))
        #expect(tabs.paths.last == "e.md")
        // Closing the one in front shows the one to its right, else the left.
        #expect(tabs.close("d.md", current: "d.md") == "e.md")
        #expect(tabs.close("e.md", current: "e.md") == "b.md")
        #expect(tabs.close("c.md", current: "b.md") == "b.md")
        #expect(tabs.close("b.md", current: "b.md") == nil)
        #expect(tabs.paths.isEmpty)
    }

    @Test func tabsFollowRenamesAndDeletions() {
        var tabs = NoteTabList(paths: ["a.md", "b.md", "c.md", "a.md"])
        #expect(tabs.paths == ["a.md", "b.md", "c.md"])
        tabs.rename("b.md", to: "x/b2.md")
        #expect(tabs.paths == ["a.md", "x/b2.md", "c.md"])
        tabs.rename("a.md", to: "c.md")
        #expect(tabs.paths == ["x/b2.md", "c.md"])
        tabs.keep { $0 != "c.md" }
        #expect(tabs.paths == ["x/b2.md"])
        tabs.open("y.md", after: nil)
        tabs.closeOthers("y.md")
        #expect(tabs.paths == ["y.md"])
        #expect(tabs.neighbour(of: "y.md", forward: true) == "y.md")
        #expect(NoteTabList(paths: ["a", "b", "c"]).neighbour(of: "a", forward: false) == "c")
        #expect(NoteTabList(paths: ["a", "b", "c"]).neighbour(of: nil, forward: true) == "a")
    }
}

struct BackupRankTests {
    private func backup(_ name: String, tasks: Int, at: TimeInterval) -> (folder: URL, snapshot: PlannerSnapshot) {
        var snapshot = PlannerSnapshot(exportedAt: Date(timeIntervalSince1970: at), device: name)
        snapshot.tasks = (0..<tasks).map {
            .init(id: UUID(), title: "\($0)", note: "", year: nil, month: nil, day: nil, hour: nil, minute: nil, completed: false,
                  createdAt: .distantPast, importKey: nil, pendingReminder: nil, endMinute: nil, calendarLinked: false,
                  linkedEventStart: nil, sourceText: nil, carriedFrom: nil, parentID: nil, titleStyle: nil)
        }
        return (URL(fileURLWithPath: "/" + name), snapshot)
    }

    @Test func theNewestComesFirst() {
        let ranked = PlannerSnapshot.ranked([backup("old", tasks: 90, at: 1), backup("new", tasks: 80, at: 2)])
        #expect(ranked.map(\.snapshot.device) == ["new", "old"])
    }

    @Test func aNearlyEmptyNewerOneGoesBehindTheRealOne() {
        let ranked = PlannerSnapshot.ranked([backup("again", tasks: 2, at: 3), backup("real", tasks: 200, at: 1), backup("empty", tasks: 0, at: 9)])
        #expect(ranked.map(\.snapshot.device) == ["real", "again"])
    }

    @Test func aMacSetUpAgainShowsOnceWithItsEarlierOnesBehind() {
        var now = backup("MacBook Pro (8)", tasks: 90, at: 30), other = backup("Studio", tasks: 50, at: 20)
        now.snapshot.mac = "aa"; other.snapshot.mac = "bb"
        let before = backup("MacBook Pro (8)", tasks: 90, at: 10)  // from when backups didn't say which Mac
        let macs = PlannerSnapshot.byMac(PlannerSnapshot.ranked([before, other, now]))
        #expect(macs.map(\.latest.snapshot.device) == ["MacBook Pro (8)", "Studio"])
        #expect(macs[0].earlier.map(\.snapshot.exportedAt) == [before.snapshot.exportedAt] && macs[1].earlier.isEmpty)
    }

    @Test func twoMacsWithOneNameStayTwoAndARenamedOneStaysOne() {
        var a = backup("MacBook Pro", tasks: 9, at: 3), b = backup("MacBook Pro", tasks: 9, at: 2), c = backup("Allen's Mac", tasks: 9, at: 1)
        a.snapshot.mac = "aa"; b.snapshot.mac = "bb"; c.snapshot.mac = "aa"
        let macs = PlannerSnapshot.byMac([a, b, c])
        #expect(macs.count == 2 && macs[0].earlier.map(\.snapshot.device) == ["Allen's Mac"])
    }

    @Test func thisMacsFolderIsFoundByItsIdAlsoAfterARename() {
        #expect(PlannerSnapshot.ownFolder(among: ["Studio-9999", "Old-Name-1a2b"], device: "New Name", id: "1a2bcc") == "Old-Name-1a2b")
        #expect(PlannerSnapshot.ownFolder(among: ["Old-Name-1a2b", "New-Name-1a2b"], device: "New Name", id: "1a2bcc") == "New-Name-1a2b")
        #expect(PlannerSnapshot.ownFolder(among: ["Studio-9999"], device: "New Name", id: "1a2bcc") == "New-Name-1a2b")
        // One set aside is not the folder being written.
        let aside = PlannerSnapshot.asideFolder("Mac-1a2b", exportedAt: Date(timeIntervalSince1970: 1_798_000_000))
        #expect(aside.hasPrefix("Mac-1a2b-2026") && PlannerSnapshot.ownFolder(among: [aside], device: "Mac", id: "1a2bcc") == "Mac-1a2b")
    }

    @Test func anOlderBackupThatDoesNotSayWhichMacStillOpens() throws {
        var old = PlannerSnapshot(exportedAt: .now, device: "Mac"); old.mac = "aa"; old.install = "x"
        var json = try JSONSerialization.jsonObject(with: PlannerSnapshot.encoder().encode(old)) as! [String: Any]
        json["mac"] = nil; json["install"] = nil
        let read = try PlannerSnapshot.decoder().decode(PlannerSnapshot.self, from: JSONSerialization.data(withJSONObject: json))
        #expect(read.mac == nil && read.install == nil && read.device == "Mac")
    }
}
