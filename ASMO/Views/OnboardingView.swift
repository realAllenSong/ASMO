#if os(macOS)
import AppKit
import EventKit
import SwiftData
import SwiftUI

/// The welcome a new user goes through once (and can open again from Settings), over the whole window. One question a
/// screen, and answering it goes on by itself: the language, then new here or back. Someone new connects the
/// calendars, says where the notes are and adds a few birthdays; someone back says where their backup is and picks one.
/// Beside it a day fills in with what was just set up; the last button opens
/// the real one, with an example on it to try everything on (ExamplePage).
///
/// Nobody skips by accident, and nobody is stuck: a step macOS or the person said no to offers to go on without it.
struct OnboardingView: View {
    @Bindable var system: SystemPlanner
    @ObservedObject var library: NotesLibrary
    @Binding var step: Int
    let finish: () -> Void

    enum Step: Int, CaseIterable { case language, used, connect, calendars, notes, people, source, backups }

    @Query(sort: \ImportantDateRecord.month) private var dates: [ImportantDateRecord]
    @Environment(\.modelContext) private var context
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// Asked macOS, and it said no (or half of it).
    @State private var refused = false
    @State private var asking = false
    @State private var vaults: [URL] = []
    @State private var picked: URL?
    @State private var fromGitHub = false
    /// Where a backup was looked for, what was there, and the one to bring back.
    @State private var looked: URL?
    @State private var found: [(folder: URL, snapshot: PlannerSnapshot)] = []
    /// The same Macs' earlier ones, shown when asked for.
    @State private var earlier: [(folder: URL, snapshot: PlannerSnapshot)] = []
    @State private var showsEarlier = false
    @State private var chosen: URL?
    @State private var cameFrom = Step.source
    @State private var bringing = false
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
    /// The next screen, before it slides in.
    @State private var arriving = false
    /// Going back: screens move the other way.
    @State private var backwards = false
    @State private var changing: Task<Void, Never>?
    /// Gone through before (opened again from Settings): it can be closed, and leaves the days alone.
    @State private var again = Onboarding.done

    private var theme: PlannerTheme { PlannerTheme(dark: scheme == .dark) }
    private var now: Step { Step(rawValue: step) ?? .language }
    private var connected: Bool { system.canReadEvents && system.canReadReminders }

    var body: some View {
        GeometryReader { space in
            let wide = space.size.width >= 1000
            HStack(spacing: 0) {
                column(height: space.size.height)
                    .frame(width: wide ? max(500, space.size.width * 0.46) : space.size.width)
                if wide {
                    ZStack { DayPreview(system: system, theme: theme, step: now, connected: connected, folder: library.root?.lastPathComponent, dates: dates)
                        .id(AppLanguage.spoken.changes)  // in another language: the old words fade into the new
                        .transition(.opacity)
                    }
                        .animation(reduceMotion ? nil : .smooth(duration: 0.38), value: AppLanguage.spoken.changes)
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
        .inAppLanguage(atOnce: true)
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
        case "back": if let previous { go(previous, back: true) }
        case "speak": speak(parts[1] == "en" ? .english : .chinese)
        case "used": go(.source)
        case "github": withAnimation { fromGitHub = true }
        case "ask": ask()
        case "look": lookIn(URL(fileURLWithPath: parts[1], isDirectory: true))
        case "restore": bringBack()
        case "earlier": withAnimation(.smooth(duration: 0.25)) { showsEarlier = true }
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

    /// `between` runs while neither screen shows.
    private func go(_ next: Step, back: Bool = false, between: (() -> Void)? = nil) {
        backwards = back
        goingOn?.cancel()
        goingOn = nil
        if advancing == next { advancing = nil }
        if reduceMotion { between?(); step = next.rawValue; return }
        changing?.cancel()
        withAnimation(.easeOut(duration: 0.13)) { showing = false }
        changing = Task { @MainActor in
            try? await Task.sleep(for: .seconds(0.14))
            guard !Task.isCancelled else { return }
            between?()
            step = next.rawValue
            arriving = true
            withAnimation(.smooth(duration: 0.38)) { showing = true; arriving = false }
        }
    }

    /// The step after this one that has something to say.
    private var following: Step? {
        switch now {
        case .language: .used
        case .used: .connect
        case .source, .backups: nil
        case .connect: connected && !system.calendars.isEmpty ? .calendars : (returned ? nil : .notes)
        case .calendars: returned ? nil : .notes
        case .notes: .people
        case .people: nil
        }
    }

    private var previous: Step? {
        switch now {
        case .language: nil
        case .used: again ? nil : .language
        case .source: .used
        case .backups: cameFrom
        case .connect: returned ? nil : .used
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
                    Button { go(previous, back: true) } label: {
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
                    case .language: language
                    case .used: used
                    case .source: source
                    case .backups: backups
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
                .offset(x: arriving ? (backwards ? -28 : 28) : (showing ? 0 : (backwards ? 14 : -14)))
            }
            .scrollBounceBehavior(.basedOnSize)
            .scrollIndicators(.never)
            dots
        }
        .padding(.horizontal, 64).padding(.top, 52).padding(.bottom, 40)
    }

    private var dots: some View {
        // The two calendar screens are one step to the person; so are the two of bringing a backup back.
        let back = returned || now == .source || (now == .backups && cameFrom == .source)
        let order: [[Step]] = back ? [[.language], [.used], [.source, .backups], [.connect, .calendars]]
            : [[.language], [.used], [.connect, .calendars], [.notes, .backups], [.people]]
        let position = order.firstIndex { $0.contains(now) } ?? 0, count = order.count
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

    // MARK: Language

    /// The first thing asked, in both languages at once: whoever opens it can read it.
    private var language: some View {
        VStack(alignment: .leading, spacing: 26) {
            Image("BrandMark").resizable().interpolation(.high).scaledToFit().frame(width: 64, height: 60).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 8) {
                Text(verbatim: "选择语言").font(.system(size: 28, weight: .semibold)).accessibilityAddTraits(.isHeader)
                Text(verbatim: "Choose your language").font(.system(size: 17, weight: .medium)).foregroundStyle(theme.quiet)
            }
            VStack(spacing: 10) {
                // The Mac's own language first (and still first when coming back to this screen).
                ForEach(AppLanguage.openedInEnglish ? [AppLanguage.Choice.english, .chinese] : [.chinese, .english], id: \.self) { option in
                    answer(Text(verbatim: option.label)) { speak(option) }
                }
            }
        }
    }

    private func speak(_ choice: AppLanguage.Choice) { go(.used) { AppLanguage.speak(choice) } }

    // MARK: New here, or back

    private var used: some View {
        VStack(alignment: .leading, spacing: 26) {
            head("以前用过逐日吗", "待办、日程和笔记都写在一份文档里，一天接着一天。用过的话，以前写的都能找回来。")
            VStack(spacing: 10) {
                answer(Text("第一次用"), detail: Text("一步步设好，大约一分钟"), symbol: "sparkles") { go(.connect) }
                answer(Text("用过，找回原来的内容"), detail: Text("从 Obsidian、文件夹或 GitHub 恢复"), symbol: "clock.arrow.circlepath") { go(.source) }
            }
        }
    }

    // MARK: Coming back

    /// The notes folder has the planner's backup in it, wherever that folder is now.
    private var source: some View {
        VStack(alignment: .leading, spacing: 24) {
            head("从哪里找回来", "日程的备份一直放在你的笔记文件夹里。选它现在在的地方。")
            VStack(spacing: 10) {
                ForEach(vaults, id: \.self) { vault in
                    answer(Text("我的 Obsidian 笔记库"), detail: Text(verbatim: vault.lastPathComponent + "  " + short(vault.deletingLastPathComponent())), symbol: "books.vertical") { lookIn(vault) }
                }
                if FileManager.default.fileExists(atPath: newFolder.path) {
                    answer(Text("以前的「逐日笔记」文件夹"), detail: Text(verbatim: short(newFolder)), symbol: "folder") { lookIn(newFolder) }
                }
                answer(Text("在别的文件夹里…"), detail: Text("移动硬盘、iCloud 云盘，或者从旧 Mac 拷过来的都行"), symbol: "externaldrive") { pickFolder { lookIn($0) } }
                answer(Text("在 GitHub 上…"), detail: Text("把笔记仓库下载到这台 Mac"), symbol: "arrow.down.circle") {
                    withAnimation(.smooth(duration: 0.25)) { fromGitHub.toggle(); nothingIn = nil }
                }
            }
            if fromGitHub {
                GitHubRestore(theme: theme, downloaded: { lookIn($0) }).transition(.opacity)
            } else if let nothingIn {
                VStack(alignment: .leading, spacing: 12) {
                    Text("「\(nothingIn.lastPathComponent)」里没有找到日程备份，换个地方看看。")
                        .font(.system(size: 13)).foregroundStyle(theme.ink.opacity(0.8)).fixedSize(horizontal: false, vertical: true)
                    link("没有备份，只用里面的笔记") { withoutRestoring(nothingIn) }
                }
                .transition(.opacity)
            }
        }
        .onAppear { vaults = NotesLibrary.obsidianVaults() }
    }

    private func lookIn(_ folder: URL) {
        let backups = PlannerBackup.shared.byMac(in: folder)
        guard !backups.isEmpty else {
            withAnimation(.smooth(duration: 0.25)) { fromGitHub = false; nothingIn = folder }
            return
        }
        nothingIn = nil
        fromGitHub = false
        cameFrom = now
        looked = folder
        found = backups.prefix(4).map(\.latest)
        earlier = Array(backups.flatMap(\.earlier).sorted { $0.snapshot.exportedAt > $1.snapshot.exportedAt }.prefix(4))
        showsEarlier = false
        chosen = found.first?.folder
        go(.backups)
    }

    /// The one found, or one for each Mac; a Mac's earlier ones only when asked for.
    private var backups: some View {
        VStack(alignment: .leading, spacing: 24) {
            if found.count == 1 {
                head("找到了", "恢复之后，待办、每天的页面、例行和生日都会回来。逐日会重新打开一次。")
            } else {
                head("找到了几份，要哪一份", "最新、内容最全的排在最前面。逐日会重新打开一次。")
            }
            VStack(spacing: 10) {
                ForEach(showsEarlier ? found + earlier : found, id: \.folder) { one in
                    let counts = one.snapshot.counts
                    place(Text(verbatim: one.snapshot.device + " · " + one.snapshot.exportedAt.formatted(date: .abbreviated, time: .shortened)),
                          String(localized: "\(counts.tasks) 条事项、\(counts.pages) 天的页面、\(counts.dates) 个日子、\(counts.routines) 个例行"),
                          "tray.full", chosen: chosen == one.folder) { withAnimation(.smooth(duration: 0.2)) { chosen = one.folder } }
                        .transition(.opacity)
                }
                if !earlier.isEmpty, !showsEarlier {
                    link("看更早的 \(earlier.count) 份") { withAnimation(.smooth(duration: 0.25)) { showsEarlier = true } }.padding(.top, 4)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            if !PlannerBackup.shared.plannerIsEmpty() {
                Text("这台 Mac 上现在的日程会先另存一份，不会丢；笔记文件夹会换成「\(looked?.lastPathComponent ?? "")」。")
                    .font(.system(size: 13)).foregroundStyle(theme.ink.opacity(0.8)).fixedSize(horizontal: false, vertical: true)
            }
            VStack(alignment: .leading, spacing: 16) {
                main(bringing ? "正在恢复…" : "恢复", busy: bringing) { bringBack() }
                if !bringing, !again, let looked { link("不恢复，只用里面的笔记") { withoutRestoring(looked) } }
            }
        }
    }

    private func bringBack() {
        guard let chosen, let looked, !bringing else { return }
        bringing = true
        library.choose(looked)
        Task { @MainActor in
            try? await Task.sleep(for: .seconds(0.35))
            withAnimation(.easeOut(duration: 0.2)) { showing = false }
            try? await Task.sleep(for: .seconds(0.22))
            PlannerBackup.shared.requestRestore(from: chosen, resumeWelcome: again ? nil : Step.connect.rawValue)
        }
    }

    private func withoutRestoring(_ folder: URL) {
        library.choose(folder)
        NotesGit.shared.start()
        picked = folder
        go(cameFrom == .notes && now == .backups ? .people : .connect)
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
            main(following == nil ? "打开我的日程" : "继续") { forward() }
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
                    place(Text("用我的 Obsidian 笔记库"), vault.lastPathComponent + "  " + short(vault.deletingLastPathComponent()), "books.vertical", chosen: same(vault)) { choose(vault) }
                }
                place(Text("新建一个笔记文件夹"), short(newFolder), "folder.badge.plus", chosen: same(newFolder)) {
                    try? FileManager.default.createDirectory(at: newFolder, withIntermediateDirectories: true)
                    choose(newFolder)
                }
                let other = picked.map { root in !same(newFolder) && !vaults.contains(where: same) ? root : nil } ?? nil
                place(Text("用一个已有的文件夹…"), other.map(short) ?? String(localized: "Logseq、Bear、Typora、iA Writer 的 Markdown 文件夹都行"), "folder", chosen: other != nil) { pickFolder(choose) }
            }
            if picked != nil, advancing != .notes { main("继续") { forward() } }
        }
        .onAppear { vaults = NotesLibrary.obsidianVaults() }
    }

    private func same(_ folder: URL) -> Bool { picked?.standardizedFileURL.path == folder.standardizedFileURL.path }

    private func short(_ folder: URL) -> String { folder.path.replacingOccurrences(of: NSHomeDirectory(), with: "~") }

    private func place(_ title: Text, _ detail: String, _ symbol: String, chosen: Bool, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 14) {
                Image(systemName: symbol).font(.system(size: 17)).foregroundStyle(theme.accent).frame(width: 24)
                VStack(alignment: .leading, spacing: 3) {
                    title.font(.system(size: 14.5, weight: .semibold)).lineLimit(1)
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

    /// An answer: one click goes on.
    private func answer(_ title: Text, detail: Text? = nil, symbol: String? = nil, _ action: @escaping () -> Void) -> some View {
        AnswerRow(title: title, detail: detail, symbol: symbol, theme: theme, action: action)
    }

    private func choose(_ folder: URL) {
        // A folder with a planner backup in it, and nothing here yet: that is offered first.
        if PlannerBackup.shared.plannerIsEmpty(), PlannerBackup.shared.newest(in: folder) != nil { lookIn(folder); return }
        library.choose(folder)
        withAnimation(.smooth(duration: 0.2)) { picked = folder }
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
                    main(again ? "完成" : "打开我的第一天") { forward() }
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

    private static var english: Bool { AppLanguage.isEnglish }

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

/// A question's answer in the welcome: a row that lights up under the pointer and goes on when clicked.
private struct AnswerRow: View {
    let title: Text
    let detail: Text?
    let symbol: String?
    let theme: PlannerTheme
    let action: () -> Void
    @State private var over = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 14) {
                if let symbol { Image(systemName: symbol).font(.system(size: 17)).foregroundStyle(theme.accent).frame(width: 24) }
                VStack(alignment: .leading, spacing: 3) {
                    title.font(.system(size: 15, weight: .semibold)).lineLimit(1)
                    if let detail { detail.font(.system(size: 12.5)).foregroundStyle(theme.quiet).lineLimit(1).truncationMode(.middle) }
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.right").font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(over ? theme.accent : theme.quiet.opacity(0.6)).offset(x: over ? 2 : 0)
            }
            .padding(.horizontal, 18).frame(height: detail == nil ? 54 : 64)
            .background(over ? theme.accent.opacity(0.1) : theme.field, in: RoundedRectangle(cornerRadius: 12))
            .overlay { RoundedRectangle(cornerRadius: 12).strokeBorder(over ? theme.accent.opacity(0.7) : theme.line) }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { over = $0 }
        .animation(.easeOut(duration: 0.12), value: over)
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
