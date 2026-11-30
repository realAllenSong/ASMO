import CryptoKit
import Foundation

/// A note brought in from another app, ready to be written as Markdown into the notes folder.
public struct ImportedNote: Equatable, Sendable {
    /// Folder inside the import's own folder ("" at its top), with "/" between levels.
    public var folder: String
    public var title: String
    public var markdown: String
    public var created: Date?
    public var modified: Date?
    /// Pictures and files the note shows, by the file name the Markdown links to (in "附件/").
    public var attachments: [String: Data]

    public init(folder: String = "", title: String, markdown: String, created: Date? = nil, modified: Date? = nil,
                attachments: [String: Data] = [:]) {
        self.folder = folder
        self.title = title
        self.markdown = markdown
        self.created = created
        self.modified = modified
        self.attachments = attachments
    }
}

public enum NoteImports {
    /// The folder pictures and files go in, beside the imported notes.
    public static let attachmentsFolder = "附件"

    /// A title made safe as a file name: no "/", ":", or other characters Finder or Obsidian trip on; not empty.
    public static func fileName(_ title: String, fallback: String = "无标题") -> String {
        let banned = CharacterSet(charactersIn: "/\\:*?\"<>|#^[]").union(.newlines).union(.controlCharacters)
        var name = title.unicodeScalars.map { banned.contains($0) ? " " : String($0) }.joined()
        while name.contains("  ") { name = name.replacingOccurrences(of: "  ", with: " ") }
        name = name.trimmingCharacters(in: .whitespaces)
        while name.hasPrefix(".") { name.removeFirst() }
        if name.count > 80 { name = String(name.prefix(80)).trimmingCharacters(in: .whitespaces) }
        return name.isEmpty ? fallback : name
    }

    /// A picture given as a data: URI → its bytes and a file extension.
    public static func dataURI(_ source: String) -> (data: Data, ext: String)? {
        guard source.hasPrefix("data:"), let comma = source.firstIndex(of: ",") else { return nil }
        let head = source[source.index(source.startIndex, offsetBy: 5)..<comma]
        guard head.hasSuffix(";base64"), let data = Data(base64Encoded: String(source[source.index(after: comma)...]),
                                                             options: .ignoreUnknownCharacters) else { return nil }
        return (data, ext(forType: String(head.dropLast(7))))
    }

    static func ext(forType type: String) -> String {
        switch type.lowercased() {
        case "image/png": "png"
        case "image/jpeg", "image/jpg": "jpg"
        case "image/gif": "gif"
        case "image/heic": "heic"
        case "image/webp": "webp"
        case "image/svg+xml": "svg"
        case "application/pdf": "pdf"
        case "audio/mpeg": "mp3"
        case "audio/x-m4a", "audio/mp4": "m4a"
        default: type.split(separator: "/").last.map(String.init) ?? "bin"
        }
    }

    // MARK: Apple Notes

    /// One note as Notes gives it: its HTML body; pictures in it as data: URIs.
    public static func appleNote(folder: String, name: String, body: String, created: Date?, modified: Date?) -> ImportedNote {
        var attachments: [String: Data] = [:]
        let title = fileName(name)
        var markdown = HTMLMarkdown.convert(body) { picture in
            guard let source = picture.source else { return nil }
            guard let (data, ext) = dataURI(source) else { return "![](\(source))" }
            let file = "\(title) \(attachments.count + 1).\(ext)"
            attachments[file] = data
            return "![](<\(attachmentsFolder)/\(file)>)"
        }
        // Notes puts the title as the first line of the body; the file name already says it.
        let lines = markdown.components(separatedBy: "\n")
        if let first = lines.first, first.replacingOccurrences(of: "#", with: "").trimmingCharacters(in: .whitespaces)
            .replacingOccurrences(of: "*", with: "") == name.trimmingCharacters(in: .whitespaces) {
            markdown = lines.dropFirst().joined(separator: "\n").trimmingCharacters(in: .newlines)
        }
        return ImportedNote(folder: folder, title: title, markdown: markdown, created: created, modified: modified,
                            attachments: attachments)
    }

    // MARK: Evernote

    /// The notes in an Evernote export (.enex): each note's ENML as Markdown, its tags as #tags, its resources
    /// (pictures, PDFs) as attachments where the note shows them.
    public static func evernote(_ data: Data, folder: String = "") throws -> [ImportedNote] {
        let reader = ENEXReader()
        let parser = XMLParser(data: data)
        parser.shouldResolveExternalEntities = false
        parser.delegate = reader
        guard parser.parse() || !reader.notes.isEmpty else {
            throw ImportFailure(message: parser.parserError?.localizedDescription ?? "Not an Evernote export.")
        }
        return reader.notes.map { raw in
            var attachments: [String: Data] = [:]
            let title = fileName(raw.title)
            let byHash = Dictionary(raw.resources.map { (Insecure.MD5.hash(data: $0.data).map { String(format: "%02x", $0) }.joined(), $0) },
                                    uniquingKeysWith: { a, _ in a })
            var markdown = HTMLMarkdown.convert(raw.content) { picture in
                guard let hash = picture.hash?.lowercased(), let resource = byHash[hash] else { return nil }
                var file = resource.fileName.map { fileName($0) } ?? "\(title) \(attachments.count + 1).\(ext(forType: resource.mime))"
                if attachments[file] != nil { file = "\(attachments.count + 1) " + file }
                attachments[file] = resource.data
                let link = "<\(attachmentsFolder)/\(file)>"
                return resource.mime.hasPrefix("image/") ? "![](\(link))" : "[\(file)](\(link))"
            }
            if !raw.tags.isEmpty {
                let tags = raw.tags.map { "#" + $0.replacingOccurrences(of: " ", with: "_") }.joined(separator: " ")
                markdown = tags + "\n\n" + markdown
            }
            if let source = raw.sourceURL, !source.isEmpty { markdown += "\n\n来源：<\(source)>" }
            return ImportedNote(folder: folder, title: title, markdown: markdown, created: raw.created, modified: raw.updated,
                                attachments: attachments)
        }
    }

    public struct ImportFailure: LocalizedError, Equatable {
        public let message: String
        public var errorDescription: String? { message }
    }

    /// "20201231T120000Z", Evernote's dates.
    static func enexDate(_ text: String) -> Date? {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone(identifier: "UTC")
        formatter.dateFormat = "yyyyMMdd'T'HHmmss'Z'"
        return formatter.date(from: text.trimmingCharacters(in: .whitespacesAndNewlines))
    }

    private final class ENEXReader: NSObject, XMLParserDelegate {
        struct Resource { var data = Data(); var mime = ""; var fileName: String? }
        struct Raw {
            var title = "", content = "", tags: [String] = [], created: Date?, updated: Date?, sourceURL: String?
            var resources: [Resource] = []
        }
        var notes: [Raw] = []
        private var note: Raw?
        private var resource: Resource?
        private var text = ""
        private var path: [String] = []

        func parser(_ parser: XMLParser, didStartElement name: String, namespaceURI: String?, qualifiedName: String?,
                    attributes: [String: String] = [:]) {
            path.append(name)
            text = ""
            if name == "note" { note = Raw() }
            if name == "resource" { resource = Resource() }
        }

        func parser(_ parser: XMLParser, foundCharacters string: String) { text += string }

        func parser(_ parser: XMLParser, foundCDATA block: Data) { text += String(decoding: block, as: UTF8.self) }

        func parser(_ parser: XMLParser, didEndElement name: String, namespaceURI: String?, qualifiedName: String?) {
            defer { _ = path.popLast() }
            switch name {
            case "title" where resource == nil: note?.title = text.trimmingCharacters(in: .whitespacesAndNewlines)
            case "content": note?.content = text
            case "tag": note?.tags.append(text.trimmingCharacters(in: .whitespacesAndNewlines))
            case "created": note?.created = NoteImports.enexDate(text)
            case "updated": note?.updated = NoteImports.enexDate(text)
            case "source-url": note?.sourceURL = text.trimmingCharacters(in: .whitespacesAndNewlines)
            case "data": resource?.data = Data(base64Encoded: text, options: .ignoreUnknownCharacters) ?? Data()
            case "mime": resource?.mime = text.trimmingCharacters(in: .whitespacesAndNewlines)
            case "file-name": resource?.fileName = text.trimmingCharacters(in: .whitespacesAndNewlines)
            case "resource":
                if let resource { note?.resources.append(resource) }
                resource = nil
            case "note":
                if let note { notes.append(note) }
                note = nil
            default: break
            }
            text = ""
        }
    }
}
