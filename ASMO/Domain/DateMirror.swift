import Foundation

/// Birthdays, anniversaries and other yearly dates kept in step with one yearly event each in the 逐日 calendar, so
/// they reach the phone and come back from it: a title or day changed there is taken here, a date deleted there is
/// deleted here, and the other way round. (Lunar dates fall on a different Gregorian day each year: they are still
/// written ahead one occurrence at a time, one way.)
enum DateMirror {
    /// A date as both sides see it.
    struct Face: Codable, Equatable, Sendable {
        var title: String
        var month: Int
        var day: Int
    }

    /// What was last written for a date (so a change can be told apart from a change made there).
    struct Written: Codable, Equatable, Sendable {
        var face: Face
        var identifier: String
    }

    enum Action: Equatable, Sendable {
        case none
        case create
        /// Write 逐日's date over the event.
        case update
        /// Take the event's title and day (changed on the phone or in Calendar).
        case pull(Face)
        /// The event was deleted there while the date was unchanged here: delete the date.
        case deleteHere
    }

    /// `here`: the date in 逐日; `written`: what was last written; `there`: the event as it is now (nil when there is
    /// none); `gone`: the event that was written no longer exists at all.
    static func decide(here: Face, written: Written?, there: Face?, gone: Bool) -> Action {
        guard let there else {
            guard let written else { return .create }
            if gone { return written.face == here ? .deleteHere : .create }
            return .update  // still there, though not where it was looked for: rewritten in place, never twice
        }
        if there == here { return .none }
        if let written, written.face == here, there != written.face { return .pull(there) }
        return .update
    }

    /// The person's own Birthdays calendar (from Contacts) already shows this birthday on this day: don't write a
    /// second one. `title` "妈生日" / "Mom's birthday"; `contacts` the titles of that calendar's events that day.
    static func inContacts(_ title: String, contacts: [String]) -> Bool {
        var name = title.lowercased()
        for word in ["生日", "birthday", "'s", "’s", "的"] { name = name.replacingOccurrences(of: word, with: "") }
        name = name.trimmingCharacters(in: .whitespacesAndNewlines.union(.punctuationCharacters))
        guard !name.isEmpty else { return false }
        return contacts.contains { $0.lowercased().contains(name) }
    }
}
