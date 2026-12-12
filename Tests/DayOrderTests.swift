import Foundation
import Testing
@testable import ASMOCore

struct DayOrderTests {
    private let base = Date(timeIntervalSince1970: 1_800_000_000)
    private func item(_ name: String, parent: String? = nil, timed: Bool = false, at seconds: Double, ids: inout [String: UUID]) -> DayOrderItem {
        func id(_ key: String) -> UUID { if let known = ids[key] { return known }; let made = UUID(); ids[key] = made; return made }
        return DayOrderItem(id: id(name), parent: parent.map(id), timed: timed, createdAt: base.addingTimeInterval(seconds))
    }
    /// The page's order after applying the stamps: top-level untimed by stamp, children by stamp under their parent.
    private func shown(_ items: [DayOrderItem], _ stamps: [UUID: Date], _ ids: [String: UUID]) -> [String] {
        let names = Dictionary(uniqueKeysWithValues: ids.map { ($1, $0) })
        let stamped = items.map { var copy = $0; copy.createdAt = stamps[$0.id] ?? $0.createdAt; return copy }
        func family(_ parent: UUID?) -> [String] {
            stamped.filter { $0.parent == parent && ($0.parent != nil || !$0.timed) }.sorted { $0.createdAt < $1.createdAt }
                .flatMap { [names[$0.id]!] + family($0.id) }
        }
        let timed = stamped.filter { $0.parent == nil && $0.timed }.map { names[$0.id]! }
        return timed + family(nil)
    }

    @Test func subtasksMadeBottomUpKeepTheOrderTheyWereWritten() {
        var ids: [String: UUID] = [:]
        // Written Rosetta, a, b, c; made bottom-up in one pass, so their stamps run backwards.
        let page = [item("Rosetta", at: 10, ids: &ids), item("a", parent: "Rosetta", at: 13, ids: &ids),
                    item("b", parent: "Rosetta", at: 12, ids: &ids), item("c", parent: "Rosetta", at: 11, ids: &ids)]
        let stamps = DayOrder.restamp(page, changed: Set(page.map(\.id)))
        #expect(shown(page, stamps, ids) == ["Rosetta", "a", "b", "c"])
    }

    @Test func untimedItemsKeepTheWrittenOrderAndOnlyTimedOnesGoFirst() {
        var ids: [String: UUID] = [:]
        let page = [item("late", timed: true, at: 50, ids: &ids), item("x", at: 3, ids: &ids), item("y", at: 2, ids: &ids),
                    item("z", at: 1, ids: &ids)]
        let stamps = DayOrder.restamp(page, changed: Set(page.map(\.id)))
        #expect(shown(page, stamps, ids) == ["late", "x", "y", "z"])
        #expect(stamps[ids["late"]!] == nil)
    }

    @Test func aCarriedItemIndentedUnderANewParentStaysThereInPlace() {
        var ids: [String: UUID] = [:]
        // "old1" and "old2" were made yesterday (older stamps); the writer put them under today's Rosetta.
        let page = [item("Rosetta", at: 100, ids: &ids), item("new", parent: "Rosetta", at: 101, ids: &ids),
                    item("old1", parent: "Rosetta", at: 1, ids: &ids), item("old2", parent: "Rosetta", at: 2, ids: &ids),
                    item("tail", parent: "Rosetta", at: 102, ids: &ids)]
        let moved: Set = [ids["old1"]!, ids["old2"]!]
        let stamps = DayOrder.restamp(page, changed: moved)
        #expect(shown(page, stamps, ids) == ["Rosetta", "new", "old1", "old2", "tail"])
        #expect(Set(stamps.keys) == moved)
    }

    @Test func aTimedSubtaskStaysUnderItsParentInWrittenOrder() {
        var ids: [String: UUID] = [:]
        let page = [item("Plan", at: 10, ids: &ids), item("call", parent: "Plan", timed: true, at: 12, ids: &ids),
                    item("write", parent: "Plan", at: 11, ids: &ids), item("other", at: 20, ids: &ids)]
        let stamps = DayOrder.restamp(page, changed: Set(page.map(\.id)))
        #expect(shown(page, stamps, ids) == ["Plan", "call", "write", "other"])
    }

    @Test func nothingMovesWhenNothingChangedOrTheOrderIsAlreadyRight() {
        var ids: [String: UUID] = [:]
        let page = [item("a", at: 5, ids: &ids), item("b", at: 1, ids: &ids)]
        #expect(DayOrder.restamp(page, changed: []).isEmpty)
        let right = [item("a", at: 1, ids: &ids), item("b", at: 1.5, ids: &ids), item("c", at: 2, ids: &ids)]
        #expect(DayOrder.restamp(right, changed: Set(right.map(\.id))).isEmpty)
    }

    // Finding 16: equal stamps are put in page order, so swapping two siblings stamped alike is kept.
    @Test func siblingsWithEqualStampsAreStampedInPageOrder() {
        var ids: [String: UUID] = [:]
        let page = [item("b", at: 1, ids: &ids), item("a", at: 1, ids: &ids), item("c", at: 2, ids: &ids)]
        let stamps = DayOrder.restamp(page, changed: [ids["a"]!])
        #expect(shown(page, stamps, ids) == ["b", "a", "c"])
        #expect(Set(stamps.keys) == [ids["a"]!])
    }

    @Test func anOlderItemPutBetweenTwoStampedAMomentApartPushesTheNextOneOn() {
        var ids: [String: UUID] = [:]
        let page = [item("A", at: 10, ids: &ids), item("X", at: 1, ids: &ids), item("B", at: 10.001, ids: &ids), item("C", at: 10.002, ids: &ids)]
        let stamps = DayOrder.restamp(page, changed: [ids["X"]!])
        #expect(shown(page, stamps, ids) == ["A", "X", "B", "C"])
        let all = page.map { stamps[$0.id] ?? $0.createdAt }
        #expect(zip(all, all.dropFirst()).allSatisfy { $0 < $1 })
    }

    // Finding 16: a routine's stamp is the same on every day, so the tasks around it are stamped to fit it.
    @Test func aTaskMovedAboveAnOlderRoutineIsStampedBeforeIt() {
        var ids: [String: UUID] = [:]
        func routine(_ name: String, at seconds: Double) -> DayOrderItem {
            var made = item(name, at: seconds, ids: &ids)
            made.fixed = true
            return made
        }
        let page = [item("task", at: 100, ids: &ids), item("task2", at: 101, ids: &ids), routine("喝水", at: 5), item("after", at: 3, ids: &ids)]
        let stamps = DayOrder.restamp(page, changed: [ids["task"]!])
        #expect(shown(page, stamps, ids) == ["task", "task2", "喝水", "after"])
        #expect(stamps[ids["喝水"]!] == nil)
        // Already right: nothing changes.
        let right = [item("r1", at: 1, ids: &ids), routine("r2", at: 2), item("r3", at: 3, ids: &ids)]
        #expect(DayOrder.restamp(right, changed: Set(right.map(\.id))).isEmpty)
    }

    @Test func aMovedItemFitsBetweenItsNeighboursWithoutMovingThem() {
        var ids: [String: UUID] = [:]
        let page = [item("a", at: 10, ids: &ids), item("moved", at: 1, ids: &ids), item("b", at: 20, ids: &ids)]
        let stamps = DayOrder.restamp(page, changed: [ids["moved"]!])
        #expect(stamps.count == 1)
        let stamp = stamps[ids["moved"]!]!
        #expect(stamp > base.addingTimeInterval(10) && stamp < base.addingTimeInterval(20))
    }
}

struct PageParentsTests {
    typealias L = PageLineShape
    private func parents(_ lines: [L]) -> [Int?] { lines.indices.map { PageParents.parent(of: $0, in: lines) } }

    @Test func linesTabbedUnderANewLineHangFromItNotFromTheItemAboveIt() {
        // Social Media (saved), Research (just typed, not saved yet), four lines tabbed under Research.
        let lines = [L(depth: 0, isItem: true), L(depth: 0, isItem: true),
                     L(depth: 1, isItem: true), L(depth: 1, isItem: true), L(depth: 1, isItem: true), L(depth: 1, isItem: true)]
        #expect(parents(lines) == [nil, nil, 1, 1, 1, 1])
        #expect(PageParents.items(lines).map(\.line) == [0, 1, 2, 3, 4, 5])
    }

    @Test func threeLevelsAndOutdentingBackToTheTop() {
        let lines = [L(depth: 0, isItem: true), L(depth: 1, isItem: true), L(depth: 2, isItem: true),
                     L(depth: 2, isItem: true), L(depth: 1, isItem: true), L(depth: 0, isItem: true), L(depth: 1, isItem: true)]
        #expect(parents(lines) == [nil, 0, 1, 1, 0, nil, 5])
    }

    @Test func blankLinesAreSkippedAndANoteHoldsNothing() {
        let lines = [L(depth: 0, isItem: true), L(depth: 0, isItem: false, isBlank: true), L(depth: 1, isItem: true),
                     L(depth: 0, isItem: false), L(depth: 1, isItem: true)]
        #expect(parents(lines) == [nil, nil, 0, nil, nil])
        // The blank line and the note are not items; every written item line is, once.
        #expect(PageParents.items(lines).map(\.line) == [0, 2, 4])
    }

    /// The day as the app draws it from the store: timed top-level items by time first, then the untimed in stamp
    /// order, each followed by its children in stamp order.
    private func drawn(_ items: [DayOrderItem], minutes: [UUID: Int], _ names: [UUID: String]) -> [String] {
        func family(_ item: DayOrderItem) -> [String] {
            [names[item.id]!] + items.filter { $0.parent == item.id }.sorted { $0.createdAt < $1.createdAt }.flatMap(family)
        }
        let top = items.filter { $0.parent == nil }
            .sorted { (minutes[$0.id] ?? 10_000, $0.createdAt) < (minutes[$1.id] ?? 10_000, $1.createdAt) }
        return top.flatMap(family)
    }

    @Test func thePageIsWhatIsStoredAndOnlyTimedTopLevelItemsGoFirst() {
        // Typed: an item carried over from yesterday, Research with a timed subtask (with a step under it) and a
        // plain one, then "14:30 开会" last.
        let titles = ["carried", "Research", "a", "15:00 call", "step", "b", "14:30 开会"]
        let shapes = [L(depth: 0, isItem: true), L(depth: 0, isItem: true), L(depth: 1, isItem: true), L(depth: 1, isItem: true),
                      L(depth: 2, isItem: true), L(depth: 1, isItem: true), L(depth: 0, isItem: true)]
        let ids = titles.map { _ in UUID() }
        let names = Dictionary(uniqueKeysWithValues: zip(ids, titles))
        let minutes = [ids[3]: 900, ids[6]: 870]
        let base = Date(timeIntervalSince1970: 1_800_000_000)
        // The carried item is a day old; the new lines are made top-down, a moment apart.
        let stamps = [base.addingTimeInterval(-86_400)] + (1...6).map { base.addingTimeInterval(Double($0)) }
        let items = PageParents.items(shapes).map { entry in
            DayOrderItem(id: ids[entry.line], parent: entry.parent.map { ids[$0] }, timed: minutes[ids[entry.line]] != nil,
                         createdAt: stamps[entry.line])
        }
        #expect(items.count == titles.count)
        #expect(items.map { $0.parent.flatMap { names[$0] } } == [nil, nil, "Research", "Research", "15:00 call", "Research", nil])
        let restamped = DayOrder.restamp(items, changed: Set(ids))
        let stored = items.map { var item = $0; item.createdAt = restamped[$0.id] ?? $0.createdAt; return item }
        #expect(drawn(stored, minutes: minutes, names) == ["14:30 开会", "carried", "Research", "a", "15:00 call", "step", "b"])
    }

    @Test func carriedItemsTabbedUnderANewLineKeepTheirPlaceUnderIt() {
        // Rosetta is new; old1 and old2 (older stamps, carried over) were tabbed under it, then "next" below.
        let titles = ["Rosetta", "old1", "old2", "next"]
        let shapes = [L(depth: 0, isItem: true), L(depth: 1, isItem: true), L(depth: 1, isItem: true), L(depth: 0, isItem: true)]
        let ids = titles.map { _ in UUID() }
        let names = Dictionary(uniqueKeysWithValues: zip(ids, titles))
        let base = Date(timeIntervalSince1970: 1_800_000_000)
        let stamps = [base.addingTimeInterval(100), base.addingTimeInterval(2), base.addingTimeInterval(1), base.addingTimeInterval(3)]
        let items = PageParents.items(shapes).map {
            DayOrderItem(id: ids[$0.line], parent: $0.parent.map { ids[$0] }, timed: false, createdAt: stamps[$0.line])
        }
        let restamped = DayOrder.restamp(items, changed: Set(ids))
        let stored = items.map { var item = $0; item.createdAt = restamped[$0.id] ?? $0.createdAt; return item }
        #expect(drawn(stored, minutes: [:], names) == ["Rosetta", "old1", "old2", "next"])
    }
}
