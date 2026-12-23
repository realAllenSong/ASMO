import Foundation

/// Reads where an app bundle is, by its path.
enum InstallPlace {
    /// Inside one of the Applications folders.
    static func isInstalled(_ path: String, folders: [String]) -> Bool {
        folders.contains { path.hasPrefix($0.hasSuffix("/") ? $0 : $0 + "/") }
    }

    /// The mounted disk an app was opened from ("/Volumes/逐日 2/ASMO.app" → "/Volumes/逐日 2"): nil anywhere else, and
    /// for apps deeper on an external disk, which isn't an installer to eject.
    static func volume(of path: String) -> String? {
        let parts = path.split(separator: "/", omittingEmptySubsequences: true)
        guard parts.count == 3, parts[0] == "Volumes" else { return nil }
        return "/Volumes/" + parts[1]
    }

    /// Somewhere a download lands on its way to being installed.
    static func isPassingThrough(_ path: String, home: String) -> Bool {
        path.contains("/AppTranslocation/") || volume(of: path) != nil || isDownload(path, home: home)
            || path.hasPrefix(home + "/Desktop/") && path.dropFirst((home + "/Desktop/").count).split(separator: "/").count == 1
    }

    /// In Downloads (straight there, or in the folder an unzipped download makes).
    static func isDownload(_ path: String, home: String) -> Bool {
        path.hasPrefix(home + "/Downloads/")
    }
}
