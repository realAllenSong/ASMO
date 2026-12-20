#if os(macOS)
import SwiftUI

/// 「长期目标」 above the days: long-term goals and plans (research, a company, habits being built) seen every day
/// without being anyone day's to-dos. They live in one note, 长期目标.md at the top of the notes folder, so they are
/// Markdown like the rest, written here with Tab and bullets, opened full size from here, and read or changed by
/// agents with `asmo note 长期目标`. Folds to one line.
struct GoalsCard: View {
    let theme: PlannerTheme
    @ObservedObject var library: NotesLibrary
    let open: (URL) -> Void

    @AppStorage("goalsFolded") private var folded = false
    @StateObject private var outline = NoteOutline()

    static let name = "长期目标"

    var body: some View {
        if let root = library.root {
            let url = root.appendingPathComponent(Self.name + ".md")
            let text = library.read(url) ?? ""
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 6) {
                    Button {
                        if folded, !FileManager.default.fileExists(atPath: url.path) { try? library.write("- ", to: url) }
                        withAnimation(.easeInOut(duration: 0.18)) { folded.toggle() }
                    } label: {
                        HStack(spacing: 6) {
                            Image(systemName: "chevron.right").font(.system(size: 10, weight: .bold))
                                .rotationEffect(.degrees(folded ? 0 : 90))
                            Image(systemName: "scope").font(.system(size: 12, weight: .medium))
                            Text(Self.name).font(.system(size: 13, weight: .semibold))
                            if folded, let first = Self.headline(text) {
                                Text(first).font(.system(size: 12.5)).foregroundStyle(theme.quiet).lineLimit(1)
                            }
                        }
                        .foregroundStyle(theme.ink.opacity(0.85))
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .help(folded ? "展开长期目标" : "收起长期目标")
                    Spacer()
                    if !folded {
                        Button { open(url) } label: {
                            Image(systemName: "arrow.up.left.and.arrow.down.right").font(.system(size: 11, weight: .medium))
                                .foregroundStyle(theme.quiet).frame(width: 24, height: 22).contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .help("在笔记里打开「长期目标」")
                    }
                }
                .padding(.horizontal, 14).frame(height: 34)
                if !folded {
                    Rectangle().fill(theme.line.opacity(0.7)).frame(height: 1)
                    if FileManager.default.fileExists(atPath: url.path) {
                        NoteEditorView(url: url, theme: theme, library: library, outline: outline, controller: nil, open: open)
                            .frame(height: Self.height(for: text))
                            .clipped()
                    } else {
                        Button { try? library.write("- ", to: url) } label: {
                            Text("写下要每天看到的长期目标和计划：研究、创业、在养成的习惯…")
                                .font(.system(size: 13)).foregroundStyle(theme.quiet)
                                .frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 16).padding(.vertical, 12)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            .background(theme.sidebar.opacity(0.55), in: RoundedRectangle(cornerRadius: 10))
            .clipShape(RoundedRectangle(cornerRadius: 10))
            .overlay(RoundedRectangle(cornerRadius: 10).stroke(theme.line.opacity(0.8)))
            .frame(maxWidth: 820)
            .padding(.horizontal, 24).padding(.top, 12).padding(.bottom, 4)
        }
    }

    /// The top-level goals, shown beside the name when folded ("Research · Social Media · 创业").
    static func headline(_ text: String) -> String? {
        let tops = NoteMarkdown.lines(text).compactMap { line -> String? in
            switch line.kind {
            case .bullet(let depth, _), .task(let depth, _):
                guard depth == 0 else { return nil }
            default: return nil
            }
            let words = (text as NSString).substring(with: line.range).trimmingCharacters(in: .whitespaces)
                .replacingOccurrences(of: #"^([-*+]|\d+\.)\s+(\[.\]\s+)?"#, with: "", options: .regularExpression)
            return words.isEmpty ? nil : words
        }
        return tops.isEmpty ? nil : tops.joined(separator: " · ")
    }

    /// As tall as the goals (about a line each), between three lines and a third of a screen; longer ones scroll.
    static func height(for text: String) -> CGFloat {
        let lines = max(3, text.split(separator: "\n", omittingEmptySubsequences: false).count)
        return min(max(CGFloat(lines) * 24.5 + 52, 100), 300)
    }
}
#endif
