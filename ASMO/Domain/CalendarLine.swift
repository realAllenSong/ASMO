import Foundation

/// A calendar event's line on a day's page. The page knows its lines by id, so each line needs its own: an event that
/// lasts days has a line on every one of them. (With one id for all, the page took each for the same line on the wrong
/// day: every save deleted it and put it back somewhere else, and the page slid away under the writer.)
enum CalendarLine {
    private static let mark = "|day:"

    /// The id of `event`'s line on `day`. The day it begins has the event's own id (what was taken off the page before
    /// stays off).
    static func id(_ event: String, begins: PlanDate, on day: PlanDate) -> String {
        begins.dayOnly == day.dayOnly ? event : event + mark + day.key
    }

    /// The event a line stands for.
    static func event(of line: String) -> String {
        line.range(of: mark, options: .backwards).map { String(line[..<$0.lowerBound]) } ?? line
    }

    /// A title from outside as one line: line breaks, tabs and other control characters would make it two lines of the
    /// page, or an indented one. Nil when there is nothing to read in it.
    static func title(_ raw: String) -> String? {
        let breaks = CharacterSet.newlines.union(.controlCharacters).subtracting(joiners)
        let words = raw.components(separatedBy: breaks).map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
        let line = words.joined(separator: " ")
        return line.unicodeScalars.allSatisfy(\.properties.isDefaultIgnorableCodePoint) ? nil : line
    }

    /// Format characters that belong to the words (emoji joiners, direction marks): `controlCharacters` has them too.
    private static let joiners: CharacterSet = {
        var set = CharacterSet(charactersIn: "\u{200B}"..."\u{200F}")
        set.insert(charactersIn: "\u{202A}"..."\u{202E}")
        set.insert(charactersIn: "\u{2060}"..."\u{206F}")
        set.insert(charactersIn: "\u{00AD}\u{FEFF}")
        set.insert(charactersIn: "\u{E0001}"..."\u{E007F}")
        return set
    }()
}
