import Foundation

/// Reads the list of vaults Obsidian keeps (obsidian.json).
enum ObsidianList {
    static func paths(_ data: Data) -> [String] {
        guard let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let vaults = root["vaults"] as? [String: [String: Any]] else { return [] }
        var found: [(path: String, opened: Double)] = []
        for vault in vaults.values {
            guard let path = vault["path"] as? String else { continue }
            found.append((path, (vault["ts"] as? NSNumber)?.doubleValue ?? 0))
        }
        found.sort { $0.opened == $1.opened ? $0.path < $1.path : $0.opened > $1.opened }
        return found.map(\.path)
    }
}
