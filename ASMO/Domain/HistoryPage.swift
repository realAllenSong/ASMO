import Foundation

/// Imported history written into a day's page.
public enum HistoryPage {
    /// The lines of `entry` the page doesn't have yet: writing the same history twice changes nothing.
    public static func missingLines(of entry: String, in page: Set<String>) -> [String] {
        entry.components(separatedBy: .newlines).map(clean).filter { !$0.isEmpty && !page.contains($0) }
    }

    public static func lines(of page: String) -> Set<String> {
        Set(page.components(separatedBy: .newlines).map(clean)).subtracting([""])
    }

    private static func clean(_ line: String) -> String { line.trimmingCharacters(in: .whitespacesAndNewlines) }
}
