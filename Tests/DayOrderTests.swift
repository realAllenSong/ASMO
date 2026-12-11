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
        let right = [item("a", at: 1, ids: &ids), item("b", at: 1, ids: &ids), item("c", at: 2, ids: &ids)]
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

struct PendingParentsTests {
    typealias L = PageLineShape
    @Test func plainLineWithIndentedItemsBelowIsMadeAnItemFirst() {
        // 写周报草稿 (item), Rosetta (plain), carryA and carryB (items, tabbed in under it).
        let lines = [L(isPlain: false, isItem: true, depth: 0), L(isPlain: true, isItem: false, depth: 0),
                     L(isPlain: false, isItem: true, depth: 1), L(isPlain: false, isItem: true, depth: 1)]
        #expect(PendingParents.indices(lines) == [1])
    }
    @Test func plainLinesNobodyIsIndentedUnderAreLeftAlone() {
        let lines = [L(isPlain: true, isItem: false, depth: 0), L(isPlain: false, isItem: true, depth: 0),
                     L(isPlain: true, isItem: false, depth: 1), L(isPlain: false, isItem: true, depth: 1)]
        #expect(PendingParents.indices(lines).isEmpty)
    }
}
