import Foundation

/// Two versions of a note written from the same one (yours in the editor, and another written to the file
/// meanwhile by an agent, Git or the phone), joined line by line so neither loses anything: changes in different
/// places are both kept; where both changed the same lines differently, both versions of those lines are kept,
/// yours first.
public enum TextMerge {
    public static func merge(base: String, mine: String, theirs: String) -> String {
        if mine == theirs || theirs == base { return mine }
        if mine == base { return theirs }
        let old = lines(base), a = lines(mine), b = lines(theirs)
        // In the order of the base, an insertion before a change at the same line.
        let changes = (hunks(from: old, to: a).map { Hunk(range: $0.0, lines: $0.1, mine: true) }
            + hunks(from: old, to: b).map { Hunk(range: $0.0, lines: $0.1, mine: false) })
            .sorted { ($0.range.lowerBound, $0.range.isEmpty ? 0 : 1, $0.mine ? 0 : 1) < ($1.range.lowerBound, $1.range.isEmpty ? 0 : 1, $1.mine ? 0 : 1) }
        var result: [Substring] = []
        var at = 0
        var index = 0
        while index < changes.count {
            // Changes that touch the same lines go together.
            var group = [changes[index]]
            index += 1
            while index < changes.count, group.contains(where: { overlap($0.range, changes[index].range) }) {
                group.append(changes[index])
                index += 1
            }
            let start = group.map(\.range.lowerBound).min() ?? at
            let end = group.map(\.range.upperBound).max() ?? start
            if start > at { result.append(contentsOf: old[at..<start]) }
            let ours = group.filter(\.mine), others = group.filter { !$0.mine }
            if ours.isEmpty || others.isEmpty {
                result.append(contentsOf: apply(group, to: old, in: start..<end))
            } else {
                // Both changed these lines: both versions are kept, yours first (one, when they agree).
                let mineRegion = apply(ours, to: old, in: start..<end)
                let theirRegion = apply(others, to: old, in: start..<end)
                result.append(contentsOf: mineRegion)
                if theirRegion != mineRegion { result.append(contentsOf: theirRegion) }
            }
            at = max(at, end)
        }
        result.append(contentsOf: old[at...])
        return result.joined(separator: "\n")
    }

    /// Whether two changes touch the same lines (two insertions at one place do; an insertion just before a
    /// changed line does not).
    private static func overlap(_ x: Range<Int>, _ y: Range<Int>) -> Bool {
        switch (x.isEmpty, y.isEmpty) {
        case (true, true): return x.lowerBound == y.lowerBound
        case (true, false): return y.lowerBound < x.lowerBound && x.lowerBound < y.upperBound
        case (false, true): return x.lowerBound < y.lowerBound && y.lowerBound < x.upperBound
        case (false, false): return x.lowerBound < y.upperBound && y.lowerBound < x.upperBound
        }
    }

    private struct Hunk {
        var range: Range<Int>
        var lines: [Substring]
        var mine: Bool
    }

    private static func lines(_ text: String) -> [Substring] {
        text.split(separator: "\n", omittingEmptySubsequences: false)
    }

    /// The base's lines `region` with one side's changes in it applied.
    private static func apply(_ hunks: [Hunk], to old: [Substring], in region: Range<Int>) -> [Substring] {
        var out: [Substring] = []
        var at = region.lowerBound
        for hunk in hunks.sorted(by: { $0.range.lowerBound < $1.range.lowerBound }) {
            if hunk.range.lowerBound > at { out.append(contentsOf: old[at..<hunk.range.lowerBound]) }
            out.append(contentsOf: hunk.lines)
            at = max(at, hunk.range.upperBound)
        }
        if at < region.upperBound { out.append(contentsOf: old[at..<region.upperBound]) }
        return out
    }

    /// What changed from `old` to `new`: ranges of old lines and what took their place.
    private static func hunks(from old: [Substring], to new: [Substring]) -> [(Range<Int>, [Substring])] {
        let difference = new.difference(from: old)
        var removed = Set<Int>(), inserted = Set<Int>()
        for change in difference {
            switch change {
            case .remove(let offset, _, _): removed.insert(offset)
            case .insert(let offset, _, _): inserted.insert(offset)
            }
        }
        var result: [(Range<Int>, [Substring])] = []
        var i = 0, j = 0
        while i < old.count || j < new.count {
            let changing = (i < old.count && removed.contains(i)) || (j < new.count && inserted.contains(j))
            if !changing { i += 1; j += 1; continue }
            let start = i
            var replacement: [Substring] = []
            while (i < old.count && removed.contains(i)) || (j < new.count && inserted.contains(j)) {
                if i < old.count && removed.contains(i) { i += 1 }
                if j < new.count && inserted.contains(j) { replacement.append(new[j]); j += 1 }
            }
            result.append((start..<i, replacement))
        }
        return result
    }
}
