#if os(macOS)
import AppKit
import SwiftUI

/// The ⌂ tab: one quiet line about the notes, the ones written or opened lately (name, where, when), and every
/// folder with how many notes it holds. A folder clicked lists what is in it; right-click a row for its menu.
struct NotesHome: View {
    @ObservedObject var library: NotesLibrary
    let theme: PlannerTheme
    let open: (URL) -> Void

    @ObservedObject private var git = NotesGit.shared
    @State private var showAllRecent = false
    /// The folder being looked into (its path inside the notes folder; nil: all of them).
    @State private var folder: String?
    @State private var renaming: URL?
    @State private var newName = ""
    @State private var problem: String?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                summary
                    .frame(maxWidth: .infinity)
                    .padding(.bottom, 30)
                if library.root == nil || library.notes.isEmpty {
                    Text("还没有笔记。按 ⌘N 写第一篇。").font(.system(size: 13.5)).foregroundStyle(theme.quiet)
                        .frame(maxWidth: .infinity)
                } else {
                    recentSection.padding(.bottom, 44)
                    foldersSection
                }
                syncLine.frame(maxWidth: .infinity).padding(.top, 36)
            }
            .frame(maxWidth: 900, alignment: .leading)
            .padding(.horizontal, 48).padding(.top, 30).padding(.bottom, 60)
            .frame(maxWidth: .infinity)
        }
        .scrollIndicators(.automatic)
        #if DEBUG
        // Test (Debug): "homefolder:技术" looks into a folder, "homefolder:" back to all of them.
        .onReceive(NotificationCenter.default.publisher(for: .asmoDebugNav)) { note in
            guard let text = note.object as? String, text.hasPrefix("homefolder:") else { return }
            let path = String(text.dropFirst(11)).trimmingCharacters(in: .whitespacesAndNewlines)
            folder = path.isEmpty ? nil : path
        }
        #endif
        .alert(String(localized: "重命名"), isPresented: Binding(get: { renaming != nil }, set: { if !$0 { renaming = nil } })) {
            TextField(String(localized: "名称"), text: $newName)
            Button(String(localized: "取消"), role: .cancel) { renaming = nil }
            Button(String(localized: "好")) {
                guard let url = renaming else { return }
                renaming = nil
                do { _ = try library.rename(url, to: newName) } catch { problem = error.localizedDescription }
            }
        }
        .alert(problem ?? "", isPresented: Binding(get: { problem != nil }, set: { if !$0 { problem = nil } })) {
            Button(String(localized: "好")) { problem = nil }
        }
    }

    // MARK: Parts

    /// 「73 篇笔记，最近一次写在今天 14:20。」
    private var summary: some View {
        let latest = library.notes.map(library.modifiedDate).max()
        let count = library.notes.count
        let text = latest.map { String(localized: "\(count) 篇笔记，最近一次写在\(Self.when($0))。") }
            ?? String(localized: "\(count) 篇笔记。")
        return Text(verbatim: text).font(.system(size: 14)).foregroundStyle(theme.quiet)
    }

    private func sectionTitle(_ title: String) -> some View {
        Text(verbatim: title).font(.system(size: 17, weight: .semibold)).foregroundStyle(theme.ink)
    }

    private var hairline: some View { Rectangle().fill(theme.line).frame(height: 1) }

    /// The notes opened or written lately, newest first; the newest one's time in the accent.
    private var recentSection: some View {
        let recent = library.recent(showAllRecent ? 30 : 10)
        return VStack(alignment: .leading, spacing: 0) {
            sectionTitle(String(localized: "最近")).padding(.bottom, 12)
            HStack(spacing: 0) {
                Text("名称").frame(maxWidth: .infinity, alignment: .leading)
                Text("位置").frame(width: 200, alignment: .leading)
                Text("时间").frame(width: 150, alignment: .leading)
            }
            .font(.system(size: 12.5)).foregroundStyle(theme.quiet)
            .padding(.horizontal, 8).frame(height: 30)
            hairline
            ForEach(Array(recent.enumerated()), id: \.element) { index, url in
                Button { open(url) } label: {
                    HStack(spacing: 0) {
                        HStack(spacing: 10) {
                            Image(systemName: icon(url)).font(.system(size: 13)).foregroundStyle(theme.quiet).frame(width: 16)
                            Text(verbatim: NotesLibrary.title(of: url)).font(.system(size: 14)).foregroundStyle(theme.ink).lineLimit(1)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        Text(verbatim: folderName(url)).font(.system(size: 13.5)).foregroundStyle(theme.ink.opacity(0.75))
                            .lineLimit(1).truncationMode(.middle)
                            .frame(width: 200, alignment: .leading)
                        Text(verbatim: when(url)).font(.system(size: 13.5).monospacedDigit())
                            .foregroundStyle(index == 0 ? theme.accent : theme.ink.opacity(0.75))
                            .frame(width: 150, alignment: .leading)
                    }
                    .padding(.horizontal, 8).frame(height: 40)
                    .contentShape(Rectangle())
                }
                .buttonStyle(HomeRowStyle(theme: theme))
                .contextMenu { noteMenu(url) }
                hairline
            }
            if library.notes.count > 10 {
                Button { withAnimation(.easeOut(duration: 0.18)) { showAllRecent.toggle() } } label: {
                    Text(showAllRecent ? LocalizedStringKey("显示更少") : LocalizedStringKey("显示更多")).font(.system(size: 12.5)).foregroundStyle(theme.quiet)
                }
                .buttonStyle(.plain).padding(.leading, 8).padding(.top, 10)
            }
        }
    }

    /// Every folder, two columns: its name and how many notes are in it. Inside one: its folders, then its notes.
    @ViewBuilder private var foldersSection: some View {
        let nodes = folder.flatMap(node(at:))?.children ?? library.tree
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 6) {
                if let folder {
                    Button { self.folder = parent(of: folder) } label: {
                        sectionTitle(String(localized: "文件夹")).opacity(0.55)
                    }
                    .buttonStyle(.plain).help("回到上一层")
                    ForEach(Array(folder.split(separator: "/").enumerated()), id: \.offset) { index, part in
                        Text(verbatim: "/").font(.system(size: 17)).foregroundStyle(theme.quiet)
                        sectionTitle(String(part))
                    }
                } else {
                    sectionTitle(String(localized: "文件夹"))
                }
            }
            .padding(.bottom, 12)
            let folders = nodes.filter(\.isFolder)
            let loose = nodes.filter { !$0.isFolder }
            if !folders.isEmpty {
                LazyVGrid(columns: [GridItem(.flexible(), spacing: 40, alignment: .top), GridItem(.flexible(), spacing: 40, alignment: .top)],
                          alignment: .leading, spacing: 0) {
                    ForEach(folders) { node in
                        Button { withAnimation(.easeOut(duration: 0.15)) { folder = node.id } } label: {
                            HStack(spacing: 10) {
                                Image(systemName: "folder").font(.system(size: 13.5)).foregroundStyle(theme.quiet).frame(width: 18)
                                Text(verbatim: node.name).font(.system(size: 14)).foregroundStyle(theme.ink).lineLimit(1)
                                Spacer(minLength: 8)
                                Text(verbatim: "\(notes(in: node).count)").font(.system(size: 13.5).monospacedDigit())
                                    .foregroundStyle(theme.ink.opacity(0.75))
                            }
                            .padding(.horizontal, 8).frame(height: 44)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(HomeRowStyle(theme: theme))
                        .overlay(alignment: .bottom) { hairline }
                        .contextMenu { folderMenu(node) }
                    }
                }
                .padding(.bottom, loose.isEmpty ? 0 : 24)
            }
            // Notes right in this folder (at the top: the ones in no folder).
            if !loose.isEmpty {
                if folder == nil {
                    Text("不在文件夹里").font(.system(size: 12.5)).foregroundStyle(theme.quiet).padding(.horizontal, 8).padding(.bottom, 4)
                }
                ForEach(sortedByTime(loose.map(\.url)), id: \.self) { url in
                    Button { open(url) } label: {
                        HStack(spacing: 10) {
                            Image(systemName: icon(url)).font(.system(size: 13)).foregroundStyle(theme.quiet).frame(width: 16)
                            Text(verbatim: NotesLibrary.title(of: url)).font(.system(size: 14)).foregroundStyle(theme.ink).lineLimit(1)
                            Spacer(minLength: 8)
                            Text(verbatim: when(url)).font(.system(size: 13.5).monospacedDigit()).foregroundStyle(theme.ink.opacity(0.75))
                        }
                        .padding(.horizontal, 8).frame(height: 40)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(HomeRowStyle(theme: theme))
                    .contextMenu { noteMenu(url) }
                    hairline
                }
            }
            if folder != nil {
                Button { make(in: folder.flatMap(node(at:))?.url) } label: {
                    Label("在这里新建笔记", systemImage: "plus").font(.system(size: 12.5)).foregroundStyle(theme.quiet)
                }
                .buttonStyle(.plain).padding(.leading, 8).padding(.top, 12)
            }
        }
        .contextMenu {
            Button(String(localized: "新笔记")) { make(in: folder.flatMap(node(at:))?.url) }
            Button(String(localized: "新文件夹")) {
                do { _ = try library.createFolder(in: folder.flatMap(node(at:))?.url) } catch { problem = error.localizedDescription }
            }
        }
    }

    /// How the notes stand with GitHub (shown only for a folder that syncs).
    @ViewBuilder private var syncLine: some View {
        switch git.state {
        case .idle:
            EmptyView()
        case .syncing:
            Text("正在同步笔记…").font(.system(size: 11.5)).foregroundStyle(theme.quiet)
        case .done(let date):
            Button { git.sync() } label: {
                Text("已同步 · \(date.formatted(date: .omitted, time: .shortened))").font(.system(size: 11.5)).foregroundStyle(theme.quiet)
            }
            .buttonStyle(.plain).help("笔记和 GitHub 同步了；点一下现在再同步")
        case .failed(let message):
            Button { git.sync() } label: {
                Label("同步出了问题", systemImage: "exclamationmark.triangle").font(.system(size: 11.5)).foregroundStyle(.orange)
            }
            .buttonStyle(.plain).help(message + "\n" + String(localized: "点一下再试"))
        }
    }

    // MARK: Menus

    @ViewBuilder private func noteMenu(_ url: URL) -> some View {
        Button(String(localized: "打开")) { open(url) }
        Button(String(localized: "重命名…")) { newName = NotesLibrary.title(of: url); renaming = url }
        Button(String(localized: "在访达中显示")) { NSWorkspace.shared.activateFileViewerSelecting([url]) }
        Divider()
        Button(String(localized: "移到废纸篓"), role: .destructive) {
            do { try library.trash(url) } catch { problem = error.localizedDescription }
        }
    }

    @ViewBuilder private func folderMenu(_ node: NotesLibrary.Node) -> some View {
        Button(String(localized: "新笔记")) { make(in: node.url) }
        Button(String(localized: "新文件夹")) {
            do { _ = try library.createFolder(in: node.url) } catch { problem = error.localizedDescription }
        }
        Divider()
        Button(String(localized: "重命名…")) { newName = node.name; renaming = node.url }
        Button(String(localized: "在访达中显示")) { NSWorkspace.shared.activateFileViewerSelecting([node.url]) }
        Divider()
        Button(String(localized: "移到废纸篓"), role: .destructive) {
            do { try library.trash(node.url) } catch { problem = error.localizedDescription }
        }
    }

    private func make(in folder: URL?) {
        do { open(try library.create(in: folder)) } catch { problem = error.localizedDescription }
    }

    // MARK: Data

    private func icon(_ url: URL) -> String { ExcalidrawFile.isDrawing(url.lastPathComponent) ? "scribble" : "doc" }

    private func node(at path: String) -> NotesLibrary.Node? {
        var nodes = library.tree
        var found: NotesLibrary.Node?
        var walked = ""
        for part in path.split(separator: "/") {
            walked = walked.isEmpty ? String(part) : walked + "/" + part
            guard let next = nodes.first(where: { $0.isFolder && $0.id == walked }) else { return nil }
            found = next
            nodes = next.children ?? []
        }
        return found
    }

    private func parent(of path: String) -> String? {
        let up = (path as NSString).deletingLastPathComponent
        return up.isEmpty ? nil : up
    }

    private func notes(in node: NotesLibrary.Node) -> [URL] {
        if !node.isFolder { return [node.url] }
        return (node.children ?? []).flatMap(notes(in:))
    }

    private func sortedByTime(_ urls: [URL]) -> [URL] {
        urls.sorted { (library.lastOpened($0) ?? library.modifiedDate($0)) > (library.lastOpened($1) ?? library.modifiedDate($1)) }
    }

    private func folderName(_ url: URL) -> String {
        let folder = (library.path(of: url) as NSString).deletingLastPathComponent
        return folder.isEmpty ? "—" : folder.replacingOccurrences(of: "/", with: " / ")
    }

    private func when(_ url: URL) -> String { Self.when(library.lastOpened(url) ?? library.modifiedDate(url)) }

    /// "今天 15:34", "昨天 15:34", "11/29 21:14", "2025/5/12".
    static func when(_ date: Date) -> String {
        let calendar = Calendar.current
        let time = date.formatted(.dateTime.hour(.twoDigits(amPM: .omitted)).minute(.twoDigits))
        if calendar.isDateInToday(date) { return String(localized: "今天 \(time)") }
        if calendar.isDateInYesterday(date) { return String(localized: "昨天 \(time)") }
        let parts = calendar.dateComponents([.year, .month, .day], from: date)
        if calendar.isDate(date, equalTo: .now, toGranularity: .year) {
            return "\(parts.month ?? 1)/\(parts.day ?? 1) " + time
        }
        return "\(parts.year ?? 2000)/\(parts.month ?? 1)/\(parts.day ?? 1)"
    }
}

/// A row on the home tab: a faint wash under the pointer, no box.
private struct HomeRowStyle: ButtonStyle {
    let theme: PlannerTheme
    func makeBody(configuration: Configuration) -> some View {
        HomeRowBody(configuration: configuration, theme: theme)
    }

    private struct HomeRowBody: View {
        let configuration: ButtonStyleConfiguration
        let theme: PlannerTheme
        @State private var hovering = false
        var body: some View {
            configuration.label
                .background(theme.ink.opacity(configuration.isPressed ? 0.07 : (hovering ? 0.035 : 0)))
                .onHover { hovering = $0 }
        }
    }
}
#endif
