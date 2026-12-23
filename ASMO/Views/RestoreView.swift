#if os(macOS)
import AppKit
import SwiftUI

/// The notes repository's address → cloned here; the welcome looks for the planner's backup in it. A private repository
/// asks for a GitHub token once, if this Mac can't sign in to GitHub already.
struct GitHubRestore: View {
    let theme: PlannerTheme
    /// It is on this Mac, here.
    let downloaded: (URL) -> Void

    enum Phase: Equatable { case typing, cloning, needsToken, needsGit, failed(String) }

    @State private var address = ""
    @State private var token = ""
    @State private var place: URL?
    @State private var phase: Phase = .typing
    @State private var tokenRejected = false

    private var cloneURL: String? { RepoAddress.cloneURL(address) }
    private var destination: URL? { place ?? cloneURL.map(NotesClone.defaultPlace(for:)) }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            form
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
                        Text(phase == .cloning ? "正在下载…" : "下载")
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
                    Text("下载仓库要用 Git，这台 Mac 还没装。点下面的按钮，macOS 会装 Apple 的命令行工具（几分钟），装好再点「下载」。")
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

    private var busy: Bool { phase == .cloning }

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
                phase = .typing
                downloaded(folder)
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
}
#endif
