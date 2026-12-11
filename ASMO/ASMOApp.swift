import SwiftData
import SwiftUI

@main
struct ASMOApp: App {
    private let storage = Result { try ASMOStore.open() }
    @State private var system = SystemPlanner()
    #if os(macOS)
    @NSApplicationDelegateAdaptor(DesktopDelegate.self) private var desktop
    #endif
    @AppStorage("desktopAppearance") private var appearance: DesktopAppearance = .light

    /// The light or dark look. Debug runs can force one (ASMO_LOOK=dark) for screenshots, without touching the setting.
    private var look: ColorScheme? {
        #if DEBUG
        switch ProcessInfo.processInfo.environment["ASMO_LOOK"] {
        case "dark": return .dark
        case "light": return .light
        default: break
        }
        #endif
        return appearance.scheme
    }

    init() {
        // 纸面 (the paper look) became the design on 2026-11-08: switch to it once; Settings can change it back.
        let defaults = UserDefaults.standard
        #if os(macOS)
        // First launch outside the sandbox: bring the settings along; reopen at once if the language changed.
        if AppPaths.moveSettingsOutOfSandbox(defaults) {
            defaults.synchronize()
            let reopen = Process()
            reopen.executableURL = URL(fileURLWithPath: "/bin/bash")
            reopen.arguments = ["-c", "while /bin/kill -0 \(ProcessInfo.processInfo.processIdentifier) 2>/dev/null; do /bin/sleep 0.1; done; /usr/bin/open '\(Bundle.main.bundlePath)'"]
            try? reopen.run()
            exit(0)
        }
        #endif
        AppLanguage.keepChineseForEarlierUsers(defaults)
        #if os(macOS)
        if !defaults.bool(forKey: "paperLookApplied") {
            defaults.set(DesktopAppearance.light.rawValue, forKey: "desktopAppearance")
            defaults.set(true, forKey: "paperLookApplied")
        }
        #else
        // iPhone follows the system's light and dark (once, over the paper look earlier builds set).
        if !defaults.bool(forKey: "phoneFollowsSystem") {
            defaults.set(DesktopAppearance.system.rawValue, forKey: "desktopAppearance")
            defaults.set(true, forKey: "phoneFollowsSystem")
        }
        #endif
        #if os(macOS)
        // Coding agents reach the app through the `asmo` command, set up for them without any typing.
        if case .success(let container) = storage {
            // A restore asked for in the last run, before anything reads the planner.
            PlannerBackup.applyPendingRestore(container)
            AgentBridge.start(container)
            // Items kept in Apple Calendar and Reminders (the 逐日 calendar and list), both ways.
            CalendarMirror.shared.start(container)
            // The planner backed up beside the notes (and with them to GitHub).
            PlannerBackup.shared.start(container)
        }
        Task.detached(priority: .utility) { AgentSetup.run() }
        Updater.shared.checkInBackground()
        #endif
    }

    var body: some Scene {
        WindowGroup(AppName.window, id: "planner") {
            switch storage {
            case .success(let container):
                PlannerView(system: system)
                    .modelContainer(container)
                    .preferredColorScheme(look)
                    #if os(macOS)
                    .frame(minWidth: 720, minHeight: 540)
                    .modifier(UpdatePrompt())
                    #endif
            case .failure(let error):
                ContentUnavailableView("无法打开待办", systemImage: "externaldrive.badge.exclamationmark",
                                       description: Text(error.localizedDescription))
            }
        }
        #if os(macOS)
        .windowStyle(.hiddenTitleBar)
        .defaultSize(width: 1400, height: 900)
        // Always open the planner window on launch, even if it was closed when the app last quit.
        .restorationBehavior(.disabled)
        .commands {
            // 编辑 › 查找: 逐日's own find bar over the page or note (⌘F, ⌘G / ⇧⌘G, ⌘E with the selection).
            CommandGroup(after: .pasteboard) {
                Divider()
                Button("查找…") { NotificationCenter.default.post(name: .asmoFind, object: PageFind.Command.open) }
                    .keyboardShortcut("f", modifiers: .command)
                Button("查找下一个") { NotificationCenter.default.post(name: .asmoFind, object: PageFind.Command.next) }
                    .keyboardShortcut("g", modifiers: .command)
                Button("查找上一个") { NotificationCenter.default.post(name: .asmoFind, object: PageFind.Command.previous) }
                    .keyboardShortcut("g", modifiers: [.command, .shift])
                Button("用所选内容查找") { NotificationCenter.default.post(name: .asmoFind, object: PageFind.Command.useSelection) }
                    .keyboardShortcut("e", modifiers: .command)
            }
            // 显示 › 放大 / 缩小 / 实际大小: the page (days and notes) drawn larger or smaller.
            CommandGroup(before: .toolbar) {
                Button("放大") { PageZoom.zoomIn() }
                    .keyboardShortcut("+", modifiers: .command)
                Button("缩小") { PageZoom.zoomOut() }
                    .keyboardShortcut("-", modifiers: .command)
                Button("实际大小") { PageZoom.reset() }
                    .keyboardShortcut("0", modifiers: .command)
                Divider()
            }
            // 设置… where macOS puts it (⌘,).
            CommandGroup(replacing: .appSettings) {
                Button("设置…") { NotificationCenter.default.post(name: .asmoSettings, object: nil) }
                    .keyboardShortcut(",", modifiers: .command)
            }
            CommandMenu(String(localized: "待办")) {
                Button("回到今天") { NotificationCenter.default.post(name: .asmoToday, object: nil) }
                    .keyboardShortcut("t", modifiers: [.command, .shift])
                Divider()
                Button("日程") { NotificationCenter.default.post(name: .asmoView, object: 0) }
                    .keyboardShortcut("1", modifiers: .command)
                Button("日历") { NotificationCenter.default.post(name: .asmoView, object: 1) }
                Button("笔记") { NotificationCenter.default.post(name: .asmoView, object: 2) }
            }
        }
        #endif
    }
}

extension Notification.Name {
    static let asmoToday = Notification.Name("ASMO.Today")
    static let asmoView = Notification.Name("ASMO.View")
    static let asmoDebugType = Notification.Name("ASMO.DebugType")
    static let asmoDebugNav = Notification.Name("ASMO.DebugNav")
    static let asmoDebugDump = Notification.Name("ASMO.DebugDump")
    static let asmoDebugImage = Notification.Name("ASMO.DebugImage")
    /// An agent is about to change / has changed a day's page (object: the day's key).
    static let asmoPageWillChange = Notification.Name("ASMO.PageWillChange")
    static let asmoPageChanged = Notification.Name("ASMO.PageChanged")
    /// A date in a note was clicked (object: the note's text view; userInfo: day, rect, jump).
    static let asmoNoteDate = Notification.Name("ASMO.NoteDate")
    /// 设置… (⌘,).
    static let asmoSettings = Notification.Name("ASMO.Settings")
}
