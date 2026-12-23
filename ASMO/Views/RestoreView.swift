#if os(macOS)
import AppKit
import SwiftUI

/// "Used 逐日 on another Mac?": the notes repository's address → cloned here, chosen as the notes folder, and the
/// planner backed up in it (`.asmo`) put back. A private repository asks for a GitHub token once, if this Mac can't
/// sign in to GitHub already.
struct GitHubRestore: View {
    @ObservedObject var library: NotesLibrary
    let theme: PlannerTheme
    /// The notes came without a planner backup: what to say. (With one, 逐日 reopens to restore it.)
    var done: (String) -> Void = { _ in }
    /// The welcome's step to reopen at after restoring (nil: not in the welcome).
    var resumeWelcome: Int? = nil

    enum Phase: Equatable { case typing, cloning, needsToken, needsGit, restoring, finished(String), failed(String) }

    @State private var address = ""
    @State private var token = ""
    @State private var place: URL?
    @State private var phase: Phase = .typing
    @State private var confirmReplace: (folder: URL, snapshot: PlannerSnapshot)?
    @State private var tokenRejected = false

    private var cloneURL: String? { RepoAddress.cloneURL(address) }
    private var destination: URL? { place ?? cloneURL.map(NotesClone.defaultPlace(for:)) }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            switch phase {
            case .finished(let said):
                Label(said, systemImage: "checkmark.circle.fill")
                    .font(.system(size: 13, weight: .semibold)).foregroundStyle(.green).fixedSize(horizontal: false, vertical: true)
            default:
                form
            }
        }
        .alert(String(localized: "用备份替换现在的日程？"), isPresented: Binding(get: { confirmReplace != nil }, set: { if !$0 { confirmReplace = nil } })) {
            Button(String(localized: "取消"), role: .cancel) { finish(restored: nil) }
            Button(String(localized: "替换")) {
                if let pick = confirmReplace { restore(pick.folder) }
            }
        } message: {
            if let pick = confirmReplace {
                Text("备份来自「\(pick.snapshot.device)」，\(pick.snapshot.exportedAt.formatted(date: .abbreviated, time: .shortened))。这台 Mac 上现在的日程会先另存一份，不会丢。逐日会重新打开。")
            }
        }
    }

    private var form: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                TextField(String(localized: "笔记仓库，比如 yourname/notes 或 GitHub 链接"), text: $address)
                    .textFieldStyle(.roundedBorder).font(.system(size: 13))
                    .disabled(busy)
                    .onSubmit { start() }
                Button {
                    start()
                } label: {
                    HStack(spacing: 5) {
                        if busy { ProgressView().controlSize(.small) }
                        Text(phase == .restoring ? "正在恢复…" : (phase == .cloning ? "正在下载…" : "恢复"))
                    }
                }
                .buttonStyle(PlannerActionStyle(theme: theme, primary: true))
                .disabled(busy || cloneURL == nil)
            }
            if let destination {
                HStack(spacing: 6) {
                    Text("放在 \(destination.path.replacingOccurrences(of: NSHomeDirectory(), with: "~"))")
                        .font(.system(size: 11.5)).foregroundStyle(theme.quiet).lineLimit(1).truncationMode(.middle)
                    Button("换个位置…") { choosePlace() }.buttonStyle(.link).font(.system(size: 11.5)).disabled(busy)
                }
            }
            switch phase {
            case .needsToken:
                VStack(alignment: .leading, spacing: 6) {
                    if tokenRejected {
                        Text("GitHub 没认这个令牌（或者仓库地址不对）。看一下令牌能不能读这个仓库，再贴一次。")
                            .font(.system(size: 12)).foregroundStyle(.orange).fixedSize(horizontal: false, vertical: true)
                    }
                    Text("没能下载：仓库地址不对，或者这是私有仓库、这台 Mac 还没登录 GitHub。地址没错的话，贴一个 GitHub 令牌（只给这个仓库 Contents 读写权限就够），Git 会把它存进钥匙串，以后同步也用它。")
                        .font(.system(size: 12)).foregroundStyle(theme.quiet).fixedSize(horizontal: false, vertical: true)
                    HStack(spacing: 8) {
                        SecureField(String(localized: "GitHub 令牌"), text: $token).textFieldStyle(.roundedBorder).onSubmit { start() }
                        Button("生成令牌") {
                            if let url = URL(string: "https://github.com/settings/personal-access-tokens/new") { NSWorkspace.shared.open(url) }
                        }
                        .buttonStyle(PlannerActionStyle(theme: theme))
                    }
                }
            case .needsGit:
                VStack(alignment: .leading, spacing: 6) {
                    Text("下载仓库要用 Git，这台 Mac 还没装。点下面的按钮，macOS 会装 Apple 的命令行工具（几分钟），装好再点「恢复」。")
                        .font(.system(size: 12)).foregroundStyle(.orange).fixedSize(horizontal: false, vertical: true)
                    Button("安装命令行工具") { NotesClone.installGit() }.buttonStyle(PlannerActionStyle(theme: theme))
                }
            case .failed(let message):
                Text(message).font(.system(size: 12)).foregroundStyle(.orange).fixedSize(horizontal: false, vertical: true)
            default:
                EmptyView()
            }
        }
    }

    private var busy: Bool { phase == .cloning || phase == .restoring }

    private func choosePlace() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.canCreateDirectories = true
        panel.prompt = String(localized: "放在这里")
        panel.message = String(localized: "选一个文件夹，仓库会下载到它里面")
        guard panel.runModal() == .OK, let parent = panel.url, let cloneURL else { return }
        place = parent.appendingPathComponent(RepoAddress.name(cloneURL), isDirectory: true)
    }

    private func start() {
        guard let cloneURL, let destination, !busy else { return }
        phase = .cloning
        let typed = token.trimmingCharacters(in: .whitespacesAndNewlines)
        Task {
            switch await NotesClone.clone(cloneURL, into: destination, token: typed.isEmpty ? nil : typed) {
            case .success(let folder):
                token = ""
                tokenRejected = false
                library.choose(folder)
                NotesGit.shared.start()
                bringBackPlanner(from: folder)
            case .failure(.signIn):
                // No token yet: ask for one. A token GitHub didn't take: ask again, saying so.
                tokenRejected = !typed.isEmpty
                token = ""
                phase = .needsToken
            case .failure(.noGit):
                phase = .needsGit
            case .failure(.occupied):
                phase = .failed(String(localized: "「\(destination.lastPathComponent)」那里已经有别的文件夹了，换个位置。"))
            case .failure(.other(let said)):
                phase = .failed(String(localized: "没能下载：") + said)
            }
        }
    }

    private func bringBackPlanner(from folder: URL) {
        let backup = PlannerBackup.shared
        guard let newest = backup.newest(in: folder) else {
            finish(restored: nil)
            return
        }
        // Several backups, in the welcome: they are listed under this, to pick from (BackupOffer).
        if resumeWelcome != nil, backup.plannerIsEmpty(), backup.all(in: folder).count > 1 {
            phase = .finished(String(localized: "下载好了，选一份备份恢复。"))
            return
        }
        if backup.plannerIsEmpty() { restore(newest.folder) } else { confirmReplace = newest }
    }

    /// The planner comes back as 逐日 reopens (before any page is drawn); the welcome goes on at its next step.
    private func restore(_ folder: URL) {
        phase = .restoring
        confirmReplace = nil
        PlannerBackup.shared.requestRestore(from: folder, resumeWelcome: resumeWelcome)
    }

    private func finish(restored: PlannerSnapshot?) {
        let notes = String(localized: "笔记 \(library.notes.count) 篇")
        let said: String
        if let restored {
            let counts = restored.counts
            said = String(localized: "恢复好了：\(notes)；日程 \(counts.tasks) 条事项、\(counts.pages) 天的页面、\(counts.dates) 个日子、\(counts.routines) 个例行（\(restored.device) 备份的）。")
        } else {
            said = String(localized: "笔记下载好了（\(notes)），仓库里没有日程备份。")
        }
        phase = .finished(said)
        done(said)
    }
}

/// The notes folder chosen holds a planner backup and the planner here is empty: bring it in (one click).
struct BackupOffer: View {
    @ObservedObject var library: NotesLibrary
    let theme: PlannerTheme
    var resumeWelcome: Int? = nil
    @State private var found: [(folder: URL, snapshot: PlannerSnapshot)] = []
    @State private var bringing: URL?

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if !found.isEmpty {
                Text(found.count == 1 ? "这里有逐日的日程备份" : "这里有几份逐日的日程备份，选一份").font(.system(size: 13, weight: .semibold))
                // Several Macs (or one set up twice) each keep their own: what each holds tells which is the full one.
                ForEach(found.prefix(4), id: \.folder) { backup in row(backup.folder, backup.snapshot) }
            }
        }
        .onAppear(perform: look)
        .onChange(of: library.root) { look() }
    }

    private func look() {
        guard let root = library.root, PlannerBackup.shared.plannerIsEmpty() else { found = []; return }
        found = PlannerBackup.shared.all(in: root)
    }

    private func row(_ folder: URL, _ snapshot: PlannerSnapshot) -> some View {
        let counts = snapshot.counts
        return HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 3) {
                Text("\(snapshot.device) · \(snapshot.exportedAt.formatted(date: .abbreviated, time: .shortened))")
                    .font(.system(size: 13.5, weight: .semibold)).lineLimit(1)
                Text("\(counts.tasks) 条事项、\(counts.pages) 天的页面、\(counts.dates) 个日子、\(counts.routines) 个例行")
                    .font(.system(size: 12)).foregroundStyle(theme.quiet).lineLimit(1)
            }
            Spacer(minLength: 0)
            Button {
                bringing = folder
                PlannerBackup.shared.requestRestore(from: folder, resumeWelcome: resumeWelcome)
            } label: { Text(bringing == folder ? "正在恢复…" : "恢复") }
                .buttonStyle(PlannerActionStyle(theme: theme, primary: true)).disabled(bringing != nil)
        }
        .padding(.horizontal, 16).padding(.vertical, 12)
        .background(theme.field, in: RoundedRectangle(cornerRadius: 12))
        .overlay { RoundedRectangle(cornerRadius: 12).strokeBorder(theme.line) }
    }
}
#endif
