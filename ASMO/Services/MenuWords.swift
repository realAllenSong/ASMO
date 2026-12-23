#if os(macOS)
import AppKit

/// The menu bar after the language is chosen in the welcome. macOS and SwiftUI write it once, in the language 逐日 was
/// opened in; until the next launch its words are changed here.
@MainActor
enum MenuWords {
    private static let words: [(english: String, chinese: String)] = [
        ("About 逐日", "关于逐日"), ("Services", "服务"), ("Hide 逐日", "隐藏逐日"),
        ("Hide Others", "隐藏其他"), ("Show All", "全部显示"), ("Quit 逐日", "退出逐日"),
        ("File", "文件"), ("New 逐日 Window", "新逐日窗口"), ("Close", "关闭"),
        ("Close All", "全部关闭"), ("Edit", "编辑"), ("Undo", "撤销"),
        ("Redo", "重做"), ("Cut", "剪切"), ("Copy", "拷贝"),
        ("Paste", "粘贴"), ("Delete", "删除"), ("Select All", "全选"),
        ("Find…", "查找…"), ("Find Next", "查找下一个"), ("Find Previous", "查找上一个"),
        ("Use Selection for Find", "用所选内容查找"), ("Writing Tools", "写作工具"), ("Show Writing Tools", "显示写作工具"),
        ("Proofread", "校对"), ("Rewrite", "改写"), ("Make Friendly", "更友好"),
        ("Make Professional", "更正式"), ("Make Concise", "更简洁"), ("Summarize", "生成摘要"),
        ("Create Key Points", "创建要点"), ("Make List", "制作列表"), ("Make Table", "制作表格"),
        ("Compose…", "创作…"), ("AutoFill", "自动填充"), ("Contact…", "通讯录…"),
        ("Passwords…", "密码…"), ("Start Dictation", "开始听写"), ("Emoji & Symbols", "表情与符号"),
        ("View", "显示"), ("Zoom In", "放大"), ("Zoom Out", "缩小"),
        ("Actual Size", "实际大小"), ("To-dos", "待办"), ("Today", "回到今天"),
        ("Document", "文档"), ("Calendar", "日历"), ("Window", "窗口"),
        ("Minimize", "最小化"), ("Zoom", "缩放"), ("Bring All to Front", "前置全部窗口"),
        ("Help", "帮助"), ("逐日 Help", "逐日帮助"),
    ]

    private static var turn: [String: String] = [:]
    private static var watching = false

    static func speak(english: Bool) {
        turn = Dictionary(uniqueKeysWithValues: words.map { english ? ($0.chinese, $0.english) : ($0.english, $0.chinese) })
        write()
        guard !watching else { return }
        watching = true
        // SwiftUI writes a menu again when something it depends on changes, and macOS adds items as a menu opens.
        for name in [NSMenu.didChangeItemNotification, NSMenu.didAddItemNotification, NSMenu.didBeginTrackingNotification] {
            NotificationCenter.default.addObserver(forName: name, object: nil, queue: .main) { note in
                MainActor.assumeIsolated {
                    guard let menu = note.object as? NSMenu, inMenuBar(menu) else { return }
                    write(menu)
                }
            }
        }
    }

    private static func inMenuBar(_ menu: NSMenu) -> Bool {
        var top = menu
        while let above = top.supermenu { top = above }
        return top === NSApp.mainMenu
    }

    private static func write(_ menu: NSMenu? = nil) {
        guard let menu = menu ?? NSApp.mainMenu else { return }
        for item in menu.items {
            if let word = turn[item.title] { item.title = word }
            if let submenu = item.submenu {
                if let word = turn[submenu.title] { submenu.title = word }
                write(submenu)
            }
        }
    }
}
#endif
