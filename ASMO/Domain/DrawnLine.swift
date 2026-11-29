import Foundation

/// The marks the day page draws in front of lines nobody writes: ✦ a birthday, anniversary or holiday, ◆ an event
/// from the person's calendars. A line that starts with one is a copy of such a line (pasted, or one whose marking was
/// lost), never something the person wrote as a to-do.
enum DrawnLine {
    static let marks: Set<Character> = ["✦", "◆"]

    /// The words after the mark, when the line starts with one (nil for anything the person wrote).
    static func copied(_ text: String) -> String? {
        let trimmed = text.trimmingCharacters(in: .whitespaces)
        guard let first = trimmed.first, marks.contains(first) else { return nil }
        return String(trimmed.dropFirst()).trimmingCharacters(in: .whitespaces)
    }
}
