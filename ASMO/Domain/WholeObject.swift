import Foundation

/// A request or an answer between the `asmo` command and the app: one JSON object. macOS now and then doesn't deliver
/// the end of a connection's writing (4 times in 73,649 requests, measured on 15.6), and a side that waits for that end
/// waits for good. So the reader stops as soon as the object is whole.
public enum WholeObject {
    public static func isWhole(_ data: Data) -> Bool {
        // Looked at only when it can be the end: a long request arrives in many pieces.
        guard let last = data.last(where: { ![0x20, 0x09, 0x0A, 0x0D].contains($0) }), last == UInt8(ascii: "}") else { return false }
        return (try? JSONSerialization.jsonObject(with: data)) is [String: Any]
    }
}
