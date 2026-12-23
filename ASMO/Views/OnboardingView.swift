#if os(macOS)
import AppKit
import EventKit
import SwiftData
import SwiftUI

/// The welcome a new user goes through once (and can open again from Settings), over the whole window. One thing a
/// screen and one button: what 逐日 is, the calendars, where the notes are, a few people's birthdays. Doing the thing
/// goes on to the next screen by itself. Beside it a day fills in with what was just set up; the last button opens
/// the real one, with an example on it to try everything on (ExamplePage).
///
/// Nobody skips by accident, and nobody is stuck: a step macOS or the person said no to offers to go on without it.
struct OnboardingView: View {
    @Bindable var system: SystemPlanner
    @ObservedObject var library: NotesLibrary
    @Binding var step: Int
    let finish: () -> Void

    enum Step: Int, CaseIterable { case welcome, connect, calendars, notes, people }

    @Query(sort: \ImportantDateRecord.month) private var dates: [ImportantDateRecord]
    @Environment(\.modelContext) private var context
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// Asked macOS, and it said no (or half of it).
    @State private var refused = false
    @State private var asking = false
    @State private var vaults: [URL] = []
    @State private var picked: URL?
    /// Debug runs can open it already (ASMO_RESTORE_OPEN=1), for screenshots.
    @State private var restoring = ProcessInfo.processInfo.environment["ASMO_RESTORE_OPEN"] != nil
    @State private var fromGitHub = ProcessInfo.processInfo.environment["ASMO_RESTORE_OPEN"] != nil
    /// A folder looked in for a backup, and there was none.
    @State private var nothingIn: URL?
    /// The planner came back from a backup: only this Mac's permissions are left to set, not the notes or the birthdays.
    @State private var returned = false
    @State private var restoredSaid: String? = UserDefaults.standard.string(forKey: PlannerBackup.saidKey)
    @State private var adding: Person?
    @State private var goingOn: Task<Void, Never>?
    /// The screen that is done and goes on by itself: it shows no button, also while it fades out.
    @State private var advancing: Step?
    /// One screen is gone before the next comes: two texts never lie over each other.
    @State private var showing = true
    @State private var changing: Task<Void, Never>?
    /// Gone through before (opened again from Settings): it can be closed, and leaves the days alone.
    @State private var again = Onboarding.done

    private var theme: PlannerTheme { PlannerTheme(dark: scheme == .dark) }
    private var now: Step { Step(rawValue: step) ?? .welcome }
    private var connected: Bool { system.canReadEvents && system.canReadReminders }

    var body: some View {
        GeometryReader { space in
            let wide = space.size.width >= 1000
            HStack(spacing: 0) {
                column(height: space.size.height)
                    .frame(width: wide ? max(500, space.size.width * 0.46) : space.size.width)
                if wide {
                    DayPreview(system: system, theme: theme, step: now, connected: connected, folder: library.root?.lastPathComponent, dates: dates)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .background(theme.surface.opacity(theme.dark ? 0.5 : 0.75))
                }
            }
        }
        .background(theme.paper)
        .ignoresSafeArea()
        .foregroundStyle(theme.ink)
        .tint(theme.accent)
        .accessibilityAddTraits(.isModal)
        .overlay(alignment: .topTrailing) {
            if again {
                Button { close() } label: {
                    Image(systemName: "xmark").font(.system(size: 12, weight: .semibold)).foregroundStyle(theme.quiet)
                        .frame(width: 30, height: 30).contentShape(Rectangle())
                }
                .buttonStyle(.plain).keyboardShortcut(.cancelAction).accessibilityLabel("关闭").padding(14)
            }
        }
        .onAppear {
            picked = library.root
            returned = !again && library.root != nil && !PlannerBackup.shared.plannerIsEmpty()
        }
        // Allowed in System Settings meanwhile: on by itself.
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            guard now == .connect, refused, connected else { return }
            system.refreshCalendars()
            connectedNow()
        }
        .onDisappear { goingOn?.cancel(); changing?.cancel() }
        #if DEBUG
        .onReceive(NotificationCenter.default.publisher(for: Self.press)) { note in debugPress(note.object as? String ?? "") }
        #endif
    }

    #if DEBUG
    /// "note:onboard-press:…" (Debug): the welcome's buttons, for test runs that don't move the real mouse.
    static let press = Notification.Name("asmo.onboard.press")

    private func debugPress(_ what: String) {
        let parts = what.components(separatedBy: "|")
        switch parts[0] {
        case "main": forward()
        case "back": if let previous { go(previous) }
        case "ask": ask()
        case "return": withAnimation { restoring = true }
        case "look": lookIn(URL(fileURLWithPath: parts[1], isDirectory: true))
        case "restore":
            if let root = library.root, let found = PlannerBackup.shared.all(in: root).first {
                PlannerBackup.shared.requestRestore(from: found.folder, resumeWelcome: Step.connect.rawValue)
            }
        case "new":
            try? FileManager.default.createDirectory(at: newFolder, withIntermediateDirectories: true)
            choose(newFolder)
        case "chip": withAnimation { adding = Person(name: parts[1], typed: parts[1].isEmpty) }
        case "date": adding?.month = Int(parts[1]) ?? 1; adding?.day = Int(parts[2]) ?? 1; adding?.lunar = parts.count > 3
        case "add": add()
        case "hide": shown(parts[1]).wrappedValue = false
        default: break
        }
    }
    #endif

    // MARK: Going on

    private func go(_ next: Step) {
        goingOn?.cancel()
        goingOn = nil
        if advancing == next { advancing = nil }
        if reduceMotion { step = next.rawValue; return }
        changing?.cancel()
        withAnimation(.easeOut(duration: 0.13)) { showing = false }
        changing = Task { @MainActor in
            try? await Task.sleep(for: .seconds(0.14))
            guard !Task.isCancelled else { return }
            step = next.rawValue
            withAnimation(.smooth(duration: 0.36)) { showing = true }
        }
    }

    /// The step after this one that has something to say.
    private var following: Step? {
        switch now {
        case .welcome: .connect
        case .connect: connected && !system.calendars.isEmpty ? .calendars : (returned ? nil : .notes)
        case .calendars: returned ? nil : .notes
        case .notes: .people
        case .people: nil
        }
    }

    private var previous: Step? {
        switch now {
        case .welcome: nil
        case .connect: .welcome
        case .calendars: .connect
        case .notes: connected && !system.calendars.isEmpty ? .calendars : .connect
        case .people: .notes
        }
    }

    private func forward() { if let following { go(following) } else { close() } }

    /// Done with this screen: the check is seen for a moment, then the next one comes.
    private func goOnSoon() {
        let from = now
        goingOn?.cancel()
        advancing = from
        goingOn = Task { @MainActor in
            try? await Task.sleep(for: .seconds(0.9))
            if !Task.isCancelled, now == from { forward() }
        }
    }

    private func close() {
        goingOn?.cancel()
        UserDefaults.standard.removeObject(forKey: PlannerBackup.saidKey)
        if !again { ExamplePage.write(context, day: CaptureClock().today, calendar: connected) }
        Onboarding.finish()
        CalendarMirror.shared.schedule(after: 0.5)
        finish()
        // The first thing seen is today, at the top, whatever the window did meanwhile (the page has just got its lines).
        if !again {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) { NotificationCenter.default.post(name: .asmoToday, object: nil) }
        }
    }

    // MARK: The column

    private func column(height: CGFloat) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                if let previous {
                    Button { go(previous) } label: {
                        Image(systemName: "chevron.left").font(.system(size: 13, weight: .semibold)).foregroundStyle(theme.quiet)
                            .frame(width: 28, height: 28).contentShape(Rectangle())
                    }
                    .buttonStyle(.plain).accessibilityLabel("上一步").offset(x: -9)
                }
            }
            .frame(height: 28)
            ScrollView {
                Group {
                    switch now {
                    case .welcome: welcome
                    case .connect: connect
                    case .calendars: calendars
                    case .notes: notes
                    case .people: people
                    }
                }
                .frame(maxWidth: 430, alignment: .leading)
                .frame(maxWidth: .infinity, minHeight: max(300, height - 190), alignment: .leading)
                .id(now)
                .opacity(showing ? 1 : 0)
                .offset(y: showing ? 0 : 10)
            }
            .scrollBounceBehavior(.basedOnSize)
            .scrollIndicators(.never)
            dots
        }
        .padding(.horizontal, 64).padding(.top, 52).padding(.bottom, 40)
    }

    private var dots: some View {
        // The two calendar screens are one step to the person.
        let position = [Step.welcome: 0, .connect: 1, .calendars: 1, .notes: 2, .people: 3][now] ?? 0
        let count = returned ? 2 : 4
        return HStack(spacing: 7) {
            ForEach(0..<count, id: \.self) { index in
                Capsule().fill(index == position ? theme.accent : theme.ink.opacity(0.14)).frame(width: index == position ? 18 : 6, height: 6)
            }
        }
        .frame(height: 20)
        .animation(reduceMotion ? nil : .smooth(duration: 0.3), value: position)
        .accessibilityElement()
        .accessibilityLabel(String(localized: "第 \(position + 1) 步，共 \(count) 步"))
    }

    private func head(_ title: LocalizedStringKey, _ detail: LocalizedStringKey) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title).font(.system(size: 28, weight: .semibold)).fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
            Text(detail).font(.system(size: 14.5)).foregroundStyle(theme.quiet).lineSpacing(3).fixedSize(horizontal: false, vertical: true)
        }
    }

    /// The one button of a screen.
    private func main(_ title: LocalizedStringKey, busy: Bool = false, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 8) {
                if busy { ProgressView().controlSize(.small) }
                Text(title).font(.system(size: 14.5, weight: .semibold))
            }
            .foregroundStyle(theme.onAccent)
            .padding(.horizontal, 26).frame(minWidth: 132, minHeight: 42)
            .background(theme.accent.opacity(busy ? 0.6 : 1), in: Capsule())
            .contentShape(Capsule())
        }
        .buttonStyle(.plain).disabled(busy).keyboardShortcut(.defaultAction)
    }

    private func link(_ title: LocalizedStringKey, _ action: @escaping () -> Void) -> some View {
        Button(action: action) { Text(title).font(.system(size: 13.5, weight: .medium)).foregroundStyle(theme.quiet).contentShape(Rectangle()) }
            .buttonStyle(.plain)
    }

    private func done(_ text: String) -> some View {
        Label(text, systemImage: "checkmark.circle.fill").font(.system(size: 14.5, weight: .semibold)).foregroundStyle(theme.accent)
            .frame(height: 42).transition(.opacity)
    }

    // MARK: Welcome

    private var welcome: some View {
        VStack(alignment: .leading, spacing: 26) {
            Image("BrandMark").resizable().interpolation(.high).scaledToFit().frame(width: 64, height: 60)
            if !restoring {
                head("今天的事，写在今天这一页", "待办、日程和笔记都在一份文档里，一天接着一天往下写。花一分钟设好，就可以开始写了。")
            }
            if restoring {
                comeBack
            } else {
                main("开始") { forward() }
                link("以前用过逐日？找回原来的内容") { withAnimation(.smooth(duration: 0.25)) { restoring = true } }
            }
        }
    }

    /// Used before (this Mac or another): the notes folder has the planner's backup in it, wherever that folder is now.
    private var comeBack: some View {
        VStack(alignment: .leading, spacing: 20) {
            head("找回原来的内容", "日程的备份一直放在你的笔记文件夹里。告诉逐日它在哪，待办、每天的页面、例行和生日都会回来。")
            VStack(spacing: 10) {
                ForEach(vaults, id: \.self) { vault in
                    place("我的 Obsidian 笔记库", vault.lastPathComponent + "  " + short(vault.deletingLastPathComponent()), "books.vertical", chosen: same(vault)) { lookIn(vault) }
                }
                place("以前的「逐日笔记」文件夹", short(newFolder), "folder", chosen: same(newFolder)) { lookIn(newFolder) }
                place("在别的文件夹里…", String(localized: "移动硬盘、iCloud 云盘，或者从旧 Mac 拷过来的都行"), "externaldrive", chosen: false) {
                    pickFolder { lookIn($0) }
                }
                place("在 GitHub 上…", String(localized: "把笔记仓库下载到这台 Mac"), "arrow.down.circle", chosen: false) {
                    withAnimation(.smooth(duration: 0.25)) { fromGitHub.toggle(); nothingIn = nil }
                }
            }
            if fromGitHub {
                GitHubRestore(library: library, theme: theme, done: { _ in picked = library.root; goOnSoon() }, resumeWelcome: Step.connect.rawValue)
                BackupOffer(library: library, theme: theme, resumeWelcome: Step.connect.rawValue)
            } else if let nothingIn {
                Text("「\(nothingIn.lastPathComponent)」里没有找到日程备份。换个地方看看；只想用里面的笔记，走「我是第一次用」就能选它。")
                    .font(.system(size: 13)).foregroundStyle(theme.ink.opacity(0.8)).fixedSize(horizontal: false, vertical: true)
            } else {
                BackupOffer(library: library, theme: theme, resumeWelcome: Step.connect.rawValue)
            }
            link("我是第一次用") { withAnimation(.smooth(duration: 0.25)) { restoring = false } }
        }
        .onAppear { vaults = NotesLibrary.obsidianVaults() }
    }

    private func lookIn(_ folder: URL) {
        withAnimation(.smooth(duration: 0.25)) {
            fromGitHub = false
            guard PlannerBackup.shared.newest(in: folder) != nil else { nothingIn = folder; return }
            nothingIn = nil
            library.choose(folder)
            picked = folder
        }
    }

    // MARK: Calendar and Reminders

    private var connect: some View {
        VStack(alignment: .leading, spacing: 26) {
            // Just restored from a backup (逐日 reopened to do it): said once.
            if let restoredSaid { Text(restoredSaid).font(.system(size: 13, weight: .medium)).foregroundStyle(theme.accent).fixedSize(horizontal: false, vertical: true) }
            head("手机上也能收到提醒", "逐日用你 Mac 自带的「日历」和「提醒事项」同步。iPhone 和手表到点会响，在手机上打勾，这边也跟着完成。手机上不用装 App。")
            if connected {
                if advancing == .connect { done(String(localized: "已连上")) } else {
                    VStack(alignment: .leading, spacing: 14) {
                        done(String(localized: "已连上"))
                        main("继续") { forward() }
                    }
                }
            } else if refused {
                VStack(alignment: .leading, spacing: 14) {
                    Text("macOS 还没放行。在打开的设置里，把「日历」和「提醒事项」里的「逐日」都打开，回来会自动继续。")
                        .font(.system(size: 13)).foregroundStyle(theme.ink.opacity(0.8)).fixedSize(horizontal: false, vertical: true)
                    HStack(spacing: 20) {
                        main("打开系统设置") { openPrivacy() }
                        link("先不连，继续") { forward() }
                    }
                }
            } else {
                VStack(alignment: .leading, spacing: 14) {
                    main("连上日历和提醒事项", busy: asking) { ask() }
                    Text("macOS 会问两次，都点「允许完全访问」。").font(.system(size: 12.5)).foregroundStyle(theme.quiet)
                }
            }
        }
    }

    private func ask() {
        asking = true
        Task { @MainActor in
            defer { asking = false }
            do {
                try await system.authorizeEvents()
                try await system.authorizeReminders()
                connectedNow()
            } catch {
                withAnimation(.smooth(duration: 0.25)) { refused = true }
            }
        }
    }

    private func connectedNow() {
        refused = false
        // Nothing is written there before the welcome ends: the planner may still be coming back from a backup.
        goOnSoon()
    }

    private func openPrivacy() {
        let page = system.canReadEvents ? "Privacy_Reminders" : "Privacy_Calendars"
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?\(page)") { NSWorkspace.shared.open(url) }
    }

    // MARK: Which calendars

    private var calendars: some View {
        VStack(alignment: .leading, spacing: 24) {
            head("这些也放进日程吗", "你已有的日历可以一起显示在每一天里。只是看，逐日不会改它们。")
            VStack(alignment: .leading, spacing: 0) {
                ForEach(system.calendars) { calendar in
                    let name = calendar.title.components(separatedBy: " · ")
                    Toggle(isOn: shown(calendar.id)) {
                        HStack(spacing: 10) {
                            Text(calendar.suggestedImportant ? "✦" : "◆").font(.system(size: 13)).foregroundStyle(theme.accent)
                            Text(name.dropLast().joined(separator: " · ").isEmpty ? calendar.title : name.dropLast().joined(separator: " · "))
                                .font(.system(size: 14, weight: .medium)).lineLimit(1)
                            if name.count > 1 { Text(name.last ?? "").font(.system(size: 12)).foregroundStyle(theme.quiet).lineLimit(1) }
                            Spacer(minLength: 0)
                        }
                    }
                    .toggleStyle(.switch).controlSize(.small).frame(height: 40)
                    Rectangle().fill(theme.line).frame(height: 1)
                }
            }
            if !hasICloud {
                Text("这台 Mac 还没登录 iCloud 日历，手机上暂时收不到。在 系统设置 › Apple 账户 › iCloud 里打开「日历」和「提醒事项」就行。")
                    .font(.system(size: 12.5)).foregroundStyle(theme.quiet).fixedSize(horizontal: false, vertical: true)
            }
            main("继续") { forward() }
        }
    }

    private func shown(_ id: String) -> Binding<Bool> {
        Binding(get: { system.visibleCalendars.contains(id) }, set: { on in
            var set = system.visibleCalendars
            if on { set.insert(id) } else { set.remove(id) }
            withAnimation(reduceMotion ? nil : .smooth(duration: 0.3)) { system.visibleCalendars = set }
        })
    }

    /// An iCloud account holds calendars on this Mac (what reaches the phone).
    private var hasICloud: Bool {
        guard EventKitGate.current else { return true }
        return EKEventStore().sources.contains { $0.sourceType == .calDAV && $0.title.localizedCaseInsensitiveContains("icloud") }
    }

    // MARK: Notes

    private var newFolder: URL {
        #if DEBUG
        if ProcessInfo.processInfo.environment["ASMO_TEST_STORE"] != nil {
            return AppPaths.caches.appendingPathComponent("welcome-notes/逐日笔记", isDirectory: true)
        }
        #endif
        return FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Documents/" + String(localized: "逐日笔记"), isDirectory: true)
    }

    private var notes: some View {
        VStack(alignment: .leading, spacing: 24) {
            head("笔记放在哪里", "笔记是文件夹里普通的 Markdown 文件，永远是你的，别的 App 也能打开。")
            VStack(spacing: 10) {
                ForEach(vaults, id: \.self) { vault in
                    place("用我的 Obsidian 笔记库", vault.lastPathComponent + "  " + short(vault.deletingLastPathComponent()), "books.vertical", chosen: same(vault)) { choose(vault) }
                }
                place("新建一个笔记文件夹", short(newFolder), "folder.badge.plus", chosen: same(newFolder)) {
                    try? FileManager.default.createDirectory(at: newFolder, withIntermediateDirectories: true)
                    choose(newFolder)
                }
                let other = picked.map { root in !same(newFolder) && !vaults.contains(where: same) ? root : nil } ?? nil
                place("用一个已有的文件夹…", other.map(short) ?? String(localized: "Logseq、Bear、Typora、iA Writer 的 Markdown 文件夹都行"), "folder", chosen: other != nil) { pickFolder(choose) }
            }
            BackupOffer(library: library, theme: theme, resumeWelcome: Step.connect.rawValue)
            if picked != nil, advancing != .notes { main("继续") { forward() } }
        }
        .onAppear { vaults = NotesLibrary.obsidianVaults() }
    }

    private func same(_ folder: URL) -> Bool { picked?.standardizedFileURL.path == folder.standardizedFileURL.path }

    private func short(_ folder: URL) -> String { folder.path.replacingOccurrences(of: NSHomeDirectory(), with: "~") }

    private func place(_ title: LocalizedStringKey, _ detail: String, _ symbol: String, chosen: Bool, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 14) {
                Image(systemName: symbol).font(.system(size: 17)).foregroundStyle(theme.accent).frame(width: 24)
                VStack(alignment: .leading, spacing: 3) {
                    Text(title).font(.system(size: 14.5, weight: .semibold))
                    Text(detail).font(.system(size: 12)).foregroundStyle(theme.quiet).lineLimit(1).truncationMode(.middle)
                }
                Spacer(minLength: 0)
                if chosen { Image(systemName: "checkmark.circle.fill").font(.system(size: 17)).foregroundStyle(theme.accent) }
            }
            .padding(.horizontal, 16).frame(height: 60)
            .background(theme.field, in: RoundedRectangle(cornerRadius: 12))
            .overlay { RoundedRectangle(cornerRadius: 12).strokeBorder(chosen ? theme.accent : theme.line, lineWidth: chosen ? 1.5 : 1) }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain).accessibilityAddTraits(chosen ? .isSelected : [])
    }

    private func choose(_ folder: URL) {
        library.choose(folder)
        withAnimation(.smooth(duration: 0.2)) { picked = folder }
        // A folder with a planner backup in it: that is offered first.
        if PlannerBackup.shared.newest(in: folder) != nil, PlannerBackup.shared.plannerIsEmpty() { return }
        goOnSoon()
    }

    private func pickFolder(_ then: (URL) -> Void) {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.canCreateDirectories = true
        panel.prompt = String(localized: "用这个文件夹")
        if panel.runModal() == .OK, let url = panel.url { then(url) }
    }

    // MARK: People

    /// Someone whose birthday is being set: a name (typed only for 「其他」) and a date picked, not written.
    struct Person: Equatable {
        var name: String
        var month = Calendar.current.component(.month, from: .now)
        var day = Calendar.current.component(.day, from: .now)
        var lunar = false
        var typed = false
    }

    private var names: [String] {
        [String(localized: "妈妈"), String(localized: "爸爸"), String(localized: "另一半"), String(localized: "孩子"),
         String(localized: "奶奶"), String(localized: "爷爷"), String(localized: "外婆"), String(localized: "外公"), String(localized: "好朋友")]
    }

    private var people: some View {
        VStack(alignment: .leading, spacing: 24) {
            head("谁的生日不能忘", "点一个人，选日期就好。每年那天会出现在日程里，手机也会提醒。")
            Flow(spacing: 8) {
                ForEach(names.filter { name in !dates.contains { $0.title == Self.title(name) } }, id: \.self) { name in chip(name) }
                chip(nil)
            }
            if let person = adding { card(person).transition(.opacity.combined(with: .offset(y: -6))) }
            if !dates.isEmpty {
                VStack(alignment: .leading, spacing: 0) {
                    ForEach(dates) { record in
                        HStack(spacing: 10) {
                            Text("✦").font(.system(size: 13)).foregroundStyle(theme.accent)
                            Text(record.title).font(.system(size: 14, weight: .medium)).lineLimit(1)
                            Text(date(record)).font(.system(size: 13)).foregroundStyle(theme.quiet)
                            Spacer(minLength: 0)
                            if !again {
                                Button { remove(record) } label: {
                                    Image(systemName: "xmark").font(.system(size: 10, weight: .semibold)).foregroundStyle(theme.quiet)
                                        .frame(width: 24, height: 24).contentShape(Rectangle())
                                }
                                .buttonStyle(.plain).accessibilityLabel(String(localized: "删掉\(record.title)"))
                            }
                        }
                        .frame(height: 34)
                    }
                }
            }
            // One button, always: it says what it does.
            if adding == nil {
                VStack(alignment: .leading, spacing: 12) {
                    main("打开我的第一天") { forward() }
                    if dates.isEmpty { Text("想起谁再加也行：设置 › 生日与纪念日。").font(.system(size: 12.5)).foregroundStyle(theme.quiet) }
                }
            }
        }
    }

    private func chip(_ name: String?) -> some View {
        let on = adding.map { name == nil ? $0.typed : !$0.typed && $0.name == name } ?? false
        return Button {
            withAnimation(reduceMotion ? nil : .smooth(duration: 0.25)) {
                adding = on ? nil : Person(name: name ?? "", typed: name == nil)
            }
        } label: {
            Text(name ?? String(localized: "其他人…")).font(.system(size: 13.5, weight: .medium))
                .foregroundStyle(on ? theme.onAccent : theme.ink)
                .padding(.horizontal, 15).frame(height: 34)
                .background(on ? theme.accent : theme.field, in: Capsule())
                .overlay { if !on { Capsule().strokeBorder(theme.line) } }
                .contentShape(Capsule())
        }
        .buttonStyle(.plain).accessibilityAddTraits(on ? .isSelected : [])
    }

    private func card(_ person: Person) -> some View {
        let person = Binding(get: { adding ?? person }, set: { adding = $0 })
        let days = person.wrappedValue.lunar ? 30 : [31, 29, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31][person.wrappedValue.month - 1]
        let ready = !person.wrappedValue.name.trimmingCharacters(in: .whitespaces).isEmpty
        return VStack(alignment: .leading, spacing: 14) {
            if person.wrappedValue.typed {
                TextField("名字", text: person.name).textFieldStyle(.roundedBorder).font(.system(size: 14)).frame(width: 200)
                    .onSubmit { if ready { add() } }
            }
            HStack(spacing: 10) {
                Picker("月", selection: person.month) {
                    ForEach(1...12, id: \.self) { Text(monthName($0, lunar: person.wrappedValue.lunar)).tag($0) }
                }
                .labelsHidden().frame(width: 110)
                Picker("几号", selection: Binding(get: { min(person.wrappedValue.day, days) }, set: { person.wrappedValue.day = $0 })) {
                    ForEach(1...days, id: \.self) { Text(dayName($0, lunar: person.wrappedValue.lunar)).tag($0) }
                }
                .labelsHidden().frame(width: 90)
                if !Self.english {
                    Picker("历法", selection: person.lunar) { Text("公历").tag(false); Text("农历").tag(true) }
                        .pickerStyle(.segmented).labelsHidden().frame(width: 110)
                }
            }
            HStack(spacing: 18) {
                main("记住这天") { add() }.disabled(!ready)
                link("取消") { withAnimation(.smooth(duration: 0.2)) { adding = nil } }
            }
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(theme.field, in: RoundedRectangle(cornerRadius: 12))
        .overlay { RoundedRectangle(cornerRadius: 12).strokeBorder(theme.line) }
    }

    private static var english: Bool { Bundle.main.preferredLocalizations.first?.hasPrefix("en") == true }

    private static let englishMonths = ["January", "February", "March", "April", "May", "June", "July", "August", "September",
                                        "October", "November", "December"]

    private func monthName(_ month: Int, lunar: Bool) -> String {
        if lunar { return ["正月", "二月", "三月", "四月", "五月", "六月", "七月", "八月", "九月", "十月", "冬月", "腊月"][month - 1] }
        return Self.english ? Self.englishMonths[month - 1] : "\(month) 月"
    }

    private func dayName(_ day: Int, lunar: Bool) -> String {
        guard lunar else { return Self.english ? "\(day)" : "\(day) 日" }
        let ones = ["一", "二", "三", "四", "五", "六", "七", "八", "九", "十"]
        switch day {
        case 1...10: return "初" + ones[day - 1]
        case 11...19: return "十" + ones[day - 11]
        case 20: return "二十"
        case 21...29: return "廿" + ones[day - 21]
        default: return "三十"
        }
    }

    private func date(_ record: ImportantDateRecord) -> String {
        let lunar = record.rule.system == .lunar
        return (lunar ? String(localized: "农历") + " " : "") + monthName(record.month, lunar: lunar) + " " + dayName(record.day, lunar: lunar)
    }

    private func add() {
        guard let person = adding else { return }
        let name = person.name.trimmingCharacters(in: .whitespaces)
        guard !name.isEmpty else { return }
        let most = person.lunar ? 30 : [31, 29, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31][person.month - 1]
        let rule = ImportantDateRule(month: person.month, day: min(person.day, most), year: nil, system: person.lunar ? .lunar : .gregorian,
                                     timeZoneID: ImportantDateTimeZone.deviceID)
        withAnimation(reduceMotion ? nil : .smooth(duration: 0.3)) {
            context.insert(ImportantDateRecord(title: Self.title(name), kind: .birthday, rule: rule))
            do { try context.save(); adding = nil } catch { context.rollback() }
        }
    }

    private static func title(_ name: String) -> String { String(localized: "\(name)的生日") }

    private func remove(_ record: ImportantDateRecord) {
        withAnimation(reduceMotion ? nil : .smooth(duration: 0.25)) {
            context.delete(record)
            do { try context.save() } catch { context.rollback() }
        }
    }
}

/// The page being set up, beside the welcome: it is drawn as the days are, and each step puts its own on it.
private struct DayPreview: View {
    let system: SystemPlanner
    let theme: PlannerTheme
    let step: OnboardingView.Step
    let connected: Bool
    let folder: String?
    let dates: [ImportantDateRecord]

    private struct Row: Identifiable { let id: String; var mark = "•"; var time: String?; let text: String; var quiet = false; var note: String? }

    var body: some View {
        let clock = CaptureClock()
        let today = clock.today
        _ = system.calendarRevision
        let events = connected ? system.events(from: today, through: clock.offset(days: 13) ?? today, clock: clock) : []
        let here = events.filter { PlanDate.from($0.start, calendar: clock.calendar) == today }.prefix(3)
        let later = events.first { PlanDate.from($0.start, calendar: clock.calendar) > today }
        return VStack(alignment: .leading, spacing: 0) {
            day(today, label: String(localized: "今天"), rows: Self.ordered(here.map(row) + [
                Row(id: "a", time: "09:30", text: String(localized: "和小林对一下方案"), note: folder == nil ? nil : String(localized: "方案笔记")),
                Row(id: "b", text: String(localized: "交水电费")),
                Row(id: "c", text: String(localized: "想想周末去哪儿")),
            ]))
            if let later { day(PlanDate.from(later.start, calendar: clock.calendar), label: nil, rows: [row(later)]) }
            ForEach(dates.prefix(4)) { record in
                day(PlanDate(year: today.year, month: record.month, day: record.day), label: record.rule.system == .lunar ? String(localized: "农历") : nil,
                    rows: [Row(id: "x", mark: "✦", text: record.title)])
            }
        }
        .padding(.vertical, 14)
        .frame(maxWidth: 500)
        .background(theme.sheet, in: RoundedRectangle(cornerRadius: 14))
        .overlay { RoundedRectangle(cornerRadius: 14).strokeBorder(theme.line) }
        .shadow(color: .black.opacity(theme.dark ? 0.3 : 0.07), radius: 30, y: 14)
        .padding(40)
        .animation(.smooth(duration: 0.4), value: dates.count)
        .animation(.smooth(duration: 0.4), value: connected)
        .animation(.smooth(duration: 0.4), value: folder)
        .accessibilityHidden(true)
        .allowsHitTesting(false)
    }

    /// As the days order them: dates of the year, then by time, then the rest.
    private static func ordered(_ rows: [Row]) -> [Row] {
        rows.filter { $0.mark == "✦" } + rows.filter { $0.mark != "✦" && $0.time != nil }.sorted { $0.time! < $1.time! }
            + rows.filter { $0.mark != "✦" && $0.time == nil }
    }

    private func row(_ event: SystemEvent) -> Row {
        let clock = CaptureClock()
        let start = event.allDay ? nil : PlanDate.from(event.start, calendar: clock.calendar, includeTime: true).minuteOfDay
        return Row(id: event.id, mark: event.importantKind == nil ? "◆" : "✦", time: start.map { PlannerClockTime.label($0) }, text: event.title,
                   quiet: event.importantKind == nil)
    }

    private func day(_ date: PlanDate, label: String?, rows: [Row]) -> some View {
        HStack(alignment: .top, spacing: 0) {
            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: "\(date.month)/\(date.day ?? 1)").font(.system(size: 16, weight: .semibold).monospacedDigit())
                if let label { Text(label).font(.system(size: 11.5, weight: .medium)).opacity(0.85) }
            }
            .foregroundStyle(label == String(localized: "今天") ? theme.accent : theme.ink)
            .frame(width: 76, alignment: .leading)
            VStack(alignment: .leading, spacing: 11) {
                ForEach(rows) { row in
                    HStack(alignment: .firstTextBaseline, spacing: 7) {
                        Text(row.mark).foregroundStyle(theme.accent).frame(width: 13)
                        if let time = row.time { Text(time).fontWeight(.semibold).monospacedDigit().foregroundStyle(theme.accent) }
                        Text(row.text).foregroundStyle(row.mark == "✦" ? theme.accent : (row.quiet ? theme.quiet : theme.ink)).lineLimit(1)
                        if let note = row.note { Label(note, systemImage: "doc.text").labelStyle(.titleAndIcon).font(.system(size: 12, weight: .medium)).foregroundStyle(theme.accent).transition(.opacity) }
                    }
                    .font(.system(size: 15))
                    .transition(.opacity.combined(with: .offset(x: -8)))
                }
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 26).padding(.vertical, 15)
        .transition(.opacity)
    }
}

/// Chips, wrapped onto as many lines as they need.
private struct Flow: Layout {
    var spacing: CGFloat

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        place(subviews, width: proposal.width ?? 400).size
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        for (view, point) in zip(subviews, place(subviews, width: bounds.width).points) {
            view.place(at: CGPoint(x: bounds.minX + point.x, y: bounds.minY + point.y), proposal: .unspecified)
        }
    }

    private func place(_ subviews: Subviews, width: CGFloat) -> (points: [CGPoint], size: CGSize) {
        var points: [CGPoint] = [], x: CGFloat = 0, y: CGFloat = 0, line: CGFloat = 0, widest: CGFloat = 0
        for view in subviews {
            let size = view.sizeThatFits(.unspecified)
            if x > 0, x + size.width > width { x = 0; y += line + spacing; line = 0 }
            points.append(CGPoint(x: x, y: y))
            x += size.width + spacing
            line = max(line, size.height)
            widest = max(widest, x - spacing)
        }
        return (points, CGSize(width: widest, height: y + line))
    }
}
#endif
