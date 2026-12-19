import Foundation

/// A note's permanent id, kept as `id:` in its front matter (Obsidian's properties), so a note handed to an agent
/// is still found after it is renamed or moved. A note gets one the first time its id is copied.
public enum NoteID {
    /// The id in the note's front matter, if it has one.
    public static func id(in text: String) -> String? {
        let lines = text.split(separator: "\n", omittingEmptySubsequences: false).map { $0.trimmingCharacters(in: .whitespaces) }
        guard lines.first.map({ $0.trimmingCharacters(in: CharacterSet(charactersIn: "\r")) }) == "---" else { return nil }
        for raw in lines.dropFirst() {
            let line = raw.trimmingCharacters(in: CharacterSet(charactersIn: "\r"))
            if line == "---" || line == "..." { return nil }
            guard line.hasPrefix("id:") else { continue }
            let value = line.dropFirst(3).trimmingCharacters(in: CharacterSet(charactersIn: " \"'"))
            return value.isEmpty ? nil : value
        }
        return nil
    }

    /// The note with `id` added to its front matter (made when there is none), the rest left as it is.
    public static func adding(_ id: String, to text: String) -> String {
        let lines = text.split(separator: "\n", omittingEmptySubsequences: false).map(String.init)
        let ending = lines.first?.hasSuffix("\r") == true ? "\r" : ""
        if lines.first?.trimmingCharacters(in: .whitespacesAndNewlines) == "---",
           lines.dropFirst().contains(where: { ["---", "..."].contains($0.trimmingCharacters(in: .whitespacesAndNewlines)) }) {
            return ([lines[0], "id: \(id)" + ending] + lines.dropFirst()).joined(separator: "\n")
        }
        return "---\nid: \(id)\n---\n" + text
    }

    /// A new id: ten letters and digits, without the ones easily mistaken for each other.
    public static func make() -> String {
        let alphabet = Array("abcdefghjkmnpqrstuvwxyz23456789")
        return String((0..<10).map { _ in alphabet.randomElement()! })
    }
}
