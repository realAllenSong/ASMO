import Testing
@testable import ASMOCore

struct InstallPlaceTests {
    @Test func applicationsFoldersCountAsInstalled() {
        let folders = ["/Applications", "/Users/a/Applications"]
        #expect(InstallPlace.isInstalled("/Applications/ASMO.app", folders: folders))
        #expect(InstallPlace.isInstalled("/Applications/Tools/ASMO.app", folders: folders))
        #expect(InstallPlace.isInstalled("/Users/a/Applications/ASMO.app", folders: folders))
        #expect(!InstallPlace.isInstalled("/Applications Old/ASMO.app", folders: folders))
        #expect(!InstallPlace.isInstalled("/Users/a/Downloads/ASMO.app", folders: folders))
        #expect(!InstallPlace.isInstalled("/private/var/folders/x/AppTranslocation/1/d/ASMO.app", folders: folders))
    }

    @Test func onlyTheInstallersOwnDiskIsEjected() {
        #expect(InstallPlace.volume(of: "/Volumes/逐日 2/ASMO.app") == "/Volumes/逐日 2")
        #expect(InstallPlace.volume(of: "/Volumes/Backup/Apps/ASMO.app") == nil)
        #expect(InstallPlace.volume(of: "/Users/a/Downloads/ASMO.app") == nil)
    }

    @Test func onlyDownloadsAreClearedAway() {
        #expect(InstallPlace.isDownload("/Users/a/Downloads/ASMO.app", home: "/Users/a"))
        #expect(!InstallPlace.isDownload("/Users/a/Desktop/ASMO.app", home: "/Users/a"))
    }

    @Test func onlyADownloadOnItsWayIsInstalled() {
        for path in ["/Volumes/逐日/ASMO.app", "/Users/a/Downloads/ASMO.app", "/Users/a/Downloads/ASMO-v2.16-macOS/ASMO.app",
                     "/Users/a/Desktop/ASMO.app", "/private/var/folders/x/T/AppTranslocation/1/d/ASMO.app"] {
            #expect(InstallPlace.isPassingThrough(path, home: "/Users/a"), "\(path)")
        }
        for path in ["/Applications/ASMO.app", "/Users/a/Applications/ASMO.app", "/Volumes/Backup/Apps/ASMO.app",
                     "/Users/a/Desktop/ASMO/DerivedData/release/ASMO.app", "/opt/tools/ASMO.app"] {
            #expect(!InstallPlace.isPassingThrough(path, home: "/Users/a"), "\(path)")
        }
    }
}
