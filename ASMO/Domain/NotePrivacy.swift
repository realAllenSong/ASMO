import Foundation

/// Notes agents may only read with the person's OK: those in a private folder (「个人」 by default) and any note whose
/// frontmatter says `private: true`. Reading one through `asmo` or MCP asks the person in the Agents tab first; a yes
/// opens that note for a while.
enum NotePrivacy {
    static let folders = ["个人"]
    /// How long a yes lasts.
    static let window: TimeInterval = 30 * 60

    /// `path`: the note's path inside the notes folder ("个人/账号"); `text`: its Markdown (for the frontmatter).
    static func isPrivate(path: String, text: String?, folders: [String] = folders) -> Bool {
        let parts = path.split(separator: "/").map(String.init)
        if parts.count > 1, folders.contains(parts[0]) { return true }
        guard let text, text.hasPrefix("---") else { return false }
        let head = text.dropFirst(3).components(separatedBy: "\n---").first ?? ""
        return head.split(separator: "\n").contains { line in
            let pair = line.split(separator: ":", maxSplits: 1).map { $0.trimmingCharacters(in: .whitespaces).lowercased() }
            return pair.count == 2 && pair[0] == "private" && ["true", "yes"].contains(pair[1])
        }
    }

    /// The question's id for a note.
    static func questionID(_ path: String) -> String { "privacy:" + path }

    enum Access: Equatable { case allowed, refused, ask }

    /// What an answer means now: a yes within the window lets the note be read; a no refuses; nothing, or a yes
    /// gone stale, means ask (again).
    static func access(_ question: AgentQuestion?, now: Date = .now) -> Access {
        guard let question, let answer = question.answer else { return .ask }
        // An answer holds for the window; after it, the next request asks again.
        guard now.timeIntervalSince(question.answered ?? .distantPast) < window else { return .ask }
        return answer == .yes ? .allowed : .refused
    }
}
