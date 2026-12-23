import SwiftData
import SwiftUI

@main
struct ASMOApp: App {
    #if os(macOS)
    /// First, before the store opens: the update's `--asmo-selfcheck` exits here (see Updater.swap).
    private let selfCheck: Void = Updater.selfCheckIfAsked()
    /// Opened from the disk image or Downloads: it installs itself and exits here (see Installer).
    private let install: Void = Installer.offerIfNeeded()
    #endif
    private let storage = Result { try ASMOStore.open() }
    @State private var system = SystemPlanner()
    #if os(macOS)
    @NSApplicationDelegateAdaptor(DesktopDelegate.self) private var desktop
    #endif
    init() {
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
            defaults.set(true, forKey: "paperLookApplied")  // (opened before: AppLanguage and AppPaths ask)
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
        // Up and running: an update that brought this version worked (the swap stops waiting to put the old one back).
        Task { @MainActor in
            try? await Task.sleep(for: .seconds(3))
            Updater.launched()
        }
        #endif
    }

    var body: some Scene {
        WindowGroup(AppName.window, id: "planner") {
            switch storage {
            case .success(let container):
                PlannerView(system: system)
                    .modelContainer(container)
                    .inAppLanguage()
                    .preferredColorScheme(.dark)  // 逐日 has one look, the dark one (2026-12-23)
                    #if os(macOS)
                    .frame(minWidth: 720, minHeight: 540)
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
            CommandMenu(String(localized: "待办")) {
                Button("回到今天") { NotificationCenter.default.post(name: .asmoToday, object: nil) }
                    .keyboardShortcut("t", modifiers: [.command, .shift])
                Divider()
                Button("文档") { NotificationCenter.default.post(name: .asmoView, object: 0) }
                    .keyboardShortcut("1", modifiers: .command)
                Button("日历") { NotificationCenter.default.post(name: .asmoView, object: 1) }
                    .keyboardShortcut("2", modifiers: .command)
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
}
