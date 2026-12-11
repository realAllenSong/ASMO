import Foundation

/// One item of a day as the page shows it: where it hangs (its parent) and what it is stamped with.
public struct DayOrderItem: Equatable, Sendable {
    public var id: UUID
    public var parent: UUID?
    /// Has a time of day: such a top-level item is placed by its time, not by the order it was written in.
    public var timed: Bool
    public var createdAt: Date

    public init(id: UUID, parent: UUID?, timed: Bool, createdAt: Date) {
        self.id = id; self.parent = parent; self.timed = timed; self.createdAt = createdAt
    }
}

/// The order of a day's items is their `createdAt` (untimed ones; timed top-level ones go first by time). A line
/// the writer put somewhere (a new line, an item from an earlier day moved or indented under a new parent, lines
/// made bottom-up in one pass) has to carry that place in its stamp, or the page would put it back by its age.
public enum DayOrder {
    /// The stamps to change so that, in `items` (the page's order), every group of siblings (the untimed top-level
    /// items, or the children of one parent) is in stamp order. Only groups that hold a `changed` item are touched,
    /// and inside one only an item stamped before the one above it moves: it goes just after it, between it and
    /// the next sibling when there is room. Items that already sit right keep their stamp.
    public static func restamp(_ items: [DayOrderItem], changed: Set<UUID>) -> [UUID: Date] {
        var groups: [UUID?: [DayOrderItem]] = [:]
        for item in items where item.parent != nil || !item.timed { groups[item.parent, default: []].append(item) }
        var result: [UUID: Date] = [:]
        for members in groups.values where members.contains(where: { changed.contains($0.id) }) {
            var previous: Date?
            for (index, member) in members.enumerated() {
                var stamp = member.createdAt
                if let previous, stamp < previous {
                    let next = members[(index + 1)...].first { $0.createdAt > previous }?.createdAt
                    stamp = next.map { $0.timeIntervalSince(previous) > 0.002 ? previous.addingTimeInterval($0.timeIntervalSince(previous) / 2) : previous.addingTimeInterval(0.001) }
                        ?? previous.addingTimeInterval(0.001)
                    result[member.id] = stamp
                }
                previous = stamp
            }
        }
        return result
    }
}
