#if os(macOS)
import AppKit
import SwiftUI

extension Notification.Name {
    /// ⌘F and friends from the Edit menu (object: a PageFind.Command).
    static let asmoFind = Notification.Name("ASMO.Find")
}

/// Find (and replace) in the page being written: the days or the open note. Every match is lit softly in the text,
/// the current one strongly; the matches follow the text as it changes. Drawn with the layout manager's temporary
/// attributes, so the text itself is never touched.
@MainActor @Observable
final class PageFind {
    enum Command: Int { case open, next, previous, useSelection }

    var shown = false
    var query = "" { didSet { if query != oldValue { search(keepPlace: false) } } }
    var replacement = ""
    var matchCase = false { didSet { if matchCase != oldValue { search(keepPlace: false) } } }
    var replacing = false
    private(set) var matches: [NSRange] = []
    private(set) var current: Int?
    /// Asks the field to take the keyboard (each open bumps it).
    var focusTick = 0

    @ObservationIgnored weak var textView: NSTextView?
    @ObservationIgnored private var observer: NSObjectProtocol?
    @ObservationIgnored private var pending: DispatchWorkItem?

    static let limit = 5000

    var counter: String {
        if query.isEmpty { return "" }
        if matches.isEmpty { return String(localized: "无结果") }
        return "\((current ?? 0) + 1)/\(matches.count)\(matches.count >= Self.limit ? "+" : "")"
    }

    func open(on view: NSTextView?, useSelection: Bool = true) {
        attach(view)
        if useSelection, let view, view.selectedRange().length > 0, view.selectedRange().length < 200 {
            query = (view.string as NSString).substring(with: view.selectedRange())
        }
        shown = true
        focusTick += 1
        search(keepPlace: false)
    }

    func close() {
        shown = false
        clearMarks()
        if let view = textView, let current, matches.indices.contains(current) {
            // Back to writing where the match is.
            view.window?.makeFirstResponder(view)
            view.setSelectedRange(matches[current])
        }
        detach()
    }

    func step(_ forward: Bool) {
        guard !matches.isEmpty else { return }
        let count = matches.count
        current = ((current ?? (forward ? -1 : 0)) + (forward ? 1 : -1) + count) % count
        show(pulse: true)
    }

    // MARK: Replace

    func replaceCurrent() {
        guard let view = textView, let current, matches.indices.contains(current) else { return }
        let range = matches[current]
        guard view.shouldChangeText(in: range, replacementString: replacement) else { return }
        view.textStorage?.replaceCharacters(in: range, with: replacement)
        view.didChangeText()
        search(keepPlace: true, from: range.location + (replacement as NSString).length)
    }

    func replaceAll() {
        guard let view = textView, let storage = view.textStorage, !matches.isEmpty else { return }
        let ranges = matches
        let undo = view.undoManager
        undo?.beginUndoGrouping()
        for range in ranges.reversed() where view.shouldChangeText(in: range, replacementString: replacement) {
            storage.replaceCharacters(in: range, with: replacement)
        }
        view.didChangeText()
        undo?.endUndoGrouping()
        search(keepPlace: false)
    }

    // MARK: Searching

    private func attach(_ view: NSTextView?) {
        guard view !== textView else { return }
        clearMarks()
        detach()
        textView = view
        guard let storage = view?.textStorage else { return }
        // Typing, organizing and redraws change the text: the matches follow, a moment later.
        observer = NotificationCenter.default.addObserver(forName: NSTextStorage.didProcessEditingNotification, object: storage,
                                                          queue: .main) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self, self.shown else { return }
                self.pending?.cancel()
                let work = DispatchWorkItem { [weak self] in MainActor.assumeIsolated { self?.search(keepPlace: true) } }
                self.pending = work
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.25, execute: work)
            }
        }
    }

    private func detach() {
        if let observer { NotificationCenter.default.removeObserver(observer) }
        observer = nil
        pending?.cancel()
    }

    /// `keepPlace`: stay on the match at (or after) the current one; otherwise the first match after the cursor.
    private func search(keepPlace: Bool, from location: Int? = nil) {
        guard let view = textView else { matches = []; current = nil; return }
        let text = view.string as NSString
        let previous = current.flatMap { matches.indices.contains($0) ? matches[$0].location : nil }
        var found: [NSRange] = []
        if !query.isEmpty {
            var options: NSString.CompareOptions = matchCase ? [] : [.caseInsensitive, .widthInsensitive]
            options.insert(.diacriticInsensitive)
            var start = 0
            while start < text.length, found.count < Self.limit {
                let range = text.range(of: query, options: options, range: NSRange(location: start, length: text.length - start))
                guard range.location != NSNotFound, range.length > 0 else { break }
                found.append(range)
                start = NSMaxRange(range)
            }
        }
        matches = found
        if found.isEmpty { current = nil; drawMarks(); return }
        let anchor = location ?? (keepPlace ? previous : nil) ?? view.selectedRange().location
        current = found.firstIndex { $0.location >= anchor } ?? 0
        show(pulse: !keepPlace)
    }

    private func show(pulse: Bool) {
        drawMarks()
        guard let view = textView, let current, matches.indices.contains(current) else { return }
        let range = matches[current]
        view.scrollRangeToVisible(range)
        if pulse { view.showFindIndicator(for: range) }
    }

    private func drawMarks() {
        guard let view = textView, let layout = view.layoutManager else { return }
        let all = NSRange(location: 0, length: (view.string as NSString).length)
        layout.removeTemporaryAttribute(.backgroundColor, forCharacterRange: all)
        let dark = view.effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
        let accent = NSColor(PlannerTheme(dark: dark).accent)
        for (index, range) in matches.enumerated() where NSMaxRange(range) <= all.length {
            layout.addTemporaryAttribute(.backgroundColor, value: accent.withAlphaComponent(index == current ? 0.55 : 0.2),
                                         forCharacterRange: range)
        }
    }

    private func clearMarks() {
        guard let view = textView, let layout = view.layoutManager else { return }
        layout.removeTemporaryAttribute(.backgroundColor, forCharacterRange: NSRange(location: 0, length: (view.string as NSString).length))
    }
}

/// The find bar: floats at the top right of the page.
struct PageFindBar: View {
    @Bindable var find: PageFind
    let theme: PlannerTheme
    @FocusState private var focused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                Button { withAnimation(.smooth(duration: 0.18)) { find.replacing.toggle() } } label: {
                    Image(systemName: "chevron.right").font(.system(size: 10, weight: .semibold))
                        .rotationEffect(.degrees(find.replacing ? 90 : 0))
                        .frame(width: 18, height: 24).contentShape(Rectangle())
                }
                .buttonStyle(.plain).foregroundStyle(theme.quiet)
                .help(find.replacing ? "收起替换" : "替换")
                HStack(spacing: 6) {
                    Image(systemName: "magnifyingglass").font(.system(size: 12, weight: .medium)).foregroundStyle(theme.quiet)
                    TextField("在本页查找", text: $find.query)
                        .textFieldStyle(.plain).font(.system(size: 13.5))
                        .focused($focused)
                        .onSubmit { find.step(!NSEvent.modifierFlags.contains(.shift)) }
                    Text(verbatim: find.counter).font(.system(size: 11.5).monospacedDigit())
                        .foregroundStyle(find.matches.isEmpty && !find.query.isEmpty ? theme.accent : theme.quiet)
                        .fixedSize()
                }
                .padding(.horizontal, 9).frame(height: 30)
                .background(theme.field, in: RoundedRectangle(cornerRadius: 8))
                .overlay(RoundedRectangle(cornerRadius: 8).stroke(focused ? theme.accent.opacity(0.6) : theme.line, lineWidth: 1))
                toggle("Aa", on: find.matchCase, help: "区分大小写") { find.matchCase.toggle() }
                icon("chevron.up", help: "上一个 ⇧⌘G") { find.step(false) }
                icon("chevron.down", help: "下一个 ⌘G") { find.step(true) }
                icon("xmark", help: "关闭 Esc") { find.close() }
            }
            if find.replacing {
                HStack(spacing: 6) {
                    Color.clear.frame(width: 18, height: 1)
                    TextField("替换为", text: $find.replacement)
                        .textFieldStyle(.plain).font(.system(size: 13.5))
                        .padding(.horizontal, 9).frame(height: 30)
                        .background(theme.field, in: RoundedRectangle(cornerRadius: 8))
                        .overlay(RoundedRectangle(cornerRadius: 8).stroke(theme.line, lineWidth: 1))
                        .onSubmit { find.replaceCurrent() }
                    textButton("替换") { find.replaceCurrent() }
                    textButton("全部替换") { find.replaceAll() }
                }
                .transition(.opacity.combined(with: .move(edge: .top)))
            }
        }
        .padding(10)
        .frame(width: 400)
        .background(theme.sheet, in: RoundedRectangle(cornerRadius: 12))
        .overlay(RoundedRectangle(cornerRadius: 12).stroke(theme.line, lineWidth: 1))
        .shadow(color: .black.opacity(0.14), radius: 16, y: 6)
        .onAppear { focused = true }
        .onChange(of: find.focusTick) { _, _ in focused = true }
        .onExitCommand { find.close() }
    }

    private func icon(_ symbol: String, help: LocalizedStringKey, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol).font(.system(size: 11, weight: .semibold))
                .frame(width: 26, height: 26).contentShape(Rectangle())
        }
        .buttonStyle(DesktopButtonStyle(theme: theme)).foregroundStyle(theme.ink.opacity(0.7))
        .help(help)
    }

    private func toggle(_ label: String, on: Bool, help: LocalizedStringKey, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(verbatim: label).font(.system(size: 11.5, weight: .semibold))
                .foregroundStyle(on ? theme.accent : theme.ink.opacity(0.6))
                .frame(width: 26, height: 26)
                .background(on ? theme.accent.opacity(0.12) : .clear, in: RoundedRectangle(cornerRadius: 6))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(help)
    }

    private func textButton(_ label: LocalizedStringKey, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(label).font(.system(size: 12.5)).padding(.horizontal, 10).frame(height: 30)
                .overlay(RoundedRectangle(cornerRadius: 8).stroke(theme.line, lineWidth: 1))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain).foregroundStyle(theme.ink.opacity(0.85))
        .disabled(find.matches.isEmpty)
    }
}
#endif
