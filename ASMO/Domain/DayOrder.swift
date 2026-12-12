import Foundation

/// One item of a day as the page shows it: where it hangs (its parent) and what it is stamped with.
public struct DayOrderItem: Equatable, Sendable {
    public var id: UUID
    public var parent: UUID?
    /// Has a time of day: such a top-level item is placed by its time, not by the order it was written in.
    public var timed: Bool
    public var createdAt: Date
    /// Its stamp can't be changed here (a routine: one stamp for every day it shows on). The items around it are
    /// stamped to fit it instead.
    public var fixed: Bool

    public init(id: UUID, parent: UUID?, timed: Bool, createdAt: Date, fixed: Bool = false) {
        self.id = id; self.parent = parent; self.timed = timed; self.createdAt = createdAt; self.fixed = fixed
    }
}

/// The order of a day's items is their `createdAt` (untimed ones; timed top-level ones go first by time), ties
/// broken by id. A line the writer put somewhere (a new line, an item from an earlier day moved or indented under
/// a new parent, lines made bottom-up in one pass) has to carry that place in its stamp, or the page would put it
/// back by its age.
public enum DayOrder {
    /// The stamps to change so that, in `items` (the page's order), every group of siblings (the untimed top-level
    /// items, or the children of one parent) is in strictly rising stamp order. Only groups that hold a `changed`
    /// item are touched, and inside one only an item out of place moves: it goes between the item above it and the
    /// next fixed item. Items that already sit right keep their stamp.
    public static func restamp(_ items: [DayOrderItem], changed: Set<UUID>) -> [UUID: Date] {
        var groups: [UUID?: [DayOrderItem]] = [:]
        for item in items where item.parent != nil || !item.timed { groups[item.parent, default: []].append(item) }
        var result: [UUID: Date] = [:]
        for members in groups.values where members.contains(where: { changed.contains($0.id) }) {
            var previous: Date?
            for (index, member) in members.enumerated() {
                if member.fixed {
                    previous = max(previous ?? member.createdAt, member.createdAt)
                    continue
                }
                let rest = members[(index + 1)...]
                // The next fixed item it has to stay before (only one that can still be fitted under).
                let ceiling = rest.first(where: \.fixed).map(\.createdAt).flatMap { stamp in previous.map { stamp > $0 } ?? true ? stamp : nil }
                var stamp = member.createdAt
                let fits = (previous.map { stamp > $0 } ?? true) && (ceiling.map { stamp < $0 } ?? true)
                if !fits {
                    if let ceiling {
                        // Room for this one and every movable one before the ceiling.
                        let waiting = Double(rest.prefix { !$0.fixed }.count + 1)
                        let floor = previous ?? ceiling.addingTimeInterval(-waiting)
                        stamp = floor.addingTimeInterval(ceiling.timeIntervalSince(floor) / (waiting + 1))
                    } else {
                        let floor = previous!
                        let next = rest.first { $0.createdAt > floor }?.createdAt
                        stamp = next.map { $0.timeIntervalSince(floor) > 0.002 ? floor.addingTimeInterval($0.timeIntervalSince(floor) / 2) : floor.addingTimeInterval(0.001) }
                            ?? floor.addingTimeInterval(0.001)
                    }
                    result[member.id] = stamp
                }
                previous = stamp
            }
        }
        return result
    }

    /// Siblings in the order they were written (their stamps, ties by id). A timed child is not moved by its time.
    public static func written(_ a: (createdAt: Date, id: UUID), _ b: (createdAt: Date, id: UUID)) -> Bool {
        (a.createdAt, a.id.uuidString) < (b.createdAt, b.id.uuidString)
    }

    /// A day's top level: timed items by time first, then the rest as written.
    public static func topLevel(_ a: (minute: Int?, createdAt: Date, id: UUID), _ b: (minute: Int?, createdAt: Date, id: UUID)) -> Bool {
        (a.minute ?? 10_000, a.createdAt, a.id.uuidString) < (b.minute ?? 10_000, b.createdAt, b.id.uuidString)
    }

    /// A day's items as drawn, with their depth: top-level ones (no parent among `items`) by `topLevel`, each
    /// followed by its children by `written`, at any depth.
    public static func outline(_ items: [DayOrderItem], minutes: [UUID: Int]) -> [(id: UUID, depth: Int)] {
        let ids = Set(items.map(\.id))
        var children: [UUID: [DayOrderItem]] = [:]
        for item in items { if let parent = item.parent, ids.contains(parent) { children[parent, default: []].append(item) } }
        var result: [(id: UUID, depth: Int)] = []
        var seen = Set<UUID>()
        func visit(_ item: DayOrderItem, depth: Int) {
            guard seen.insert(item.id).inserted else { return }
            result.append((item.id, depth))
            for child in (children[item.id] ?? []).sorted(by: { written(($0.createdAt, $0.id), ($1.createdAt, $1.id)) }) {
                visit(child, depth: depth + 1)
            }
        }
        let top = items.filter { $0.parent.map { !ids.contains($0) } ?? true }
            .sorted { topLevel((minutes[$0.id], $0.createdAt, $0.id), (minutes[$1.id], $1.createdAt, $1.id)) }
        for item in top { visit(item, depth: 0) }
        return result
    }
}

/// One line of a day's page, as far as where it hangs goes.
public struct PageLineShape: Equatable {
    public var depth: Int
    /// A line that is (or is about to be) an item. Headings, notes, quotes, routines and calendar lines hold none.
    public var isItem: Bool
    /// Nothing written on it.
    public var isBlank: Bool
    public init(depth: Int, isItem: Bool, isBlank: Bool = false) { self.depth = depth; self.isItem = isItem; self.isBlank = isBlank }
}

/// The page is the outline: a line hangs from the nearest written line above it, in the same day, with a smaller
/// depth, whether or not that line has been saved as an item yet.
public enum PageParents {
    /// The index of the line that `index` hangs from, in `lines` (one day's lines, top to bottom). Nil at the top
    /// level, and when that nearest shallower line holds no items.
    public static func parent(of index: Int, in lines: [PageLineShape]) -> Int? {
        parent(depth: lines[index].depth, above: lines[..<index].reversed()).map { index - 1 - $0 }
    }

    /// The same, from the lines above a line of `depth`, nearest first (up to the day's start): the position in
    /// `above` of the line it hangs from.
    public static func parent(depth: Int, above: some Sequence<PageLineShape>) -> Int? {
        guard depth > 0 else { return nil }
        for (offset, line) in above.enumerated() where !line.isBlank && line.depth < depth {
            return line.isItem ? offset : nil
        }
        return nil
    }

    /// Every item line of the day, in page order, with the line it hangs from.
    public static func items(_ lines: [PageLineShape]) -> [(line: Int, parent: Int?)] {
        lines.indices.filter { lines[$0].isItem && !lines[$0].isBlank }.map { ($0, parent(of: $0, in: lines)) }
    }
}
