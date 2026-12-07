import Foundation
import Testing
@testable import ASMOCore

struct NoteImportTests {
    @Test func appleNotesHTMLBecomesMarkdown() {
        let html = """
        <div><h1>Trip</h1></div><div>Pack <b>light</b> and <i>early</i>, see <a href="https://x.com/a?b=1&amp;c=2">the list</a>.</div>
        <div><br></div>
        <ul><li>Passport</li><li>Charger<ul><li>USB-C</li></ul></li></ul>
        <ol><li>Book</li><li>Go</li></ol>
        <div><strike>old</strike> &nbsp;5 &lt; 6</div>
        <table><tr><td>Day</td><td>Place</td></tr><tr><td>1</td><td>Kyoto | Nara</td></tr></table>
        <blockquote>Said once</blockquote><pre>let x = 1
        print(x)</pre>
        """
        let md = HTMLMarkdown.convert(html)
        #expect(md.hasPrefix("# Trip\n\nPack **light** and *early*, see [the list](https://x.com/a?b=1&c=2)."))
        #expect(md.contains("- Passport\n- Charger\n  - USB-C"))
        #expect(md.contains("1. Book\n2. Go"))
        #expect(md.contains("~~old~~ 5 < 6"))
        #expect(md.contains("| Day | Place |\n| --- | --- |\n| 1 | Kyoto \\| Nara |"))
        #expect(md.contains("> Said once"))
        #expect(md.contains("```\nlet x = 1\nprint(x)\n```"))
        #expect(!md.contains("\n\n\n"))
    }

    @Test func aNoteFromNotesLosesItsRepeatedTitleAndKeepsItsPictures() {
        let png = Data([0x89, 0x50, 0x4E, 0x47]).base64EncodedString()
        let note = NoteImports.appleNote(folder: "旅行", name: "京都: 计划", body: "<div><b>京都: 计划</b></div><div>第一天</div><div><img src=\"data:image/png;base64,\(png)\"></div>",
                                         created: nil, modified: nil)
        #expect(note.title == "京都 计划")
        #expect(note.markdown == "第一天\n![](<附件/京都 计划 1.png>)")
        #expect(note.attachments["京都 计划 1.png"]?.count == 4)
        #expect(note.folder == "旅行")
    }

    @Test func anEvernoteExportBecomesNotesWithTheirResourcesAndTags() throws {
        let image = Data("not really a png".utf8)
        let hash = "a4f84feadf4cad85108478e074357b33"  // MD5 of the bytes above, as Evernote writes it
        let enex = """
        <?xml version="1.0" encoding="UTF-8"?>
        <en-export><note><title>Groceries</title>
        <content><![CDATA[<?xml version="1.0" encoding="UTF-8"?><en-note><div><en-todo checked="true"/>Milk</div><div><en-todo/>Eggs</div><en-media hash="\(hash)" type="image/png"/></en-note>]]></content>
        <created>20201231T120000Z</created><tag>home</tag><tag>weekly shop</tag>
        <resource><data encoding="base64">\(image.base64EncodedString())</data><mime>image/png</mime>
        <resource-attributes><file-name>receipt.png</file-name></resource-attributes></resource>
        </note></en-export>
        """
        let notes = try NoteImports.evernote(Data(enex.utf8))
        #expect(notes.count == 1)
        let note = try #require(notes.first)
        #expect(note.title == "Groceries")
        #expect(note.markdown.hasPrefix("#home #weekly_shop\n\n"))
        #expect(note.markdown.contains("[x] Milk") && note.markdown.contains("[ ] Eggs"))
        // The resource is found by its MD5, wherever the note shows it.
        #expect(note.attachments["receipt.png"] == image)
        #expect(note.markdown.contains("![](<附件/receipt.png>)"))
        #expect(note.created == NoteImports.enexDate("20201231T120000Z"))
    }

    @Test func aNotionExportLosesItsIdsAndKeepsItsLinks() {
        let files = ["Home 0123456789abcdef0123456789abcdef.md",
                     "Home 0123456789abcdef0123456789abcdef/Trip fedcba9876543210fedcba9876543210.md",
                     "Home 0123456789abcdef0123456789abcdef/Trip fedcba9876543210fedcba9876543210/photo.png",
                     "Home 0123456789abcdef0123456789abcdef/Books aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa.csv",
                     "Home 0123456789abcdef0123456789abcdef/Books aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa_all.csv",
                     "Notes bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb.md", "Notes cccccccccccccccccccccccccccccccc.md"]
        let plan = NotionImport.plan(files)
        #expect(plan[files[0]] == "Home.md")
        #expect(plan[files[1]] == "Home/Trip.md")
        #expect(plan[files[2]] == "Home/Trip/photo.png")
        #expect(plan[files[3]] == nil)  // the fuller _all.csv is used
        #expect(plan[files[4]] == "Home/Books.md")
        #expect(Set([plan[files[5]], plan[files[6]]]) == ["Notes.md", "Notes 2.md"])
        let page = "See [Trip](Home%200123456789abcdef0123456789abcdef/Trip%20fedcba9876543210fedcba9876543210.md) and ![](Trip%20fedcba9876543210fedcba9876543210/photo.png), [web](https://notion.so/x)."
        #expect(NotionImport.rewrite(page) == "See [Trip](<Home/Trip.md>) and ![](<Trip/photo.png>), [web](https://notion.so/x).")
    }

    @Test func aDatabaseBecomesATable() {
        let csv = "\u{FEFF}Name,Status,Notes\nDune,Read,\"Long, \"\"great\"\"\nbook\"\nEmpty,,\n"
        #expect(NotionImport.table(csv: csv, title: "Books") == """
        # Books

        | Name | Status | Notes |
        | --- | --- | --- |
        | Dune | Read | Long, "great"<br>book |
        | Empty |  |  |

        """)
    }

    @Test func claudeAndCodexSessionsAreReadFromTheirOwnFiles() throws {
        let now = Date(timeIntervalSince1970: 2_000_000_000)
        let lines = [
            #"{"type":"user","cwd":"/Users/me/Code/app","entrypoint":"claude-desktop","message":{"role":"user","content":"Fix the login"}}"#,
            #"{"type":"user","cwd":"/Users/me/Code/app","entrypoint":"claude-desktop","message":{"role":"user","content":[{"type":"tool_result","content":"ok"}]}}"#,
            #"{"type":"user","cwd":"/Users/me/Code/app","entrypoint":"claude-desktop","message":{"role":"user","content":"<command-name>/clear</command-name>"}}"#,
            #"{"type":"assistant","cwd":"/Users/me/Code/app","message":{"role":"assistant","content":[{"type":"text","text":"Done"}]}}"#,
        ]
        let claude = try #require(LocalSessions.claude(lines: lines, id: "abc", modified: now.addingTimeInterval(-30), now: now))
        #expect(claude.project == "app" && claude.doing == "Fix the login" && claude.state == .working && claude.place == .claudeDesktop)
        #expect(LocalSessions.claude(lines: lines.map { $0.replacingOccurrences(of: "claude-desktop", with: "sdk-cli") },
                                     id: "x", modified: now, now: now) == nil)
        let first = #"{"type":"session_meta","payload":{"id":"019f-1","cwd":"/Users/me/notes","originator":"Codex Desktop"}}"#
        let said = [#"{"type":"event_msg","payload":{"type":"user_message","message":"整理一下周报"}}"#]
        let codex = try #require(LocalSessions.codex(first: first, lines: said, id: "file", modified: now.addingTimeInterval(-3600), now: now))
        #expect(codex.id == "019f-1" && codex.state == .idle && codex.place == .codexDesktop && codex.doing == "整理一下周报")
        #expect(LocalSessions.codex(first: first.replacingOccurrences(of: "Codex Desktop", with: "codex_exec"), lines: said,
                                    id: "f", modified: now, now: now) == nil)
    }
}

struct NotePrivacyTests {
    @Test func privateNotesAreThoseInThePrivateFolderOrMarkedPrivate() {
        #expect(NotePrivacy.isPrivate(path: "个人/账号.md", text: "x"))
        #expect(!NotePrivacy.isPrivate(path: "个人.md", text: "x"))
        #expect(!NotePrivacy.isPrivate(path: "财务/投资和交易.md", text: "# 投资"))
        #expect(NotePrivacy.isPrivate(path: "财务/卡.md", text: "---\ntags: [x]\nprivate: true\n---\n# 卡"))
        #expect(!NotePrivacy.isPrivate(path: "财务/卡.md", text: "# 卡\nprivate: true"))  // only in the frontmatter
    }

    @Test func aYesOpensTheNoteForHalfAnHourAndANoRefusesForAsLong() {
        let now = Date(timeIntervalSince1970: 1_000_000)
        func asked(_ answer: AgentQuestion.Answer?, minutesAgo: Double) -> AgentQuestion {
            AgentQuestion(id: "privacy:个人/账号", from: "逐日", title: "t", asked: now, answer: answer,
                          answered: answer == nil ? nil : now.addingTimeInterval(-minutesAgo * 60))
        }
        #expect(NotePrivacy.access(nil, now: now) == .ask)
        #expect(NotePrivacy.access(asked(nil, minutesAgo: 0), now: now) == .ask)
        #expect(NotePrivacy.access(asked(.yes, minutesAgo: 10), now: now) == .allowed)
        #expect(NotePrivacy.access(asked(.yes, minutesAgo: 31), now: now) == .ask)
        #expect(NotePrivacy.access(asked(.no, minutesAgo: 10), now: now) == .refused)
        #expect(NotePrivacy.access(asked(.no, minutesAgo: 40), now: now) == .ask)
    }
}
