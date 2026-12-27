import SwiftUI

@MainActor
struct PlannerSettings: View {
    @Bindable var system: SystemPlanner
    var openArchive: (() -> Void)? = nil
    var openImportant: (() -> Void)? = nil
    var openOnboarding: (() -> Void)? = nil
    /// Someone who used 逐日 before, whichever way they set it up: straight to where the backup is.
    var openRestore: (() -> Void)? = nil
    var openWhatsNew: (() -> Void)? = nil
    @Environment(\.closePlannerPanel) private var closePanel
    @Environment(\.colorScheme) private var scheme
    @AppStorage("voiceLocale") private var voiceLocale = "zh-Hans-CN"
    @AppStorage("verifiedVoiceAutoSave") private var verifiedVoiceAutoSave = false
    @AppStorage("voiceSampleCount") private var voiceSampleCount = 0
    @AppStorage("voiceSampleCorrect") private var voiceSampleCorrect = 0
    @AppStorage("voiceSampleSeconds") private var voiceSampleSeconds = 0.0
    @State private var error: String?
    @State private var calendarSaid: String?
    @State private var calendarUndo: (() -> Void)?
    #if os(macOS)
    @State private var defaults: CalendarMirror.Defaults?
    @State private var importSaid: String?
    @State private var importing = false
    @ObservedObject private var backup = PlannerBackup.shared
    @State private var backupSaid: String?
    @State private var confirmRestore: (folder: URL, snapshot: PlannerSnapshot)?
    #endif
    @State private var language = AppLanguage.choice
    #if os(macOS)
    @State private var agents: AgentSetup.Status?
    @State private var updater = Updater.shared
    #endif

    var body: some View {
        PlannerPanel(title: String(localized: "设置"), width: 560, height: 560, close: close) {
            VStack(alignment: .leading, spacing: 17) {
                if let openOnboarding {
                    Button { openOnboarding() } label: {
                        Label("新手引导：日历、笔记、生日一步步设置", systemImage: "sparkles")
                    }.buttonStyle(PlannerActionStyle(theme: theme))
                }
                if let openRestore {
                    Button { openRestore() } label: {
                        Label("以前用过逐日：找回原来的内容", systemImage: "clock.arrow.circlepath")
                    }.buttonStyle(PlannerActionStyle(theme: theme))
                }
                group("语言") {
                    HStack(spacing: 4) {
                        ForEach(AppLanguage.Choice.allCases, id: \.self) { option in
                            Button { language = option; AppLanguage.choice = option } label: {
                                Text(option.label).font(.subheadline.weight(language == option ? .semibold : .medium))
                                    .foregroundStyle(language == option ? theme.accent : theme.quiet)
                                    .padding(.horizontal, 12).frame(minHeight: 29)
                                    .contentShape(Rectangle())
                            }
                            .buttonStyle(DesktopButtonStyle(theme: theme, selected: language == option))
                            .accessibilityAddTraits(language == option ? [.isSelected] : [])
                        }
                    }
                    .padding(4)
                    .background(theme.surface, in: RoundedRectangle(cornerRadius: 10))
                    if language != AppLanguage.shown {
                        Text("重新打开逐日后生效。").font(.footnote).foregroundStyle(theme.quiet)
                    }
                }
                #if os(macOS)
                group("AI 助手") {
                    VStack(alignment: .leading, spacing: 6) {
                        if let agents {
                            agentRow("命令行 asmo", agents.command)
                            // Only the ones on this Mac: someone without any isn't told what they're missing.
                            if agents.claudeCode != nil { agentRow("Claude Code", agents.claudeCode) }
                            if agents.codex != nil { agentRow("Codex", agents.codex) }
                            if agents.claudeDesktop != nil { agentRow("Claude 桌面版（MCP）", agents.claudeDesktop) }
                        }
                        Text("逐日会自动连好装在这台 Mac 上的助手。打开它们，直接说要安排什么。").font(.footnote).foregroundStyle(theme.quiet)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .task { agents = await Task.detached { AgentSetup.run() }.value }
                }
                group("更新") {
                    HStack(spacing: 10) {
                        Text(String(localized: "当前版本 \(Updater.currentVersion)")).font(.subheadline)
                        Spacer()
                        if let openWhatsNew, !WhatsNewCenter.current.isEmpty {
                            Button("新功能", action: openWhatsNew).buttonStyle(PlannerActionStyle(theme: theme))
                        }
                        if let release = updater.available {
                            Button(updater.state == .ready ? String(localized: "重启以更新到 \(release.version)")
                                                            : String(localized: "更新到 \(release.version)")) { updater.install() }
                                .buttonStyle(PlannerActionStyle(theme: theme))
                        } else {
                            Button("检查更新") { Task { await updater.check() } }
                                .buttonStyle(PlannerActionStyle(theme: theme))
                                .disabled(updater.state == .checking)
                        }
                    }
                    if let note = updateNote {
                        Text(note).font(.footnote).foregroundStyle(theme.quiet)
                    }
                }
                #endif
                group("Apple 日历") {
                    if system.canReadEvents {
                        ForEach(system.calendars) { calendar in
                            PlannerToggle(title: calendar.title, selected: calendarSelection(calendar.id, important: false), theme: theme)
                        }
                        Menu("默认写入日历：\(system.calendars.first { $0.id == system.destinationID }?.title ?? "选择日历")") {
                            ForEach(system.calendars.filter(\.writable)) { calendar in
                                Button(calendar.title) { system.destinationID = calendar.id }
                            }
                        }.buttonStyle(PlannerActionStyle(theme: theme))
                        DisclosureGroup("在日期标题显示全天事件") {
                            ForEach(system.calendars) { calendar in
                                PlannerToggle(title: calendar.title, selected: calendarSelection(calendar.id, important: true), theme: theme)
                            }
                        }.font(.subheadline)
                    } else {
                        Button("允许访问 Apple 日历") { authorize { try await system.authorizeEvents() } }
                            .buttonStyle(PlannerActionStyle(theme: theme))
                    }
                    if system.canReadEvents || !system.hiddenLines.isEmpty {
                        HStack(spacing: 8) {
                            Button("恢复最初的显示") {
                                let done = system.showAsAtFirst()
                                calendarUndo = done.undo
                                calendarSaid = done.lines > 0 ? String(localized: "日历重新读过了，拿掉的 \(done.lines) 条都回来了。") : String(localized: "日历重新读过了。")
                            }
                            if let calendarUndo {
                                Button("撤销") { calendarUndo(); self.calendarUndo = nil; calendarSaid = nil }
                            }
                        }
                        .buttonStyle(PlannerActionStyle(theme: theme))
                        Text(calendarSaid ?? String(localized: "从逐日拿掉的日程都回来，日历的选择也回到最初。你写的内容和 Apple 日历都不变。"))
                            .font(.footnote).foregroundStyle(theme.quiet).fixedSize(horizontal: false, vertical: true)
                    }
                }
                group("提醒事项") {
                    if system.canReadReminders {
                        Text("待办保存在 iCloud 的「逐日」列表，有时间的放在「逐日」日历。").font(.subheadline).foregroundStyle(theme.quiet)
                            #if os(macOS)
                            .task { defaults = CalendarMirror.shared.defaults() }
                            #endif
                        #if os(macOS)
                        if let defaults {
                            ForEach([(String(localized: "提醒事项"), defaults.list, defaults.listIsOurs),
                                     (String(localized: "日历"), defaults.calendar, defaults.calendarIsOurs)], id: \.0) { kind, current, ok in
                                Label(ok ? String(localized: "\(kind)：没选列表新建的也进「逐日」")
                                         : String(localized: "\(kind)：没选列表新建的进「\(current)」，逐日看不到。把默认改成「逐日」（Mac 和 iPhone 的\(kind)设置里）。"),
                                      systemImage: ok ? "checkmark.circle" : "exclamationmark.triangle")
                                    .font(.footnote).foregroundStyle(ok ? theme.quiet : Color.orange)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                        }
                        #endif
                    } else {
                        Button("允许访问提醒事项") { authorize { try await system.authorizeReminders() } }
                            .buttonStyle(PlannerActionStyle(theme: theme))
                    }
                }
                #if os(iOS)
                group("语音") {
                    Menu(voiceLocale == "en-US" ? "English (US)" : "中文（普通话）") {
                        Button("中文（普通话）") { voiceLocale = "zh-Hans-CN" }
                        Button("English (US)") { voiceLocale = "en-US" }
                    }.buttonStyle(PlannerActionStyle(theme: theme))
                    .accessibilityLabel("主要识别语言")
                    .onChange(of: voiceLocale) { _, _ in
                        verifiedVoiceAutoSave = false
                        voiceSampleCount = 0
                        voiceSampleCorrect = 0
                        voiceSampleSeconds = 0
                    }
                    if voiceSampleCount >= 40 && voiceSampleCorrect * 10 >= voiceSampleCount * 9 {
                        PlannerToggle(title: "自动保存已验证的普通语音待办", selected: $verifiedVoiceAutoSave, theme: theme)
                    }
                    Text("本设备口述验证：\(voiceSampleCorrect) 条准确 / \(voiceSampleCount) 条已评分。至少 40 条且准确率达到 90% 后，可启用自动保存。")
                        .font(.footnote).foregroundStyle(theme.quiet)
                    if voiceSampleCount > 0 {
                        Text("平均耗时 \((voiceSampleSeconds / Double(voiceSampleCount)).formatted(.number.precision(.fractionLength(1)))) 秒")
                            .font(.footnote).foregroundStyle(theme.quiet)
                    }
                }
                #endif
                #if os(macOS)
                if let root = NotesLibrary.shared.root {
                    group("笔记") {
                        Text("笔记就是「\(root.lastPathComponent)」里的 Markdown 文件。从别的 App 搬过来的放在「导入」里。")
                            .font(.subheadline).foregroundStyle(theme.quiet)
                        Text("「个人」里的笔记，或开头写了 private: true 的笔记是私密的：agent 要读，得先在 Agents 里问你，你允许后半小时内可以读。")
                            .font(.footnote).foregroundStyle(theme.quiet).fixedSize(horizontal: false, vertical: true)
                        Menu(importing ? String(localized: "正在导入…") : String(localized: "从其他笔记 App 导入")) {
                            ForEach(NotesImporter.Source.allCases, id: \.self) { source in
                                Button(source.label) {
                                    importing = true
                                    Task {
                                        if let said = await NotesImporter.chooseAndRun(source, into: root) { importSaid = said }
                                        importing = false
                                    }
                                }
                            }
                        }
                        .buttonStyle(PlannerActionStyle(theme: theme))
                        .disabled(importing)
                        if let importSaid { Text(importSaid).font(.footnote).foregroundStyle(theme.quiet) }
                    }
                }
                #endif
                group("存储") {
                    #if os(macOS)
                    backupSection
                    #else
                    Text(ASMOStore.cloudID.isEmpty ? "此构建保存在本设备。" : "使用当前 Apple 账户的私有 iCloud 容器。")
                        .font(.subheadline).foregroundStyle(theme.quiet)
                    #endif
                    if let openArchive, let openImportant {
                        HStack(spacing: 8) {
                            Button("历史归档", action: openArchive)
                            Button("生日与纪念日", action: openImportant)
                        }
                        .buttonStyle(PlannerActionStyle(theme: theme))
                    }
                }
                if let error { Text(error).foregroundStyle(.red) }
            }
        } footer: {
            Button("完成", action: close).buttonStyle(PlannerActionStyle(theme: theme, primary: true))
        }
    }

    private var theme: PlannerTheme { PlannerTheme(dark: scheme == .dark) }

    #if os(macOS)
    /// Where the planner is: this Mac, and a backup beside the notes (to GitHub with them when they sync).
    @ViewBuilder private var backupSection: some View {
        if let root = NotesLibrary.shared.root {
            let synced = FileManager.default.fileExists(atPath: root.appendingPathComponent(".git").path)
            Text(synced ? "日程存在这台 Mac 上，同时备份在笔记文件夹的 .asmo 里，跟笔记一起同步到 GitHub。换新 Mac 时在引导里选「用过，找回原来的内容」就全部回来。"
                        : "日程存在这台 Mac 上，同时备份在笔记文件夹的 .asmo 里。笔记文件夹是 Git 仓库的话，会一起同步到 GitHub。")
                .font(.subheadline).foregroundStyle(theme.quiet).fixedSize(horizontal: false, vertical: true)
            switch backup.state {
            case .saved(let date):
                Text("上次备份：\(date.formatted(date: .abbreviated, time: .shortened))").font(.footnote).foregroundStyle(theme.quiet)
            case .failed(let message):
                Text(message).font(.footnote).foregroundStyle(.orange)
            case .idle:
                EmptyView()
            }
            HStack(spacing: 8) {
                Button("现在备份") {
                    backupSaid = backup.save() ?? (synced ? String(localized: "备份好了，两分钟内推到 GitHub。") : String(localized: "备份好了。"))
                    if synced { NotesGit.shared.sync() }
                }
                let macs = backup.byMac(in: root), earlier = macs.flatMap(\.earlier)
                if macs.count + earlier.count > 1 {
                    // One for each Mac; their earlier ones apart.
                    Menu("从备份恢复…") {
                        ForEach(macs, id: \.latest.folder) { restoreButton($0.latest) }
                        if !earlier.isEmpty { Section("更早的") { ForEach(earlier, id: \.folder) { restoreButton($0) } } }
                    }
                    .fixedSize()
                } else if let only = macs.first?.latest {
                    Button("从备份恢复…") { confirmRestore = only }
                }
            }
            .buttonStyle(PlannerActionStyle(theme: theme))
            if let backupSaid { Text(backupSaid).font(.footnote).foregroundStyle(theme.quiet) }
            if let restored = UserDefaults.standard.string(forKey: PlannerBackup.saidKey) {
                Text(restored).font(.footnote).foregroundStyle(.green)
                    .onDisappear { UserDefaults.standard.removeObject(forKey: PlannerBackup.saidKey) }
            }
            Color.clear.frame(height: 0)
                .alert(String(localized: "用备份替换现在的日程？"), isPresented: Binding(get: { confirmRestore != nil }, set: { if !$0 { confirmRestore = nil } })) {
                    Button(String(localized: "取消"), role: .cancel) { confirmRestore = nil }
                    Button(String(localized: "替换")) {
                        guard let pick = confirmRestore else { return }
                        confirmRestore = nil
                        backup.requestRestore(from: pick.folder)
                    }
                } message: {
                    if let pick = confirmRestore {
                        Text("备份来自「\(pick.snapshot.device)」，\(pick.snapshot.exportedAt.formatted(date: .abbreviated, time: .shortened))。现在的日程会先另存一份（~/Library/Application Support/ASMO/backups），不会丢。逐日会重新打开。")
                    }
                }
        } else {
            Text("日程存在这台 Mac 上。选好笔记文件夹后，也会备份在它里面。").font(.subheadline).foregroundStyle(theme.quiet)
        }
    }

    private func restoreButton(_ one: (folder: URL, snapshot: PlannerSnapshot)) -> some View {
        Button("\(one.snapshot.device) · \(one.snapshot.exportedAt.formatted(date: .abbreviated, time: .shortened)) · \(one.snapshot.counts.tasks) 条事项") { confirmRestore = one }
    }
    #endif

    private func close() { closePanel?() }

    #if os(macOS)
    private func agentRow(_ name: String, _ connected: Bool?) -> some View {
        HStack(spacing: 8) {
            Image(systemName: connected == true ? "checkmark.circle.fill" : "circle.dashed")
                .foregroundStyle(connected == true ? theme.accent : theme.quiet)
            Text(name.localized).font(.subheadline)
            Spacer()
            Text(connected == nil ? String(localized: "未安装") : connected == true ? String(localized: "已连接") : String(localized: "未连接"))
                .font(.caption).foregroundStyle(theme.quiet)
        }
    }

    private var updateNote: String? {
        switch updater.state {
        case .checking: String(localized: "正在检查…")
        case .upToDate: String(localized: "已经是最新版本。")
        case .downloading: String(localized: "正在下载新版本…")
        case .installing: String(localized: "正在安装，逐日会重新打开。")
        case .ready: updater.available.map { String(localized: "\($0.version) 已下载好，重启或退出逐日时装上。") }
        case .failed(let reason): reason
        case .idle: updater.available.map { String(localized: "新版本 \($0.version) 可以安装。") }
        }
    }
    #endif

    private func group<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 9) {
            Text(title.localized).font(.headline)
            content()
            Rectangle().fill(theme.line).frame(height: 1)
        }
    }

    private func calendarSelection(_ id: String, important: Bool) -> Binding<Bool> {
        Binding(get: { (important ? system.importantCalendars : system.visibleCalendars).contains(id) }, set: { visible in
            var selected = important ? system.importantCalendars : system.visibleCalendars
            if visible { selected.insert(id) } else { selected.remove(id) }
            if important { system.importantCalendars = selected } else { system.visibleCalendars = selected }
        })
    }

    private func authorize(_ action: @escaping () async throws -> Void) {
        Task {
            do { try await action(); error = nil }
            catch { self.error = error.localizedDescription }
        }
    }
}
