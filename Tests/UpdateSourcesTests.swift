import Foundation
import Testing
@testable import ASMOCore

struct UpdateSourcesTests {
    let sum = String(repeating: "ab", count: 32)
    let other = String(repeating: "cd", count: 32)

    func github(_ version: String) -> UpdateListing {
        UpdateSources.github(Data("""
        {"tag_name": "v\(version)", "html_url": "https://github.com/realAllenSong/ASMO/releases/tag/v\(version)",
         "body": "notes", "assets": [
           {"browser_download_url": "https://github.com/realAllenSong/ASMO/releases/download/v\(version)/ASMO-v\(version)-macOS.zip"}]}
        """.utf8))!
    }

    func r2(_ version: String, sha: String? = nil) -> UpdateListing {
        UpdateSources.r2(Data("""
        {"version": "\(version)", "tag": "v\(version)", "html_url": "https://github.com/realAllenSong/ASMO/releases/tag/v\(version)",
         "assets": {"ASMO-v\(version)-macOS.zip": {"url": "https://dl.entropinia.com/asmo/v\(version)/ASMO-v\(version)-macOS.zip",
           "size": 1, "sha256": "\(sha ?? sum)"}}}
        """.utf8))!
    }

    func modelscope(_ version: String, sha: String? = nil) -> UpdateListing {
        UpdateSources.modelscope(Data("""
        {"tag": "v\(version)", "source": "https://github.com/realAllenSong/ASMO/releases/tag/v\(version)",
         "assets": {"ASMO-v\(version)-macOS.zip": {
           "url": "https://modelscope.cn/models/oulasong/ASMO-Releases/resolve/master/v\(version)/ASMO-v\(version)-macOS.zip",
           "size": 1, "sha256": "\(sha ?? sum)"}}}
        """.utf8))!
    }

    @Test func readsEachSource() {
        #expect(github("2.15").version == "2.15")
        #expect(github("2.15").sha256 == nil)
        #expect(github("2.15").notes == "notes")
        #expect(r2("2.15").zip.host == "dl.entropinia.com")
        #expect(r2("2.15").sha256 == sum)
        let ms = modelscope("2.15")
        #expect(ms.version == "2.15")
        #expect(ms.source == .modelscope)
        #expect(ms.page?.absoluteString == "https://github.com/realAllenSong/ASMO/releases/tag/v2.15")
    }

    @Test func rejectsFilesOnOtherHosts() {
        let elsewhere = Data("""
        {"tag": "v9.0", "assets": {"ASMO-v9.0-macOS.zip": {"url": "https://evil.example/ASMO-v9.0-macOS.zip", "sha256": "\(sum)"}}}
        """.utf8)
        #expect(UpdateSources.modelscope(elsewhere) == nil)
        #expect(UpdateSources.r2(elsewhere) == nil)
        let otherRepo = Data("""
        {"tag": "v9.0", "assets": {"ASMO-v9.0-macOS.zip": {
          "url": "https://modelscope.cn/models/someone/Else/resolve/master/v9.0/ASMO-v9.0-macOS.zip", "sha256": "\(sum)"}}}
        """.utf8)
        #expect(UpdateSources.modelscope(otherRepo) == nil)
        let plainHTTP = Data("""
        {"version": "9.0", "assets": {"ASMO-v9.0-macOS.zip": {"url": "http://dl.entropinia.com/asmo/v9.0/ASMO-v9.0-macOS.zip"}}}
        """.utf8)
        #expect(UpdateSources.r2(plainHTTP) == nil)
    }

    @Test func modelscopeNeedsAChecksum() {
        let noSum = Data("""
        {"tag": "v2.15", "assets": {"ASMO-v2.15-macOS.zip": {
          "url": "https://modelscope.cn/models/oulasong/ASMO-Releases/resolve/master/v2.15/ASMO-v2.15-macOS.zip"}}}
        """.utf8)
        #expect(UpdateSources.modelscope(noSum) == nil)
        #expect(UpdateSources.modelscope(Data("not json".utf8)) == nil)
    }

    @Test func mainlandChinaTriesModelScopeFirst() {
        let pick = UpdateSources.pick([github("2.15"), r2("2.15"), modelscope("2.15")], inMainlandChina: true)!
        #expect(pick.downloads.map(\.source) == [.modelscope, .r2, .github])
        // GitHub publishes no checksum: it's held to the mirrors'.
        #expect(pick.downloads.allSatisfy { $0.sha256 == sum })
        #expect(pick.notes == "notes")
    }

    @Test func elsewhereGitHubFirstModelScopeLast() {
        let pick = UpdateSources.pick([modelscope("2.15"), r2("2.15"), github("2.15")], inMainlandChina: false)!
        #expect(pick.downloads.map(\.source) == [.github, .r2, .modelscope])
        #expect(pick.downloads[0].sha256 == sum)
    }

    @Test func aMirrorThatIsBehindNeverHidesANewerRelease() {
        // In China ModelScope still lists 2.14 while GitHub and R2 have 2.15: 2.15, from R2 first.
        let china = UpdateSources.pick([modelscope("2.14"), r2("2.15"), github("2.15")], inMainlandChina: true)!
        #expect(china.version == "2.15")
        #expect(china.downloads.map(\.source) == [.r2, .github])
        // Both mirrors behind: GitHub's newer version, without a checksum (the signature check still applies).
        let both = UpdateSources.pick([modelscope("2.14", sha: other), r2("2.14", sha: other), github("2.15")],
                                      inMainlandChina: true)!
        #expect(both.version == "2.15")
        #expect(both.downloads.map(\.source) == [.github])
        #expect(both.downloads[0].sha256 == nil)
        // GitHub unreachable from China: the mirrors still deliver.
        let noGitHub = UpdateSources.pick([r2("2.15"), modelscope("2.15")], inMainlandChina: true)!
        #expect(noGitHub.downloads.map(\.source) == [.modelscope, .r2])
        #expect(noGitHub.page.absoluteString == "https://github.com/realAllenSong/ASMO/releases/tag/v2.15")
    }

    @Test func eachMirrorKeepsItsOwnChecksum() {
        let pick = UpdateSources.pick([r2("2.15", sha: other), modelscope("2.15"), github("2.15")], inMainlandChina: true)!
        #expect(pick.downloads.map(\.sha256) == [sum, other, sum])
    }

    @Test func nothingAnsweredMeansNoPick() {
        #expect(UpdateSources.pick([], inMainlandChina: true) == nil)
    }

    @Test func versions() {
        #expect(UpdateSources.isNewer("2.15", than: "2.9"))
        #expect(!UpdateSources.isNewer("2.15.0", than: "2.15"))
        #expect(!UpdateSources.isNewer("2.14", than: "2.15"))
        let pick = UpdateSources.pick([github("2.15"), r2("2.15.0")], inMainlandChina: false)!
        #expect(pick.downloads.count == 2)
    }

    @Test func region() {
        #expect(UpdateSources.traceCountry("fl=1\nip=1.2.3.4\nloc=CN\ntls=TLSv1.3\n") == "CN")
        #expect(UpdateSources.traceCountry("fl=1\nloc=US\n") == "US")
        #expect(UpdateSources.traceCountry("nothing") == nil)
        // The trace decides when it answers, whatever the time zone (a proxy abroad goes the way abroad).
        #expect(UpdateSources.inMainlandChina(traceCountry: "CN", timeZone: "America/New_York"))
        #expect(!UpdateSources.inMainlandChina(traceCountry: "US", timeZone: "Asia/Shanghai"))
        // No trace: the Mac's time zone.
        #expect(UpdateSources.inMainlandChina(traceCountry: nil, timeZone: "Asia/Shanghai"))
        #expect(UpdateSources.inMainlandChina(traceCountry: nil, timeZone: "Asia/Urumqi"))
        #expect(!UpdateSources.inMainlandChina(traceCountry: nil, timeZone: "Asia/Hong_Kong"))
        #expect(!UpdateSources.inMainlandChina(traceCountry: nil, timeZone: "America/New_York"))
    }

    @Test func aVersionThatWasRolledBackIsNotOfferedAgainButTheNextOneIs() {
        #expect(UpdateSources.shouldOffer("2.16", current: "2.15.1", rolledBack: nil))
        #expect(!UpdateSources.shouldOffer("2.16", current: "2.15.1", rolledBack: "2.16"))
        #expect(UpdateSources.shouldOffer("2.16.1", current: "2.15.1", rolledBack: "2.16"))
        #expect(!UpdateSources.shouldOffer("2.15.1", current: "2.15.1", rolledBack: nil))
    }
}
