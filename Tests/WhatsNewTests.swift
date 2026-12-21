import Foundation
import Testing
@testable import ASMOCore

@Suite struct WhatsNewTests {
    let entries = [
        WhatsNew.Entry(version: "2.16", en: ["a16", "b16"], zh: ["甲16", "乙16"]),
        WhatsNew.Entry(version: "2.15.1", en: ["a151"], zh: ["甲151"]),
        WhatsNew.Entry(version: "2.15", en: ["a15", "b15", "c15", "d15"], zh: ["甲15", "乙15", "丙15", "丁15"]),
        WhatsNew.Entry(version: "2.14", en: ["a14"], zh: []),
    ]

    @Test func versionsCompareByNumberNotText() {
        #expect(WhatsNew.isNewer("2.16", than: "2.15.1"))
        #expect(WhatsNew.isNewer("2.10", than: "2.9"))
        #expect(!WhatsNew.isNewer("2.16.0", than: "2.16"))
        #expect(!WhatsNew.isNewer("2.16", than: "2.16.0"))
        #expect(WhatsNew.isNewer("v2.15.1", than: "2.15"))
        #expect(!WhatsNew.isNewer("2.15", than: "2.15.1"))
    }

    @Test func aFreshInstallRecordsQuietly() {
        let decision = WhatsNew.decide(lastSeen: nil, current: "2.16", usedBefore: false, entries: entries)
        #expect(decision.entries.isEmpty)
        #expect(decision.record == "2.16")
    }

    @Test func someoneUpdatingFromBeforeThePopupHearsOnlyAboutThisVersion() {
        let decision = WhatsNew.decide(lastSeen: nil, current: "2.16", usedBefore: true, entries: entries)
        #expect(decision.entries.map(\.version) == ["2.16"])
        #expect(decision.record == "2.16")
    }

    @Test func theSameVersionOrAnOlderOneShowsNothing() {
        let same = WhatsNew.decide(lastSeen: "2.16", current: "2.16", usedBefore: true, entries: entries)
        #expect(same.entries.isEmpty && same.record == "2.16")
        let down = WhatsNew.decide(lastSeen: "2.16", current: "2.15", usedBefore: true, entries: entries)
        #expect(down.entries.isEmpty)
        // Going back to 2.16 after trying 2.15 doesn't show 2.16 again.
        #expect(down.record == "2.16")
    }

    @Test func skippedVersionsAreCombinedNewestFirstAndCapped() {
        let decision = WhatsNew.decide(lastSeen: "2.14", current: "2.16", usedBefore: true, entries: entries)
        #expect(decision.entries.map(\.version) == ["2.16", "2.15.1", "2.15"])
        let lines = WhatsNew.lines(decision.entries, chinese: false)
        #expect(lines == ["a16", "b16", "a151", "a15", "b15", "c15"])
        #expect(lines.count == WhatsNew.maxLines)
    }

    @Test func aReleaseWithoutHighlightsShowsNothingButIsRecorded() {
        let decision = WhatsNew.decide(lastSeen: "2.16", current: "2.16.1", usedBefore: true, entries: entries)
        #expect(decision.entries.isEmpty)
        #expect(decision.record == "2.16.1")
    }

    @Test func linesComeInTheAppsLanguageWithTheOtherAsFallback() {
        #expect(WhatsNew.lines([entries[0]], chinese: true) == ["甲16", "乙16"])
        #expect(WhatsNew.lines([entries[0]], chinese: false) == ["a16", "b16"])
        #expect(WhatsNew.lines([entries[3]], chinese: true) == ["a14"])
    }

    @Test func itWaitsWhileThePersonIsBusy() {
        func can(active: Bool = true, sheet: Bool = false, focus: Bool = false, installing: Bool = false, quiet: Double = 60) -> Bool {
            WhatsNew.canShow(windowOpen: active, otherSheetOpen: sheet, focusWriting: focus, installing: installing,
                             secondsSinceTyping: quiet)
        }
        #expect(can())
        #expect(!can(focus: true))
        #expect(!can(quiet: 2))
        #expect(!can(sheet: true))
        #expect(!can(active: false))
        #expect(!can(installing: true))
        #expect(can(quiet: WhatsNew.quietSeconds))
    }

    @Test func highlightsAreReadFromTheChangelogOnly() {
        let changelog = """
        # Changelog

        ## 2.16 · 2026-12-21

        ### Highlights
        - One
        - Two

        ### Changes
        - Not this

        ## 2.15 · 2026-12-20

        - No highlights here
        """
        let read = WhatsNew.highlights(changelog: changelog)
        #expect(read.count == 1)
        #expect(read.first?.version == "2.16")
        #expect(read.first?.lines == ["One", "Two"])
        let zh = WhatsNew.highlights(changelog: "## 2.16 · x\n\n### 亮点\n- 一\n\n### 改动\n- 不要\n")
        #expect(zh.first?.lines == ["一"])
    }

    /// The app carries ASMO/Resources/WhatsNew.json; it must say what the changelogs' Highlights say
    /// (run script/whats-new.py after writing them).
    @Test func theBundledLinesMatchTheChangelogs() throws {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
        let english = try String(contentsOf: root.appendingPathComponent("CHANGELOG.md"), encoding: .utf8)
        let chinese = try String(contentsOf: root.appendingPathComponent("CHANGELOG.zh.md"), encoding: .utf8)
        let bundled = WhatsNew.decode(try Data(contentsOf: root.appendingPathComponent("ASMO/Resources/WhatsNew.json")))
        #expect(!bundled.isEmpty)
        #expect(bundled == WhatsNew.entries(english: english, chinese: chinese))
        // Every release with highlights has them in both languages.
        for entry in bundled { #expect(!entry.en.isEmpty && !entry.zh.isEmpty, "\(entry.version)") }
    }
}
