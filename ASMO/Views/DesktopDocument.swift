#if os(macOS)
import AppKit
#endif
import SwiftUI

// MARK: Data handed to the document

/// One line that stands for a stored item.
struct DocLine: Equatable {
    enum Kind: String {
        case task, routine, event
        /// A birthday, anniversary or holiday (every year).
        case occasion
        /// A line of the imported history (石墨), as it was written that day.
        case archive
        /// Shown for what it is, never written from the page: calendar events, important dates, the history.
        var readOnly: Bool { self == .event || self == .occasion || self == .archive }
        /// Comes from the calendars or the yearly dates: its words aren't the page's to change, but its line can be
        /// taken off the page like any other (the calendar keeps the event).
        var removable: Bool { self == .event || self == .occasion }
    }
    var kind: Kind
    /// Task UUID, "routineUUID|dayKey", event id, "occasion-…" or "archive-…".
    var id: String
    var depth = 0
    var time: String?
    var title: String
    var done = false
    var style: String?
    /// Small grey label after the title ("每天").
    var tag: String?
    /// The item it hangs under on the same day (a task's), as stored.
    var parent: String?
    /// The calendar an event or a holiday comes from, said when the pointer rests on its line.
    var source: String?

    /// What the line should show; when stored data changes elsewhere the line is redrawn.
    var signature: String { "\(depth)|\(time ?? "")|\(title)|\(done)|\(style ?? "")|\(tag ?? "")" }
}

struct DocDay: Equatable {
    var day: PlanDate
    var heading: String
    var isToday: Bool
    var lines: [DocLine]
    /// Free paragraphs (notes) written in this day, kept as rich text.
    var notes: Data?
    /// Lines of `notes` written but not organized yet: drawn as writing waiting to be organized, not as notes.
    var pending: [String] = []
    /// For each paragraph of `notes`: the id of the item line it was written under ("" above the first).
    var anchors: [String]?
    var showsHeading = true
}

/// What saving a typed line did.
enum DocCommit {
    /// It stays a note.
    case note
    /// The store didn't take it: the line stays as typed and is saved on the next try.
    case failed
    /// The lines to draw in its place (none: it went to another day, or ran as a command); `moved` are the items
    /// made on another day, `to`.
    case saved([DocLine], moved: [UUID] = [], to: PlanDate? = nil)
}

/// What the page changed on an item's line since it was last saved (nil: unchanged).
struct DocEdit {
    var text: String?
    /// The day the line is on now.
    var day: PlanDate
    /// The line went to another day's part of the page.
    var movedDay = false
    var parent: UUID??
    /// The line's words when the page last saved or drew it: what the words said before this edit.
    var was: String? = nil
    /// ⌘Z took the time back into the words: they stay words, and the item has no time.
    var plain = false
    /// The line shows a time drawn as one: its digits are read as the clock they show.
    var drawn = false
}

#if os(macOS)
/// A menu item that runs a closure.
private final class TimeMenuItem: NSMenuItem {
    private let run: () -> Void
    init(_ title: String, run: @escaping () -> Void) {
        self.run = run
        super.init(title: title, action: #selector(chosen), keyEquivalent: "")
        target = self
    }
    @available(*, unavailable) required init(coder: NSCoder) { fatalError() }
    @objc private func chosen() { run() }
}
#endif

/// What the document asks the app to do. All writes go through here so the store stays the single truth.
struct DocActions {
    /// A finished line of writing. `page` is the day the line was written under: "明天" counts from it, even when
    /// the line goes to another day.
    var commit: (_ text: String, _ day: PlanDate, _ page: PlanDate, _ parent: UUID?, _ done: Bool) -> DocCommit
    var update: (_ line: DocLine, _ edit: DocEdit) -> Void
    /// Items whose lines went with a line to another day: they go to `day` under `parent`, with what hangs under them.
    var carry: (_ ids: [UUID], _ day: PlanDate, _ parent: UUID?) -> Void = { _, _, _ in }
    /// The items as they are now, to put back with `putBack` (⌘Z of a line that went to another day).
    var snapshot: (_ ids: [UUID]) -> [TaskSnapshot] = { _ in [] }
    var putBack: (_ items: [TaskSnapshot]) -> Void = { _ in }
    /// Takes these items out of the store (only them, not what hangs under them).
    var remove: (_ ids: [UUID]) -> Void = { _ in }
    /// The day's items in the order the page has them (with the parent each hangs under; routines too, whose
    /// stamps stay): the store keeps that order, so redrawing puts nothing anywhere else. `changed` are the lines
    /// just written or moved.
    var arrange: (_ day: PlanDate, _ order: [(id: UUID, parent: UUID?, routine: Bool)], _ changed: Set<UUID>) -> Void = { _, _, _ in }
    var toggle: (_ line: DocLine, _ day: PlanDate) -> Void
    /// An item deleted from the page came back (⌘Z): put it back in the store. False if it can't be.
    var restore: (_ id: String) -> Bool = { _ in false }
    /// An item's title formatting changed on the page ("b i u s #rrggbb", nil for plain).
    /// How many saves the store has refused so far.
    var saveFailures: () -> Int = { 0 }
    var restyle: (_ id: String, _ style: String?) -> Void = { _, _ in }
    /// An item's line was struck through (done) or un-struck (not done) on the page.
    var strike: (_ line: DocLine, _ day: PlanDate, _ struck: Bool) -> Void = { _, _, _ in }
    /// The repeat tag ("# 每天") on a routine's line was clicked: change how it repeats.
    var editTag: (_ id: String) -> Void = { _ in }
    var delete: (_ line: DocLine, _ day: PlanDate) -> Void
    var saveNotes: (_ day: PlanDate, _ data: Data?, _ pending: [String], _ anchors: [String]) -> Void
    /// ⌘[ / ⌘] from inside the page: previous / next day.
    var navigate: (Int) -> Void = { _ in }
    /// The cursor went into this day's page (the toolbar and the microphone follow it).
    var focused: (PlanDate) -> Void = { _ in }
    /// A note opened full size among the notes (from the note window by a [[link]]).
    var openNote: (URL) -> Void = { _ in }
    /// A line made a yearly date ("#" → 生日 / 纪念日): its words, on its day's month and date.
    var yearly: (_ title: String, _ day: PlanDate, _ kind: ImportantDateKind) -> Void = { _, _, _ in }
}

/// What a finished line of free writing is.
struct LineJudgement {
    var isNote: Bool
    /// The things to do in it (usually one), each keeping its own date/time words.
    var pieces: [String]
    /// Belongs under the line above.
    var sub: Bool
    /// For each piece: already done.
    var done: [Bool] = []
    /// For each piece: belongs under the item before it (a step, a condition, "记得…").
    var pieceSub: [Bool] = []
    /// For each piece: the clause it came from (its date words still there when the model dropped them).
    var sources: [String] = []
    /// Parts of a long line that were thoughts, kept as a note after its items.
    var noteText: String? = nil
    /// For each piece: the existing item it is (a context ref like "task:UUID"), nil for a new item.
    var targets: [String?] = []
    /// The line was read together with the lines before it and is fully taken care of: remove it.
    var drop = false
}

/// An item's title with its formatting, piece by piece: "b i u s #RRGGBB hl code" and a link per piece.
/// A title in one style and no link is stored the old way ("b i"); anything richer as "runs:" + base64 JSON,
/// a single token that older readers of the style skip.
struct TitleRun: Codable, Equatable {
    var t: String
    var s = ""
    var l: String?
}

enum RichTitle {
    static let prefix = "runs:"

    static func encode(_ runs: [TitleRun]) -> String? {
        guard let first = runs.first else { return nil }
        let simple = runs.allSatisfy { $0.s == first.s && $0.l == nil }
            && !first.s.split(separator: " ").contains(where: { $0 == "hl" || $0 == "code" })
        if simple { return first.s.isEmpty ? nil : first.s }
        guard let data = try? JSONEncoder().encode(runs) else { return nil }
        return prefix + data.base64EncodedString()
    }

    static func decode(_ style: String?) -> [TitleRun]? {
        guard let style, style.hasPrefix(prefix), let data = Data(base64Encoded: String(style.dropFirst(prefix.count))) else { return nil }
        return try? JSONDecoder().decode([TitleRun].self, from: data)
    }

    /// The pieces that make up `title` inside the line they were read from (the line may also hold a bullet or a
    /// time that isn't part of the title). Nil when the title isn't there as written.
    static func slice(_ runs: [TitleRun], to title: String) -> [TitleRun]? {
        let whole = runs.map(\.t).joined() as NSString
        let found = whole.range(of: title)
        guard found.location != NSNotFound, found.length > 0 else { return nil }
        var result: [TitleRun] = []
        var offset = 0
        for run in runs {
            let length = (run.t as NSString).length
            let overlap = NSIntersectionRange(NSRange(location: offset, length: length), found)
            if overlap.length > 0 {
                var piece = run
                piece.t = (run.t as NSString).substring(with: NSRange(location: overlap.location - offset, length: overlap.length))
                result.append(piece)
            }
            offset += length
        }
        return result
    }
}

// MARK: Attributes

extension NSAttributedString.Key {
    static let asmoDay = NSAttributedString.Key("asmo.day")
    /// On a day's (hidden) heading in the journal layout: the date as drawn in the margin to its left.
    static let asmoGutter = NSAttributedString.Key("asmo.gutter")
    /// On today's (hidden) heading in the journal layout: the room above it holds `DayDocumentView.topOfToday`.
    static let asmoToday = NSAttributedString.Key("asmo.today")
    static let asmoLine = NSAttributedString.Key("asmo.line")
    static let asmoKind = NSAttributedString.Key("asmo.kind")
    static let asmoCheck = NSAttributedString.Key("asmo.check")
    static let asmoTag = NSAttributedString.Key("asmo.tag")
    static let asmoNote = NSAttributedString.Key("asmo.note")
    /// The time drawn before an item's title (it belongs to the item, not to the title's formatting).
    static let asmoTime = NSAttributedString.Key("asmo.time")
    /// Pasted Markdown still being drawn (pictures loading): its lines are not saved as items until it is.
    static let asmoPasting = NSAttributedString.Key("asmo.pasting")
    /// Words ⌘Z put back after they went to another day: left as written until they are edited again.
    static let asmoHeld = NSAttributedString.Key("asmo.held")
}

#if os(macOS)
extension NSPasteboard.PasteboardType {
    /// Lines copied from the days as the list they are ("- " items, a tab for each level), for pasting into a
    /// note (长期目标 written in place) as a list, not as bare words.
    static let asmoOutline = NSPasteboard.PasteboardType("com.realallensong.asmo.outline")
}
#endif

// MARK: View

/// The whole planner as one document: each day a heading, items as checklist lines, notes as text.
/// Writing is plain typing; every line under a day is an item (see `NoteRule` for what stays a note).
#if os(macOS)
struct DayDocumentView: NSViewRepresentable {
    let days: [DocDay]
    /// The day the document opens on, scrolled to again whenever `jump` changes.
    let anchor: PlanDate
    var jump = 0
    let theme: PlannerTheme
    let actions: DocActions
    /// Formatting toolbar hookup.
    var controller: PageController?
    /// Saves everything now (⌘↵, leaving the page).
    var organizeRequest: Int = 0
    /// Bumped when stored data was put back wholesale: the page is drawn again.
    var rebuildRequest: Int = 0
    /// Takes the cursor when it first appears (one page of the writing view, not all of them).
    var autofocus = true
    /// The page's least height (an empty day in the writing view is just a line).
    var minHeight: CGFloat = 80
    /// Scrolls itself (the home document: a native scroll view, so years of text scroll smoothly). Off: the page
    /// is as tall as its text and sits in the caller's scroll view.
    var scrolls = false
    /// Reports the day at the top of the window as the reader scrolls (the contents sidebar follows it).
    var visibleDay: ((PlanDate) -> Void)?
    /// Called when the reader scrolls to `endsNear` or past it: the last days of the run of days after today
    /// (more can be added below; what's further down are only the days and months with something planned).
    var reachedEnd: (() -> Void)?
    var endsNear: PlanDate?
    /// Shown at the top of today, above its date and first line, in the days' column (the journal only): it
    /// scrolls with the days and isn't part of the text. Its height makes room for it.
    var topOfToday: AnyView?

    func makeCoordinator() -> DocCoordinator { DocCoordinator(self) }

    /// Leaving the page by any route (another view, ⌘1/⌘2, closing): what was written is saved, the same as
    /// when it loses the cursor.
    static func dismantleNSView(_ scroll: DocScrollView, coordinator: DocCoordinator) {
        coordinator.save(leaving: true)
        if let observer = coordinator.scrollObserver { NotificationCenter.default.removeObserver(observer) }
    }

    func makeNSView(context: Context) -> DocScrollView {
        let scroll = DocScrollView(frame: .zero)
        let view = DocTextView(frame: .zero)
        scroll.scrolls = scrolls
        scroll.drawsBackground = false
        scroll.hasVerticalScroller = scrolls
        scroll.hasHorizontalScroller = false
        scroll.autohidesScrollers = true
        scroll.scrollerStyle = .overlay
        scroll.borderType = .noBorder
        if scrolls {
            // No content insets: they shrink the area that takes clicks (the bottom of the window stopped
            // reaching the text). Room below the last day comes from the text view's own height instead.
            scroll.automaticallyAdjustsContentInsets = false
            scroll.contentInsets = NSEdgeInsets()
        }
        view.minSize = .zero
        view.maxSize = NSSize(width: CGFloat.greatestFiniteMagnitude, height: .greatestFiniteMagnitude)
        view.autoresizingMask = [.width]
        // ⌘F is 逐日's own find bar (PageFind), not the system's.
        view.usesFindBar = false
        // Only what's on screen is laid out (years of history otherwise lay out on every jump and resize).
        view.layoutManager?.allowsNonContiguousLayout = true
        scroll.documentView = view
        // ⌘+ / ⌘- / ⌘0: the days larger or smaller (with the notes).
        if scrolls { PageZoom.follow(scroll) }
        scroll.contentView.postsBoundsChangedNotifications = true
        // Every change to the text (typing, drawing, organizing) counts, so a measured height is never stale.
        let coordinator = context.coordinator
        NotificationCenter.default.addObserver(forName: NSTextStorage.didProcessEditingNotification, object: view.textStorage,
                                               queue: nil) { [weak coordinator] _ in coordinator?.edits &+= 1 }
        view.isRichText = true
        view.importsGraphics = true
        view.allowsUndo = true
        view.drawsBackground = false
        view.isAutomaticLinkDetectionEnabled = true
        view.isAutomaticQuoteSubstitutionEnabled = false
        view.isAutomaticDashSubstitutionEnabled = false
        view.isVerticallyResizable = true
        view.isHorizontallyResizable = false
        view.textContainer?.widthTracksTextView = true
        view.textContainer?.lineFragmentPadding = 0
        view.textContainerInset = NSSize(width: 4, height: 6)
        view.insertionPointColor = NSColor(theme.accent)
        view.linkTextAttributes = [.foregroundColor: NSColor(theme.accent), .underlineStyle: NSUnderlineStyle.single.rawValue,
                                   .cursor: NSCursor.pointingHand]
        view.delegate = context.coordinator
        view.textStorage?.delegate = context.coordinator
        view.coordinator = context.coordinator
        context.coordinator.view = view
        context.coordinator.rebuildRequest = rebuildRequest
        context.coordinator.builtDark = theme.dark
        if scrolls {
            view.dayRule = NSColor(theme.dayRule)
            view.gutter = DocScrollView.gutter
        }
        context.coordinator.autofocused = autofocus
        if autofocus || controller?.textView == nil { controller?.textView = view }
        if scrolls, let top = topOfToday { context.coordinator.hostToday(top, in: view) }
        context.coordinator.build(days, anchor: anchor)
        if scrolls {
            context.coordinator.scrollObserver = NotificationCenter.default.addObserver(
                forName: NSView.boundsDidChangeNotification, object: scroll.contentView, queue: .main
            ) { [weak coordinator] _ in
                MainActor.assumeIsolated { coordinator?.scrolled() }
            }
        }
        return scroll
    }

    func sizeThatFits(_ proposal: ProposedViewSize, nsView scroll: DocScrollView, context: Context) -> CGSize? {
        // The home document fills the window and scrolls itself.
        if scrolls { return nil }
        guard let view = scroll.documentView as? DocTextView else { return nil }
        let width = proposal.width ?? 600
        guard let container = view.textContainer, let layout = view.layoutManager else { return nil }
        // Measuring lays out the whole page (years of history): only again when the text or the width changed.
        let coordinator = context.coordinator
        if let last = coordinator.measured, last.width == width, last.edits == coordinator.edits, last.min == minHeight {
            return CGSize(width: width, height: last.height)
        }
        container.containerSize = NSSize(width: max(60, width - view.textContainerInset.width * 2), height: .greatestFiniteMagnitude)
        layout.ensureLayout(for: container)
        let used = layout.usedRect(for: container).height
        let height = max(minHeight, ceil(used + view.textContainerInset.height * 2 + 8))
        coordinator.measured = (width, coordinator.edits, minHeight, height)
        return CGSize(width: width, height: height)
    }

    func updateNSView(_ scroll: DocScrollView, context: Context) {
        guard let view = scroll.documentView as? DocTextView else { return }
        context.coordinator.parent = self
        if scrolls, let top = topOfToday { context.coordinator.hostToday(top, in: view) }
        // Asked to take the cursor while already on screen (a day chosen in the rail or the calendar).
        if autofocus && !context.coordinator.autofocused {
            controller?.textView = view
            DispatchQueue.main.async {
                view.window?.makeFirstResponder(view)
                context.coordinator.scroll(to: anchor)
            }
        }
        context.coordinator.autofocused = autofocus
        if context.coordinator.organizeRequest != organizeRequest {
            context.coordinator.organizeRequest = organizeRequest
            DispatchQueue.main.async { context.coordinator.save() }
        }
        // The look changed (light ↔ dark): the text was drawn in the old ink, so draw it again.
        if context.coordinator.builtDark != theme.dark {
            context.coordinator.builtDark = theme.dark
            if scrolls { (scroll.documentView as? DocTextView)?.dayRule = NSColor(theme.dayRule) }
            let coordinator = context.coordinator
            coordinator.afterComposing {
                coordinator.syncEdits()
                coordinator.build(coordinator.parent.days, anchor: coordinator.anchor ?? anchor)
            }
            return
        }
        if context.coordinator.rebuildRequest != rebuildRequest {
            // An agent wrote on the page: lines typed since it asked are made items first (it saved the rest), then
            // the page is drawn as stored. (Out of this update: making items changes the store.)
            context.coordinator.rebuildRequest = rebuildRequest
            let coordinator = context.coordinator
            DispatchQueue.main.async {
                coordinator.afterComposing {
                    // Lines typed and items edited since the agent asked (a composition confirmed just now too) are
                    // saved first; then the page is drawn as stored.
                    coordinator.saveTypedLines()
                    coordinator.syncEdits(itemsOnly: true)
                    coordinator.build(coordinator.parent.days, anchor: anchor)
                }
            }
            return
        }
        // Midnight passed: 今天 / 明天 move on, and the writer stays where they are.
        if let today = days.first(where: \.isToday)?.day, let built = context.coordinator.builtToday, built != today {
            context.coordinator.rebuildInPlace(days)
            return
        }
        // Days came or went (the history finished loading, an item landed on a day not on the paper yet):
        // draw again, keeping the reader's place.
        if days.map(\.day) != context.coordinator.builtDays {
            context.coordinator.rebuildInPlace(days)
            jumpIfAsked(context)
            return
        }
        context.coordinator.reconcile(days)
        jumpIfAsked(context)
    }

    /// 跳到日期 / 今天: once the day is on the page, bring it to the top.
    private func jumpIfAsked(_ context: Context) {
        guard context.coordinator.jumped != jump else { return }
        context.coordinator.jumped = jump
        let day = anchor
        DispatchQueue.main.async {
            context.coordinator.scroll(to: day)
            context.coordinator.view?.window?.makeFirstResponder(context.coordinator.view)
        }
    }
}

/// The document's scroll view. The text keeps a readable width, centered, however wide the window is.
final class DocScrollView: NSScrollView {
    var scrolls = true
    /// The journal's date margin, inside the column.
    static let gutter: CGFloat = 112
    static let textWidth: CGFloat = 820 + gutter

    /// Over the page on every Mac. The system sets the other kind again when a mouse is connected or the scroll bars
    /// are always shown: it takes width from the text, and the page broke its lines anew and lost its place.
    override var scrollerStyle: NSScroller.Style {
        get { .overlay }
        set { super.scrollerStyle = .overlay }
    }

    /// A wider or narrower page (the window, the contents beside it) breaks its lines anew: what's being read or
    /// written stays where it is.
    override func setFrameSize(_ size: NSSize) {
        let coordinator = scrolls && abs(size.width - frame.width) > 0.5 ? (documentView as? DocTextView)?.coordinator : nil
        let place = coordinator?.readerPlace()
        super.setFrameSize(size)
        coordinator?.restore(place)
    }

    override func tile() {
        super.tile()
        guard scrolls, let text = documentView as? NSTextView else { return }
        PageZoom.fitWidth(self)
        let side = max(40, (contentView.bounds.width - Self.textWidth) / 2)
        if abs(text.textContainerInset.width - side) > 0.5 { text.textContainerInset = NSSize(width: side, height: 22) }
    }

    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        if scrolls, PageZoom.handle(event) { return true }
        return super.performKeyEquivalent(with: event)
    }

    // A page sitting in another scroll view leaves the wheel to it.
    override func scrollWheel(with event: NSEvent) {
        if scrolls { super.scrollWheel(with: event) } else { nextResponder?.scrollWheel(with: event) }
    }
}

final class DocTextView: NSTextView {
    /// The "#" menu by the cursor (see DocLinks.swift), and the note window opened from a [[link]].
    var hashPanel: NSPanel?
    let hashModel = HashMenuModel()
    var notePeek: NSPopover?

    override func doCommand(by selector: Selector) {
        if hashMenuCommand(selector) { return }
        let before = selectedRange()
        let name = NSStringFromSelector(selector)
        asked = name.hasPrefix("scroll") || name.hasPrefix("page")
        super.doCommand(by: selector)
        asked = false
        if selectedRange() != before { followCaret() }
    }

    /// The text view was just resized to its text. The text system then scrolls to the selection by itself, from
    /// heights it is still guessing: lines arriving from the calendars pushed the page down in dozens of small steps,
    /// and it came to rest somewhere else on every macOS. The page moves for the writer (`followCaret`) and by the
    /// coordinator (`restore`), never for a resize.
    private var justResized = false
    /// Scrolling somebody asked for: a page up or down, the find bar, the caret.
    private var asked = false

    override func setFrameSize(_ size: NSSize) {
        if coordinator?.parent.scrolls == true, size != frame.size, !justResized {
            justResized = true
            DispatchQueue.main.async { [weak self] in self?.justResized = false }
        }
        super.setFrameSize(size)
    }

    override func scrollToVisible(_ rect: NSRect) -> Bool {
        justResized && !asked ? false : super.scrollToVisible(rect)
    }

    override func scroll(_ point: NSPoint) { if !justResized || asked { super.scroll(point) } }

    override func scrollRangeToVisible(_ range: NSRange) {
        guard coordinator?.parent.scrolls == true, let storage = textStorage else { return super.scrollRangeToVisible(range) }
        // Everything above it laid out first: its place is known, not guessed.
        layoutManager?.ensureLayout(forCharacterRange: NSRange(location: 0, length: min(NSMaxRange(range), storage.length)))
        let before = asked
        asked = true
        super.scrollRangeToVisible(range)
        asked = before
    }

    /// The line being written stays in the window.
    private func followCaret() {
        guard coordinator?.parent.scrolls == true, coordinator?.applying == false, window?.firstResponder === self,
              selectedRange().length == 0 else { return }
        scrollRangeToVisible(selectedRange())
    }

    override func setMarkedText(_ string: Any, selectedRange: NSRange, replacementRange: NSRange) {
        super.setMarkedText(string, selectedRange: selectedRange, replacementRange: replacementRange)
        followCaret()
    }

    /// A selection going away is drawn away everywhere it was: formatting it (striking a line through, which
    /// redraws the line as done) can leave its old highlight on screen otherwise.
    override func setSelectedRanges(_ ranges: [NSValue], affinity: NSSelectionAffinity, stillSelecting: Bool) {
        let old = selectionArea()
        super.setSelectedRanges(ranges, affinity: affinity, stillSelecting: stillSelecting)
        // Where the selection was is drawn again, a little wider than its highlight (a click elsewhere clears the
        // selection on mouse down, and the highlight's top edge was left on screen).
        if let old { setNeedsDisplay(old) }
    }

    weak var coordinator: DocCoordinator?
    /// A hairline above every day but the first, across the column of text: the days read as entries, not as
    /// headings floating in the page (nil: none, as in a single day's page).
    var dayRule: NSColor? { didSet { needsDisplay = true } }

    /// The journal layout's margin for the dates, to the left of the writing (0: none).
    var gutter: CGFloat = 0 {
        didSet { textContainer?.lineFragmentPadding = gutter; needsDisplay = true }
    }

    override func drawBackground(in rect: NSRect) {
        super.drawBackground(in: rect)
        drawGutter(in: rect)
        if coordinator?.todayHost != nil { DispatchQueue.main.async { [weak self] in self?.placeToday() } }
        guard let dayRule, let layout = layoutManager, let container = textContainer, let storage = textStorage,
              storage.length > 0 else { return }
        let origin = textContainerOrigin
        let visible = rect.offsetBy(dx: -origin.x, dy: -origin.y)
        let glyphs = layout.glyphRange(forBoundingRectWithoutAdditionalLayout: visible, in: container)
        let characters = layout.characterRange(forGlyphRange: glyphs, actualGlyphRange: nil)
        let left = textContainerInset.width, width = max(0, bounds.width - textContainerInset.width * 2)
        dayRule.setFill()
        storage.enumerateAttribute(.asmoDay, in: characters) { value, range, _ in
            guard value != nil, range.location > 0 else { return }
            let range = (storage.string as NSString).paragraphRange(for: NSRange(location: range.location, length: 0))
            let glyph = layout.glyphIndexForCharacter(at: range.location)
            let line = layout.lineFragmentRect(forGlyphAt: glyph, effectiveRange: nil)
            // The heading's line starts with its space above: the rule sits in that space, nearer the day above.
            // (Height given to the day above for its two-line date belongs above the rule.)
            let room = coordinator?.labelRoom(above: range.location, in: storage) ?? 0
            let y = (line.minY + origin.y + 3 + room).rounded(.down) + 0.5
            NSRect(x: left, y: y - 0.5, width: width, height: 1).intersection(rect).fill()
        }
    }
    private var todayIndex = 0

    /// The cursor is in something shown inside the page (长期目标 written in place).
    var holdsInnerFocus: Bool {
        guard let inner = window?.firstResponder as? NSView, inner !== self else { return false }
        return inner.isDescendant(of: self)
    }

    /// Today's heading (the one marked `.asmoToday`), found again only when the text before it changed.
    func todayHeading() -> NSRange? {
        guard let storage = textStorage, storage.length > 0 else { return nil }
        if todayIndex < storage.length, storage.attribute(.asmoToday, at: todayIndex, effectiveRange: nil) != nil {
            var range = NSRange()
            _ = storage.attribute(.asmoToday, at: todayIndex, effectiveRange: &range)
            if range.location == todayIndex { return range }
        }
        var found: NSRange?
        storage.enumerateAttribute(.asmoToday, in: NSRange(location: 0, length: storage.length)) { value, range, stop in
            if value != nil { found = range; stop.pointee = true }
        }
        if let found { todayIndex = found.location }
        return found
    }

    /// The top of today sits in the room above today's heading, across the days' column (date margin included).
    func placeToday() {
        guard let host = coordinator?.todayHost, let layout = layoutManager, let range = todayHeading() else {
            coordinator?.todayHost?.isHidden = true; return
        }
        let line = layout.lineFragmentRect(forGlyphAt: layout.glyphIndexForCharacter(at: range.location), effectiveRange: nil)
        let origin = textContainerOrigin
        let space = coordinator?.todaySpace ?? 0
        let frame = NSRect(x: textContainerInset.width, y: (origin.y + line.minY + 10 + (coordinator?.todayRoom ?? 0)).rounded(),
                           width: max(0, bounds.width - textContainerInset.width * 2), height: space).integral
        if host.frame != frame { host.frame = frame }
        if host.isHidden { host.isHidden = false }
    }

    /// Each day's date, in the margin, level with the day's first line.
    private func drawGutter(in rect: NSRect) {
        guard gutter > 0, let layout = layoutManager, let container = textContainer, let storage = textStorage,
              storage.length > 0 else { return }
        let origin = textContainerOrigin
        // A label hangs below its heading: look a little above what's being drawn for headings whose label reaches in.
        let visible = rect.offsetBy(dx: -origin.x, dy: -origin.y).insetBy(dx: 0, dy: -60)
        let glyphs = layout.glyphRange(forBoundingRectWithoutAdditionalLayout: visible, in: container)
        let characters = layout.characterRange(forGlyphRange: glyphs, actualGlyphRange: nil)
        let string = storage.string as NSString
        storage.enumerateAttribute(.asmoGutter, in: characters) { value, range, _ in
            guard let label = value as? NSAttributedString else { return }
            let heading = string.paragraphRange(for: NSRange(location: range.location, length: 0))
            guard NSMaxRange(heading) < storage.length || heading.location == range.location else { return }
            // The day's first line: right after the heading.
            let next = min(NSMaxRange(heading), storage.length - 1)
            let line = layout.lineFragmentRect(forGlyphAt: layout.glyphIndexForCharacter(at: next), effectiveRange: nil)
            let used = layout.lineFragmentUsedRect(forGlyphAt: layout.glyphIndexForCharacter(at: next), effectiveRange: nil)
            let top = origin.y + (NSMaxRange(heading) >= storage.length ? line.maxY : max(line.minY, used.minY))
            let box = NSRect(x: origin.x, y: top + 2, width: gutter - 16, height: 60)
            guard box.intersects(rect) else { return }
            label.draw(with: box, options: [.usesLineFragmentOrigin, .truncatesLastVisibleLine])
        }
    }

    /// The page's own undo history (the window's shared one outlived the page and crashed on ⌘Z).
    private let pageUndo = UndoManager()
    override var undoManager: UndoManager? { pageUndo }

    // ⌘Z / ⇧⌘Z reach this view before the window (whose own history this page doesn't use).
    @objc func undo(_ sender: Any?) {
        if pageUndo.canUndo { pageUndo.undo() } else { NSSound.beep() }
    }

    @objc func redo(_ sender: Any?) {
        if pageUndo.canRedo { pageUndo.redo() } else { NSSound.beep() }
    }

    override func validateUserInterfaceItem(_ item: any NSValidatedUserInterfaceItem) -> Bool {
        if item.action == #selector(undo(_:)) { return pageUndo.canUndo }
        if item.action == #selector(redo(_:)) { return pageUndo.canRedo }
        return super.validateUserInterfaceItem(item)
    }

    override var intrinsicContentSize: NSSize {
        guard let container = textContainer, let layout = layoutManager else { return super.intrinsicContentSize }
        layout.ensureLayout(for: container)
        return NSSize(width: NSView.noIntrinsicMetric, height: ceil(layout.usedRect(for: container).height + textContainerInset.height * 2 + 8))
    }

    override func didChangeText() {
        super.didChangeText()
        invalidateIntrinsicContentSize()
        followCaret()
    }

    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        if event.modifierFlags.intersection(.deviceIndependentFlagsMask) == .command {
            // Physical [ and ] keys (33, 30), so it works with a Chinese input method too (where "[" types "【").
            if event.keyCode == 33 { coordinator?.parent.actions.navigate(-1); return true }
            if event.keyCode == 30 { coordinator?.parent.actions.navigate(1); return true }
            // ⌘K: link the selection (the physical K key, whatever the input method).
            if event.keyCode == 40 { coordinator?.parent.controller?.link(); return true }
        }
        return super.performKeyEquivalent(with: event)
    }

    /// Copying lines also puts them on the clipboard as the list they are (see `.asmoOutline`).
    override func writeSelection(to pboard: NSPasteboard, types: [NSPasteboard.PasteboardType]) -> Bool {
        let ok = super.writeSelection(to: pboard, types: types)
        if ok, let outline = coordinator?.outline(of: selectedRange()) {
            pboard.addTypes([.asmoOutline], owner: nil)
            pboard.setString(outline, forType: .asmoOutline)
        }
        return ok
    }

    // Pasting and dropping: links become cards, pictures and videos are shown, Markdown is drawn (DocPaste).
    override func paste(_ sender: Any?) {
        if let body = coordinator?.writingAttributes, DocPaste.insert(from: .general, into: self, body: body) { return }
        super.paste(sender)
    }

    /// ⌥⇧⌘V: the words alone, in the page's style.
    override func pasteAsPlainText(_ sender: Any?) {
        guard let text = NSPasteboard.general.string(forType: .string), let body = coordinator?.writingAttributes else {
            super.pasteAsPlainText(sender); return
        }
        insertText(NSAttributedString(string: text, attributes: body), replacementRange: selectedRange())
    }

    override func performDragOperation(_ sender: any NSDraggingInfo) -> Bool {
        // Text dragged within the page moves as usual; things from elsewhere land where they're dropped.
        if (sender.draggingSource as? NSTextView) !== self, let body = coordinator?.writingAttributes {
            let point = convert(sender.draggingLocation, from: nil)
            let index = characterIndexForInsertion(at: point)
            let saved = selectedRange()
            setSelectedRange(NSRange(location: index, length: 0))
            if DocPaste.insert(from: sender.draggingPasteboard, into: self, body: body) {
                window?.makeFirstResponder(self)
                return true
            }
            setSelectedRange(saved)
        }
        return super.performDragOperation(sender)
    }

    override func resignFirstResponder() -> Bool {
        let ok = super.resignFirstResponder()
        hideHashMenu()
        guard ok else { return ok }
        // The cursor went into what's shown inside the page (长期目标 written in place): saved once its opening
        // has played, so the motion doesn't stall on it. Anywhere else: saved now.
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            if let inner = self.window?.firstResponder as? NSView, inner.isDescendant(of: self) {
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { [weak self] in self?.coordinator?.save() }
            } else {
                self.coordinator?.save()
            }
        }
        return ok
    }

    override func becomeFirstResponder() -> Bool {
        let ok = super.becomeFirstResponder()
        if ok, let coordinator {
            coordinator.parent.controller?.textView = self
            coordinator.parent.actions.focused(coordinator.parent.anchor)
        }
        return ok
    }

    // MARK: The bar next to a selection

    private var selectionBar: NSHostingView<SelectionBar>?
    private var selectionBarWork: DispatchWorkItem?

    /// Shows the format bar by the selected words (once the mouse is up and the selection has settled), or hides it.
    func refreshSelectionBar(after delay: TimeInterval = 0.12) {
        selectionBarWork?.cancel()
        guard selectedRange().length > 0 else { hideSelectionBar(); return }
        let work = DispatchWorkItem { [weak self] in self?.placeSelectionBar() }
        selectionBarWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: work)
    }

    func hideSelectionBar() {
        selectionBarWork?.cancel()
        guard let bar = selectionBar, !bar.isHidden else { return }
        bar.isHidden = true
    }

    private func placeSelectionBar() {
        let selection = selectedRange()
        guard selection.length > 0, NSEvent.pressedMouseButtons & 1 == 0, window?.firstResponder === self,
              let coordinator, let controller = coordinator.parent.controller,
              let layout = layoutManager, let container = textContainer, let storage = textStorage else { hideSelectionBar(); return }
        // Only words: a selection of nothing but line breaks or pictures has nothing to format.
        let text = (storage.string as NSString).substring(with: selection)
        guard !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { hideSelectionBar(); return }
        let bar: NSHostingView<SelectionBar>
        if let existing = selectionBar {
            bar = existing
            bar.rootView = SelectionBar(controller: controller, theme: coordinator.parent.theme)
        } else {
            bar = NSHostingView(rootView: SelectionBar(controller: controller, theme: coordinator.parent.theme))
            addSubview(bar)
            selectionBar = bar
        }
        let size = bar.fittingSize
        let glyphs = layout.glyphRange(forCharacterRange: selection, actualCharacterRange: nil)
        let origin = textContainerOrigin
        // The first and last lines of the selection.
        let first = layout.lineFragmentUsedRect(forGlyphAt: glyphs.location, effectiveRange: nil)
        let last = layout.lineFragmentUsedRect(forGlyphAt: max(glyphs.location, NSMaxRange(glyphs) - 1), effectiveRange: nil)
        let startX = layout.boundingRect(forGlyphRange: NSRange(location: glyphs.location, length: 1), in: container).minX
        let whole = layout.boundingRect(forGlyphRange: glyphs, in: container)
        let middle = first.minY == last.minY ? whole.midX : (startX + first.maxX) / 2
        var x = origin.x + middle - size.width / 2
        x = max(0, min(x, bounds.width - size.width))
        // Above the selection; below it when the top of the window is in the way.
        var y = origin.y + first.minY - size.height + 6
        if y < visibleRect.minY { y = origin.y + last.maxY - 6 }
        bar.frame = NSRect(x: x.rounded(), y: y.rounded(), width: size.width, height: size.height)
        if bar.isHidden || bar.alphaValue < 1 {
            bar.isHidden = false
            bar.alphaValue = 0
            NSAnimationContext.runAnimationGroup { context in
                context.duration = 0.14
                bar.animator().alphaValue = 1
            }
        }
    }

    override func mouseDown(with event: NSEvent) {
        hideSelectionBar()
        defer { refreshSelectionBar(after: 0.05) }
        // Clicking a checkbox toggles the item instead of placing the cursor.
        let point = convert(event.locationInWindow, from: nil)
        if let index = characterIndex(at: point), let storage = textStorage, index < storage.length,
           storage.attribute(.asmoTag, at: index, effectiveRange: nil) != nil,
           let id = storage.attribute(.asmoLine, at: max(0, (storage.string as NSString).paragraphRange(for: NSRange(location: index, length: 0)).location), effectiveRange: nil) as? String
            ?? storage.attribute(.asmoLine, at: max(0, index - 1), effectiveRange: nil) as? String {
            coordinator?.parent.actions.editTag(id)
            return
        }
        // A link card or video poster: a single click opens it (a double click still selects it).
        if event.clickCount == 1, let index = characterIndex(at: point), let storage = textStorage, index < storage.length,
           storage.attribute(.attachment, at: index, effectiveRange: nil) != nil,
           let link = storage.attribute(.link, at: index, effectiveRange: nil) {
            let url = (link as? URL) ?? (link as? String).flatMap(URL.init(string:))
            if let url { NSWorkspace.shared.open(url); return }
        }
        // A click on an item's bullet (or checkbox) checks it off, or back on: the bullet goes grey and the line
        // is struck through.
        if event.clickCount == 1, let index = characterIndex(at: point), let storage = textStorage, index < storage.length,
           storage.attribute(.asmoCheck, at: index, effectiveRange: nil) != nil {
            coordinator?.toggleCheck(at: index)
            return
        }
        super.mouseDown(with: event)
    }

    private func characterIndex(at point: NSPoint) -> Int? {
        guard let layout = layoutManager, let container = textContainer else { return nil }
        let local = NSPoint(x: point.x - textContainerOrigin.x, y: point.y - textContainerOrigin.y)
        var fraction: CGFloat = 0
        let glyph = layout.glyphIndex(for: local, in: container, fractionOfDistanceThroughGlyph: &fraction)
        let rect = layout.boundingRect(forGlyphRange: NSRange(location: glyph, length: 1), in: container)
        guard rect.insetBy(dx: -3, dy: -3).contains(local) else { return nil }
        return layout.characterIndexForGlyph(at: glyph)
    }
}

// MARK: Coordinator

final class DocCoordinator: NSObject, NSTextViewDelegate, NSTextStorageDelegate {
    /// Typed and pasted text gets the shared fonts before the text system substitutes its own.
    func textStorage(_ textStorage: NSTextStorage, willProcessEditing editedMask: NSTextStorageEditActions,
                     range editedRange: NSRange, changeInLength delta: Int) {
        SharedFonts.apply(to: textStorage, in: editedRange)
    }

    var parent: DayDocumentView
    weak var view: DocTextView?
    var anchor: PlanDate?
    /// The page was last told to take the cursor (so it takes it once per request).
    var autofocused = false
    /// Last drawn signature for each line id, to notice changes made elsewhere.
    private var drawn: [String: String] = [:]
    private var kinds: [String: DocLine.Kind] = [:]
    private var lineDays: [String: PlanDate] = [:]
    private(set) var applying = false
    /// An edit moved off a heading or read-only line is being made: let it through.
    private var redirecting = false
    /// Text typed on a heading, waiting to be put on the day's line.
    private var redirectBuffer: String?
    /// The page is being saved to the store.
    private var syncing = false
    /// The days drawn, in order: when the list changes the page is drawn again.
    var builtDays: [PlanDate] = []
    /// The last 跳到日期 handled.
    var jumped = 0
    /// Changes to the text so far, and the height last measured for it.
    var edits = 0
    var measured: (width: CGFloat, edits: Int, min: CGFloat, height: CGFloat)?
    var scrollObserver: NSObjectProtocol?

    // MARK: The top of today

    /// What `topOfToday` shows, hosted in the text view and kept in the room above today's heading.
    var todayHost: NSHostingView<AnyView>?
    /// The room it takes (its measured height).
    var todaySpace: CGFloat = 44

    func hostToday(_ content: AnyView, in view: DocTextView) {
        let root = AnyView(content
            .fixedSize(horizontal: false, vertical: true)
            .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { [weak self] height in
                DispatchQueue.main.async { self?.setTodaySpace(height) }
            }
            .frame(maxHeight: .infinity, alignment: .top)
            .inAppLanguage())
        if let host = todayHost { host.rootView = root; return }
        let host = NSHostingView(rootView: root)
        host.sizingOptions = []
        // Its room opens and closes like a drawer: what doesn't fit yet is hidden, not drawn over the days.
        host.clipsToBounds = true
        host.isHidden = true
        view.addSubview(host)
        todayHost = host
    }

    /// Where the room is going (the height last measured), and the animation taking it there.
    var spaceTarget: CGFloat = 44
    private var spaceTimer: Timer?
    private var spaceMeasured = false

    /// Today's room grows or shrinks with what's in it, the days below gliding with it (0.26 s, ease in and out),
    /// the section revealed or put away as it goes. Only the heading's space above changes, not the text.
    func setTodaySpace(_ height: CGFloat) {
        let height = ceil(height)
        guard height > 0, abs(height - spaceTarget) > 0.5 || !spaceMeasured else { return }
        spaceTarget = height
        spaceTimer?.invalidate()
        // The first measure (the page just drawn) and a page not on screen: straight there.
        guard spaceMeasured, view?.window?.isVisible == true, !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion else {
            spaceMeasured = true
            applyTodaySpace(height)
            return
        }
        let from = todaySpace, started = CACurrentMediaTime(), duration = 0.26
        let timer = Timer(timeInterval: 1.0 / 120, repeats: true) { [weak self] timer in
            MainActor.assumeIsolated {
                guard let self else { timer.invalidate(); return }
                let t = min(1, (CACurrentMediaTime() - started) / duration)
                let eased = t < 0.5 ? 4 * t * t * t : 1 - pow(-2 * t + 2, 3) / 2
                self.applyTodaySpace(from + (height - from) * eased)
                if t >= 1 { timer.invalidate(); self.spaceTimer = nil }
            }
        }
        RunLoop.main.add(timer, forMode: .common)
        spaceTimer = timer
    }

    /// The space above a day's heading (above today's: the room for its top section too).
    private func headingSpace(today: Bool) -> CGFloat { 16 + (today ? todaySpace + 10 : 0) }

    /// How much of the space above this heading was given to the day above it by `roomForLabels`.
    func labelRoom(above heading: Int, in storage: NSTextStorage) -> CGFloat {
        guard parent.scrolls, let style = storage.attribute(.paragraphStyle, at: heading, effectiveRange: nil) as? NSParagraphStyle else { return 0 }
        if storage.attribute(.asmoToday, at: heading, effectiveRange: nil) != nil { return todayRoom }
        return max(0, style.paragraphSpacingBefore - headingSpace(today: false))
    }

    /// What today's heading has above it for yesterday's label (see `roomForLabels`).
    private(set) var todayRoom: CGFloat = 0

    /// A date in the margin with a second line under it (今天, 明天, 这个月里) is taller than a day with one line:
    /// that day gets the missing height, or its label ran into the rule and the next date (every new planner's
    /// first screen). Goes away as soon as the day has a second line.
    func roomForLabels() {
        guard parent.scrolls, let view, let storage = view.textStorage, storage.length > 0 else { return }
        let string = storage.string as NSString
        var short: Bool?   // whether the day above has a two-line label and only one line of its own
        var changes: [(NSRange, CGFloat, Bool)] = []
        storage.enumerateAttribute(.asmoGutter, in: NSRange(location: 0, length: storage.length)) { value, range, _ in
            guard let label = value as? NSAttributedString else { return }
            let heading = string.paragraphRange(for: NSRange(location: range.location, length: 0))
            let today = storage.attribute(.asmoToday, at: range.location, effectiveRange: nil) != nil
            let extra: CGFloat = short == true ? 20 : 0
            if today { todayRoom = extra }
            changes.append((heading, headingSpace(today: today) + extra, today))
            let first = NSMaxRange(heading)
            short = false
            guard label.string.contains("\n"), first < string.length else { return }
            let next = NSMaxRange(string.paragraphRange(for: NSRange(location: first, length: 0)))
            short = next < storage.length && storage.attribute(.asmoDay, at: next, effectiveRange: nil) != nil
        }
        var edited = false
        for (heading, space, _) in changes {
            guard let style = storage.attribute(.paragraphStyle, at: heading.location, effectiveRange: nil) as? NSParagraphStyle,
                  abs(style.paragraphSpacingBefore - space) > 0.5,
                  let changed = style.mutableCopy() as? NSMutableParagraphStyle else { continue }
            if !edited { storage.beginEditing(); edited = true }
            changed.paragraphSpacingBefore = space
            storage.addAttribute(.paragraphStyle, value: changed, range: heading)
        }
        if edited {
            storage.endEditing()
            view.placeToday()
            view.needsDisplay = true
        }
    }

    private func applyTodaySpace(_ height: CGFloat) {
        #if DEBUG
        let started = Date.now
        defer { PerfLog.note("todaySpace", since: started) }
        #endif
        todaySpace = height
        guard let view, let storage = view.textStorage, let range = view.todayHeading() else { return }
        let paragraph = ((storage.attribute(.paragraphStyle, at: range.location, effectiveRange: nil) as? NSParagraphStyle)?
            .mutableCopy() as? NSMutableParagraphStyle) ?? NSMutableParagraphStyle()
        paragraph.paragraphSpacingBefore = headingSpace(today: true) + todayRoom
        let paragraphRange = (storage.string as NSString).paragraphRange(for: NSRange(location: range.location, length: 0))
        // What's above the section stays where it is on screen: only what's below it moves (the text system
        // otherwise kept the lines under the caret in place, and the section's top went off the window).
        let clip = view.enclosingScrollView?.contentView
        let kept = clip?.bounds.origin
        storage.beginEditing()
        storage.addAttribute(.paragraphStyle, value: paragraph, range: paragraphRange)
        storage.endEditing()
        if let clip, let kept, let layout = view.layoutManager, let container = view.textContainer {
            layout.ensureLayout(forBoundingRect: clip.bounds.insetBy(dx: 0, dy: -200), in: container)
            if clip.bounds.origin != kept {
                clip.scroll(to: kept)
                view.enclosingScrollView?.reflectScrolledClipView(clip)
            }
        }
        view.placeToday()
        view.needsDisplay = true
    }
    /// The day last reported at the top of the window.
    private var shownDay: PlanDate?

    /// The window moved: tell the sidebar which day is at its top (only when that day changes).
    /// The end that was last reported (once per end).
    private var endReportedFor: PlanDate?

    func scrolled() {
        // The end is "its last days are on screen", read from what is laid out there (the document's height is an
        // estimate until it has all been laid out).
        if let reachedEnd = parent.reachedEnd, let near = parent.endsNear, near != endReportedFor,
           let view, let layout = view.layoutManager, let container = view.textContainer,
           let clip = view.enclosingScrollView?.contentView, let storage = view.textStorage, storage.length > 0 {
            let point = NSPoint(x: view.textContainerInset.width + 1, y: clip.bounds.maxY - view.textContainerInset.height - 1)
            let index = min(storage.length - 1, layout.characterIndex(for: point, in: container, fractionOfDistanceBetweenInsertionPoints: nil))
            // Further down than that run are only far-off days with something planned: days added to the run go in above
            // them, so a reader down there would ask for more after every one, month after month.
            let above = NSPoint(x: point.x, y: clip.bounds.minY - view.textContainerInset.height + 1)
            let first = min(storage.length - 1, layout.characterIndex(for: above, in: container, fractionOfDistanceBetweenInsertionPoints: nil))
            if let bottom = day(at: index), bottom >= near, let top = day(at: first), builtDays.filter({ $0 >= near }).prefix(4).contains(where: { $0 >= top }) {
                endReportedFor = near
                DispatchQueue.main.async { reachedEnd() }
            }
        }
        guard let report = parent.visibleDay, let view, let layout = view.layoutManager, let container = view.textContainer,
              let clip = view.enclosingScrollView?.contentView, let storage = view.textStorage, storage.length > 0 else { return }
        let point = NSPoint(x: view.textContainerInset.width + 1, y: clip.bounds.minY - view.textContainerInset.height + 40)
        let index = min(storage.length - 1, layout.characterIndex(for: point, in: container, fractionOfDistanceBetweenInsertionPoints: nil))
        guard let found = day(at: index), found != shownDay else { return }
        shownDay = found
        report(found)
    }
    /// What the page was last brought up to date with.
    private var reconciled: [DocDay] = []
    /// Days that had a saved page when drawn (emptying one must still be saved).
    private var daysWithNotes = Set<PlanDate>()
    /// Heading keys already read back into days.
    private var dayKeys: [String: PlanDate?] = [:]
    /// Item ids the stored data has shown at least once. A line is only removed for a missing item when the
    /// item was confirmed before — a line just written may be ahead of the data refresh.
    private var confirmed = Set<String>()
    var organizeRequest = 0
    var rebuildRequest = 0
    /// The look the text was last drawn for.
    var builtDark: Bool?
    /// The day drawn as 今天 (midnight passing redraws the labels).
    var builtToday: PlanDate?
    private var pendingSync: DispatchWorkItem?
    /// Items whose lines were deleted on this page (kept out of redraws until the store drops them).
    private var removedHere: [String: Date] = [:]
    /// What each item line last pushed to the store, field by field: a save pushes only what the page changed since.
    private var synced: [String: PageLineState] = [:]
    /// The id of the item line above each item line as last saved.
    private var syncedAfter: [String: String] = [:]
    /// The page's free writing as last saved, per day (unchanged writing isn't re-encoded on every pause).
    private var savedNotes: [PlanDate: (text: NSAttributedString?, pending: [String], anchors: [String])] = [:]
    /// Lines the store put on the page (an agent's item): taken away by ⌘Z, the item stays and comes back.
    private var storeAdded = Set<String>()
    /// Of those, the ones ⌘Z just took away.
    private var undoneInserts = Set<String>()
    /// An edit is replacing all of an item's line: the words it leaves are still that item.
    private var keepIdentity: (id: String, kind: String, line: Int)?
    /// Putting a day's items in order waits while a line between them is being written (where that line starts).
    private var waitingOrderAt: Int?
    /// A line whose time or day waits until the writer is done with it (where that line starts): nothing is read out
    /// of a line, and no line moves, while the cursor is still on it.
    private var writingLineAt: Int?
    /// A time was just read out of a line: the move to its place that follows is one step with it, for ⌘Z.
    private var readTimeNow = false
    /// Items a line sent to another day just became: their lines being put in there is one step with it, for ⌘Z.
    private var sentAway = Set<String>()
    /// Item lines given another time by writing it: redrawn as a step ⌘Z can take back.
    private var retimed = Set<String>()
    /// Words ⌘Z put back in place of the time read from them, by line: read as words from then on.
    private var refused: [String: String] = [:]
    /// An item line emptied with the cursor still on it: saved (the item deleted) when the cursor leaves it.
    private var emptiedUnderCursor: String?
    /// A save the store refused is tried again soon.
    private var retryingFailedSave = false

    private var agentWrites: NSObjectProtocol?

    init(_ parent: DayDocumentView) {
        self.parent = parent
        super.init()
        // An agent is about to write on a page shown here: save what is being typed first, so its change lands on
        // top of the latest text (the app then redraws the page).
        DocCoordinator.composingNow = { [weak self] in self?.view?.hasMarkedText() == true }
        agentWrites = NotificationCenter.default.addObserver(forName: .asmoPageWillChange, object: nil, queue: nil) { [weak self] note in
            guard let self, let key = note.object as? String, self.parent.days.contains(where: { $0.day.key == key }) else { return }
            self.pendingSync?.cancel()
            self.syncEdits()
        }
        // Switching to another app (Reminders, Calendar, the phone's mirror): what was written is saved now, the
        // line being written included, so it reaches Calendar and Reminders without waiting.
        leaving.append(NotificationCenter.default.addObserver(forName: NSApplication.willResignActiveNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.save() }
        })
        // Quitting: saved as is (a line still in an input method's composition is made an item on the next launch).
        leaving.append(NotificationCenter.default.addObserver(forName: NSApplication.willTerminateNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.save(leaving: true) }
        })
    }

    private var leaving: [NSObjectProtocol] = []
    /// The page just drawn had typed lines not saved as items yet.
    private var restoredPending = false

    deinit {
        if let agentWrites { NotificationCenter.default.removeObserver(agentWrites) }
        for observer in leaving { NotificationCenter.default.removeObserver(observer) }
    }

    /// The app changed the characters without the text view's undo (drawing the page, an item changed or removed
    /// elsewhere): the typed history no longer matches the text, so it is dropped.
    /// An input-method composition is open on the page (an agent waits for it before writing a page).
    nonisolated(unsafe) static var composingNow: () -> Bool = { false }

    func resetUndo() {
        // The text view would otherwise add the next keystrokes to its record of the typing before, and ⌘Z of
        // those would put back that typing's text in place of what is drawn now.
        view?.breakUndoCoalescing()
        guard let undo = view?.undoManager else { return }
        undo.removeAllActions()
        // Items deleted from the page a moment ago (a repeating line, whose other days were just taken off the
        // page): ⌘Z still brings them back, through the store, now that the typing history is gone.
        let recent = removedHere.filter { $0.value > Date.now.addingTimeInterval(-60) }.map(\.key)
        guard !recent.isEmpty else { return }
        let open = undo.groupingLevel == 0
        if open { undo.beginUndoGrouping() }
        undo.registerUndo(withTarget: self) { coordinator in
            for id in recent where coordinator.removedHere[id] != nil {
                if coordinator.parent.actions.restore(id) {
                    coordinator.removedHere[id] = nil
                    coordinator.synced[id] = nil
                }
            }
        }
        if open { undo.endUndoGrouping() }
    }

    /// The app changes the page's characters (an agent's item put in, the items put in time order) as a step of
    /// its own in the history, so what ⌘Z can take back before it stays.
    @discardableResult
    private func replaceUndoably(_ range: NSRange, with text: NSAttributedString, andBefore: Bool = false) -> Bool {
        guard let view, let storage = view.textStorage, NSMaxRange(range) <= storage.length else { return false }
        view.breakUndoCoalescing()
        var done = false
        asOwnStep {
            guard view.shouldChangeText(in: range, replacementString: text.string) else { return }
            storage.replaceCharacters(in: range, with: text)
            view.didChangeText()
            done = true
            // Taken back together with the step before it.
            if andBefore {
                view.undoManager?.registerUndo(withTarget: self) { coordinator in
                    DispatchQueue.main.async { coordinator.view?.undoManager?.undo() }
                }
            }
        }
        view.breakUndoCoalescing()
        return done
    }

    /// A change the app makes outside a keystroke (from a timer): a closed step of its own. Left to the undo
    /// manager's grouping by event, it would share a step with the next keystroke, and ⌘Z of a line deleted right
    /// after would take back the line's drawing too.
    private func asOwnStep(_ change: () -> Void) {
        guard let undo = view?.undoManager else { change(); return }
        // Outside an event, grouping by event would open a second, outer group here that stays open until the next
        // event. (Inside one, this is a group within the event's.)
        let byEvent = undo.groupsByEvent
        if undo.groupingLevel == 0 { undo.groupsByEvent = false }
        undo.beginUndoGrouping()
        change()
        view?.breakUndoCoalescing()
        undo.endUndoGrouping()
        undo.groupsByEvent = byEvent
    }

    private var theme: PlannerTheme { parent.theme }
    private var bodyFont: NSFont { .systemFont(ofSize: 15) }
    private var ink: NSColor { NSColor(theme.ink) }
    private var quiet: NSColor { NSColor(theme.quiet) }
    private var accent: NSColor { NSColor(theme.accent) }

    /// What plain writing looks like (for pasting).
    var writingAttributes: [NSAttributedString.Key: Any] { bodyAttributes }

    private var bodyAttributes: [NSAttributedString.Key: Any] {
        let paragraph = NSMutableParagraphStyle()
        paragraph.lineSpacing = 3
        paragraph.paragraphSpacing = 4
        paragraph.defaultTabInterval = 26
        paragraph.tabStops = []
        return [.font: bodyFont, .foregroundColor: ink, .paragraphStyle: paragraph]
    }

    // MARK: Building

    /// Draws the days again without moving the reader: the cursor keeps its distance from the end (what changes,
    /// like the "今天" label at midnight, is above it) and the scroll position stays.
    /// Runs `work` once no input-method composition is open (drawing the page again would end it, keeping its
    /// unconfirmed letters).
    func afterComposing(_ work: @escaping () -> Void) {
        guard view?.hasMarkedText() == true else { work(); return }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { [weak self] in self?.afterComposing(work) }
    }

    func rebuildInPlace(_ days: [DocDay]) {
        guard let view, let storage = view.textStorage else { return }
        if view.hasMarkedText() {
            afterComposing { [weak self] in
                guard let self else { return }
                self.rebuildInPlace(self.parent.days)
            }
            return
        }
        // Asked while the page is being saved (the store answered right away): draw once the save is done.
        if syncing {
            DispatchQueue.main.async { [weak self] in
                guard let self else { return }
                let latest = self.parent.days
                if latest.map(\.day) != self.builtDays { self.rebuildInPlace(latest) }
            }
            return
        }
        syncEdits()
        let cursor = view.selectedRange().location
        let fromEnd = storage.length - cursor
        // The line the cursor is in (its text and day) and how far into it: found again after drawing.
        let before = paragraphs()
        let here = before.first { NSLocationInRange(cursor, $0.range) }
            // The very end of the page, after its last break, is that last line's.
            ?? before.last.flatMap { cursor >= $0.range.location ? $0 : nil }
        // What's at the top of the window, and how far below the top: found again after drawing, so days added
        // above (the history) don't move what the reader is looking at.
        let clip = view.enclosingScrollView?.contentView
        var topLine: (paragraph: Paragraph, offset: CGFloat)?
        if let clip, let layout = view.layoutManager, let container = view.textContainer {
            let point = NSPoint(x: 1, y: clip.bounds.minY - view.textContainerInset.height + 1)
            let index = layout.characterIndex(for: point, in: container, fractionOfDistanceBetweenInsertionPoints: nil)
            if let found = before.last(where: { $0.range.location <= index }) {
                let glyphs = layout.glyphRange(forCharacterRange: NSRange(location: found.range.location, length: 0), actualCharacterRange: nil)
                let y = layout.lineFragmentRect(forGlyphAt: min(glyphs.location, max(0, layout.numberOfGlyphs - 1)), effectiveRange: nil).minY
                topLine = (found, clip.bounds.minY - (y + view.textContainerInset.height))
            }
        }
        let hadFocus = view.window?.firstResponder === view
        let place = readerPlace(before)
        build(days, anchor: anchor ?? days.first?.day ?? PlanDate.from(.now, calendar: .current), scrolls: false)
        let after = paragraphs()
        var location = max(0, min(storage.length, storage.length - fromEnd))
        if let here, let again = after.first(where: { $0.text == here.text && $0.day == here.day && $0.isHeading == here.isHeading }) {
            location = min(storage.length, again.range.location + min(cursor - here.range.location, max(0, again.range.length - 1)))
        } else if let here, let day = here.day {
            // Drawn differently now (an empty line got its bullet): the same line of the same day.
            let index = before.filter { $0.day == day }.firstIndex { $0.range.location == here.range.location } ?? 0
            let lines = after.filter { $0.day == day }
            if !lines.isEmpty {
                let line = lines[min(index, lines.count - 1)]
                location = line.range.location + max(0, line.range.length - 1)
            }
        }
        applying = true
        view.setSelectedRange(NSRange(location: location, length: 0))
        applying = false
        var byLine = false
        if case .item = place { byLine = true }
        if let place, !byLine {
            restore(place)
        } else if let clip, let topLine, let layout = view.layoutManager, let container = view.textContainer,
           let again = after.first(where: { $0.text == topLine.paragraph.text && $0.day == topLine.paragraph.day && $0.isHeading == topLine.paragraph.isHeading }) {
            layout.ensureLayout(for: container)
            let glyphs = layout.glyphRange(forCharacterRange: NSRange(location: again.range.location, length: 0), actualCharacterRange: nil)
            let y = layout.lineFragmentRect(forGlyphAt: min(glyphs.location, max(0, layout.numberOfGlyphs - 1)), effectiveRange: nil).minY
            clip.scroll(to: NSPoint(x: clip.bounds.minX, y: max(0, y + view.textContainerInset.height + topLine.offset)))
            view.enclosingScrollView?.reflectScrolledClipView(clip)
        }
        if hadFocus, !view.holdsInnerFocus { view.window?.makeFirstResponder(view) }
    }

    func build(_ days: [DocDay], anchor: PlanDate, scrolls: Bool = true) {
        #if DEBUG
        let started = Date.now
        defer { PerfLog.note("editorBuild", since: started) }
        #endif
        guard let view, let storage = view.textStorage else { return }
        applying = true
        defer { applying = false }
        let text = NSMutableAttributedString()
        // What was known about the lines drawn before is about text that is gone (other days, maybe): a line missing
        // from the new page is not one deleted from it.
        drawn = [:]
        kinds = [:]
        lineDays = [:]
        confirmed = []
        synced = [:]
        syncedAfter = [:]
        removedHere = [:]
        storeAdded = []
        undoneInserts = []
        savedNotes = [:]
        emptiedUnderCursor = nil
        waitingLine = nil
        waitingOrderAt = nil
        writingLineAt = nil
        retimed = []
        refused = [:]
        keepIdentity = nil
        builtDays = days.map(\.day)
        daysWithNotes = Set(days.filter { $0.notes != nil }.map(\.day))
        reconciled = days
        for day in days {
            confirmed.formUnion(day.lines.map(\.id))
            text.append(heading(day))
            var noteLines: [NSAttributedString] = []
            if let notes = day.notes, let saved = try? NSAttributedString(
                data: notes, options: [.documentType: NSAttributedString.DocumentType.rtfd], documentAttributes: nil) {
                let note = NSMutableAttributedString(attributedString: saved)
                // Bullets and words that came out in a label's small type (before that was fixed) are put right.
                note.enumerateAttribute(.font, in: NSRange(location: 0, length: note.length)) { value, range, _ in
                    guard let font = value as? NSFont else { return }
                    let sized = Self.bodySized(font)
                    if sized !== font { note.addAttribute(.font, value: sized, range: range) }
                }
                Self.neutralizeInk(note, ink: ink, quiet: quiet)
                let dark = theme.dark
                MainActor.assumeIsolated {
                    DocPaste.redrawCards(in: note, dark: dark)
                    PictureLook.darkenDiagrams(in: note)
                }
                note.enumerateAttribute(.foregroundColor, in: NSRange(location: 0, length: note.length)) { value, range, _ in
                    if value == nil { note.addAttribute(.foregroundColor, value: ink, range: range) }
                }
                if !note.string.hasSuffix("\n") { note.append(NSAttributedString(string: "\n", attributes: bodyAttributes)) }
                note.addAttribute(.asmoNote, value: true, range: NSRange(location: 0, length: note.length))
                // Typed lines saved before they were items (the app quit mid-composition) are still to be made
                // items, not notes: otherwise they never become items (or reach Calendar and Reminders).
                if !day.pending.isEmpty {
                    var waiting = day.pending.map { $0.trimmed }
                    let string = note.string as NSString
                    var location = 0
                    while location < string.length {
                        let range = string.paragraphRange(for: NSRange(location: location, length: 0))
                        location = NSMaxRange(range)
                        let line = Self.stripMarker(string.substring(with: range).trimmed)
                        if let hit = waiting.firstIndex(of: line), !line.isEmpty {
                            waiting.remove(at: hit)
                            note.removeAttribute(.asmoNote, range: range)
                            restoredPending = true
                        }
                    }
                }
                let string = note.string as NSString
                var location = 0
                while location < string.length {
                    let range = string.paragraphRange(for: NSRange(location: location, length: 0))
                    let line = NSMutableAttributedString(attributedString: note.attributedSubstring(from: range))
                    // An empty bullet saved as writing (pages saved before those were left out): what is typed on
                    // it is a line like any other, made an item.
                    if Self.stripMarker(line.string.trimmed).isEmpty, !line.string.contains("\u{FFFC}") {
                        line.removeAttribute(.asmoNote, range: NSRange(location: 0, length: line.length))
                    }
                    noteLines.append(line)
                    location = NSMaxRange(range)
                }
            }
            // Each note line under the item it was written under (a page saved without that: after the items).
            for slot in PageSegments.place(lines: day.lines.map(\.id), notes: noteLines.count, anchors: day.anchors) {
                switch slot {
                case .line(let index): text.append(render(day.lines[index], day: day.day))
                case .note(let index): text.append(noteLines[index])
                }
            }
            // One line under each day to start writing: a day with nothing written yet has its first bullet ready.
            if noteLines.allSatisfy({ Self.stripMarker($0.string.trimmed).trimmed.isEmpty && !$0.string.contains("\u{FFFC}") }),
               !day.lines.contains(where: { !$0.kind.removable }) {
                text.append(bullet(depth: 0))
            }
            text.append(NSAttributedString(string: "\n", attributes: bodyAttributes))
        }
        storage.setAttributedString(text)
        roomForLabels()
        linkNotes()
        view.typingAttributes = bodyAttributes
        resetUndo()
        markSynced()
        if restoredPending {
            restoredPending = false
            DispatchQueue.main.asyncAfter(deadline: .now() + 1) { [weak self] in self?.save() }
        }
        let focus = parent.autofocus
        #if DEBUG
        if let opened = PerfLog.opened {
            PerfLog.opened = nil
            DispatchQueue.main.async { PerfLog.note("open→drawn", since: opened) }
        }
        #endif
        builtToday = days.first(where: \.isToday)?.day
        guard scrolls else { view.invalidateIntrinsicContentSize(); return }
        // Once more when the window has laid the document out (the first try can come before it has its size).
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { [weak self] in self?.scroll(to: anchor) }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) {
            self.scroll(to: anchor)
            // Opening the card means starting to write: the cursor is ready on the empty line.
            // Not from what's written inside the page (长期目标 in place): the redraw isn't a reason to leave it.
            if focus, !view.holdsInnerFocus { view.window?.makeFirstResponder(view) }
            view.invalidateIntrinsicContentSize()
        }
    }

    private func heading(_ day: DocDay) -> NSAttributedString {
        if !day.showsHeading {
            // The 逐日 card already shows the date: keep the day marker as an invisible, near-zero-height line.
            let paragraph = NSMutableParagraphStyle()
            paragraph.maximumLineHeight = 1
            let attributes: [NSAttributedString.Key: Any] = [.font: NSFont.systemFont(ofSize: 1), .foregroundColor: NSColor.clear,
                                                             .paragraphStyle: paragraph]
            let text = NSMutableAttributedString(string: "\u{200B}", attributes: attributes.merging([.asmoDay: day.day.key]) { $1 })
            text.append(NSAttributedString(string: "\n", attributes: attributes))
            return text
        }
        if parent.scrolls {
            // The journal: the date is drawn in the margin, beside the day's first line (see DocTextView); the
            // heading stays in the text (what the day is, for copying, jumping and saving) as a hairline-high line.
            let paragraph = NSMutableParagraphStyle()
            paragraph.maximumLineHeight = 1
            paragraph.minimumLineHeight = 1
            let top = day.isToday && todayHost != nil
            paragraph.paragraphSpacingBefore = headingSpace(today: top)
            let attributes: [NSAttributedString.Key: Any] = [.font: NSFont.systemFont(ofSize: 1), .foregroundColor: NSColor.clear,
                                                             .paragraphStyle: paragraph]
            var marks: [NSAttributedString.Key: Any] = [.asmoDay: day.day.key, .asmoGutter: gutterLabel(day)]
            if top { marks[.asmoToday] = true }
            let text = NSMutableAttributedString(string: day.heading, attributes: attributes.merging(marks) { $1 })
            text.append(NSAttributedString(string: "\n", attributes: attributes))
            return text
        }
        let paragraph = NSMutableParagraphStyle()
        // Days follow on closely (the empty line each day ends with already parts them, and the rule marks it).
        paragraph.paragraphSpacingBefore = 10
        paragraph.paragraphSpacing = 4
        let attributes: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: day.isToday ? 22 : 16, weight: .semibold),
            .foregroundColor: day.isToday ? accent : ink,
            .paragraphStyle: paragraph,
        ]
        let text = NSMutableAttributedString(string: day.heading, attributes: attributes.merging([.asmoDay: day.day.key]) { $1 })
        // The line break carries no markers, so text typed on the next line never inherits them.
        text.append(NSAttributedString(string: "\n", attributes: attributes))
        return text
    }

    /// The date in the margin: "11/22 周日" (another year: "25/3/4 周二"; a month's plans: "2027年3月"), today in the
    /// accent colour with 今天 under it.
    private func gutterLabel(_ day: DocDay) -> NSAttributedString {
        let english = AppLanguage.isEnglish
        let date = day.day
        let thisYear = Calendar.current.component(.year, from: .now)
        let strong = day.isToday ? accent : ink
        let result = NSMutableAttributedString()
        let big = NSFont.monospacedDigitSystemFont(ofSize: day.isToday ? 17 : 15, weight: .semibold)
        let small = NSFont.systemFont(ofSize: 12, weight: .medium)
        guard let dayOfMonth = date.day else {
            let month = english ? "\(DateFormatter().shortMonthSymbols[max(0, min(11, date.month - 1))]) \(date.year)"
                : (date.year == thisYear ? "\(date.month)月" : "\(date.year)年\(date.month)月")
            result.append(NSAttributedString(string: month, attributes: [.font: big, .foregroundColor: strong]))
            result.append(NSAttributedString(string: "\n" + String(localized: "这个月里"), attributes: [.font: small, .foregroundColor: quiet]))
            return result
        }
        let numbers = (date.year == thisYear ? "" : String(date.year % 100) + "/") + "\(date.month)/\(dayOfMonth)"
        let weekday = date.date(in: Calendar.current).map { value -> String in
            let formatter = DateFormatter()
            formatter.locale = Locale(identifier: english ? "en_US" : "zh_CN")
            formatter.dateFormat = english ? "EEE" : "EEE"
            return formatter.string(from: value)
        } ?? ""
        result.append(NSAttributedString(string: numbers, attributes: [.font: big, .foregroundColor: strong]))
        result.append(NSAttributedString(string: " " + weekday, attributes: [.font: small, .foregroundColor: day.isToday ? accent : quiet]))
        let relative = day.heading.components(separatedBy: " · ").dropFirst().last
        if day.isToday || relative != nil {
            result.append(NSAttributedString(string: "\n" + (relative ?? String(localized: "今天")),
                                             attributes: [.font: small, .foregroundColor: day.isToday ? accent : quiet]))
        }
        return result
    }

    func render(_ line: DocLine, day: PlanDate) -> NSAttributedString {
        var base = bodyAttributes
        let result = NSMutableAttributedString(string: String(repeating: "\t", count: line.depth), attributes: base)
        switch line.kind {
        case .event:
            result.append(NSAttributedString(string: "◆ ", attributes: base.merging([.foregroundColor: accent]) { $1 }))
            base[.foregroundColor] = quiet
        case .occasion:
            result.append(NSAttributedString(string: "✦ ", attributes: base.merging([.foregroundColor: accent]) { $1 }))
            base[.foregroundColor] = accent
        case .archive:
            // The history reads like what was written that day: plain text, a little quieter than today's.
            base[.foregroundColor] = quiet
        case .task, .routine:
            // While writing, items are plain bullets (sub-bullets by depth), like any list in a doc; they become
            // checkboxes once the day is frozen. The bullet is marked so it's never read as part of the title.
            let glyph = PageIndent.bullet(depth: line.depth)
            result.append(NSAttributedString(string: glyph, attributes: base.merging([
                .foregroundColor: line.done ? quiet : accent.withAlphaComponent(0.85), .asmoCheck: line.id,
                .cursor: NSCursor.pointingHand,
            ]) { $1 }))
            result.append(NSAttributedString(string: "  ", attributes: base))
        }
        if line.done {
            base[.foregroundColor] = quiet
            base[.strikethroughStyle] = NSUnderlineStyle.single.rawValue
        }
        if let time = line.time {
            result.append(NSAttributedString(string: time + " ", attributes: base.merging([
                .foregroundColor: line.done ? quiet : accent,
                .font: NSFont.monospacedDigitSystemFont(ofSize: 15, weight: .semibold), .asmoTime: true,
            ]) { $1 }))
        }
        if let runs = RichTitle.decode(line.style), let pieces = RichTitle.slice(runs, to: line.title),
           pieces.map(\.t).joined() == line.title {
            // A title with formatting inside it: each piece in its own style, links included.
            for piece in pieces {
                var attributes = base
                apply(piece.s, to: &attributes)
                if line.done {
                    attributes[.foregroundColor] = quiet
                    attributes[.strikethroughStyle] = NSUnderlineStyle.single.rawValue
                }
                if let link = piece.l, let url = URL(string: link) { attributes[.link] = url }
                result.append(NSAttributedString(string: piece.t, attributes: attributes))
            }
        } else {
            var titleAttributes = base
            if !line.done, let style = line.style, !style.hasPrefix(RichTitle.prefix) { apply(style, to: &titleAttributes) }
            result.append(NSAttributedString(string: line.title, attributes: titleAttributes))
        }
        if let tag = line.tag {
            result.append(NSAttributedString(string: "  # " + tag, attributes: [
                .font: NSFont.systemFont(ofSize: 11, weight: .semibold), .foregroundColor: accent.withAlphaComponent(0.85), .asmoTag: true,
            ]))
        }
        let content = NSRange(location: 0, length: result.length)
        result.addAttribute(.asmoLine, value: line.id, range: content)
        result.addAttribute(.asmoKind, value: line.kind.rawValue, range: content)
        result.append(NSAttributedString(string: "\n", attributes: bodyAttributes))
        if line.kind.removable {
            let hint = line.source.map { String(localized: "来自日历「\($0)」。按删除键从逐日拿掉，日历里不变。") }
                ?? String(localized: "每年的日子。按删除键从这一天拿掉。")
            result.addAttribute(.toolTip, value: hint, range: content)
        }
        // One paragraph style for the whole line: a line starting with the checkbox image would otherwise get none,
        // and indented lines (starting with a tab) would be spaced differently. A line that wraps goes on under its
        // own words, not back at the margin: the indent of its tabs and its bullet.
        result.addAttribute(.paragraphStyle, value: hangingStyle(for: line),
                            range: NSRange(location: 0, length: result.length))
        drawn[line.id] = line.signature
        kinds[line.id] = line.kind
        lineDays[line.id] = day
        return result
    }

    /// The body's paragraph style, with wrapped lines starting where the line's words start (after its tabs and its
    /// bullet or mark).
    private func hangingStyle(for line: DocLine) -> NSParagraphStyle {
        let style = ((bodyAttributes[.paragraphStyle] as? NSParagraphStyle)?.mutableCopy() as? NSMutableParagraphStyle) ?? NSMutableParagraphStyle()
        let mark: String
        switch line.kind {
        case .task, .routine: mark = PageIndent.bullet(depth: line.depth) + "  "
        case .event: mark = "◆ "
        case .occasion: mark = "✦ "
        case .archive: mark = ""
        }
        let width = mark.isEmpty ? 0 : (mark as NSString).size(withAttributes: [.font: bodyFont]).width
        style.headIndent = CGFloat(line.depth) * style.defaultTabInterval + ceil(width)
        return style
    }

    private func apply(_ style: String, to attributes: inout [NSAttributedString.Key: Any]) {
        for part in style.split(separator: " ") {
            switch part {
            case "b": attributes[.font] = NSFont.systemFont(ofSize: 15, weight: .semibold)
            case "i":
                attributes[.font] = NSFontManager.shared.convert((attributes[.font] as? NSFont) ?? bodyFont, toHaveTrait: .italicFontMask)
                attributes[.obliqueness] = 0.18   // Chinese fonts have no italic face: slant them
            case "u": attributes[.underlineStyle] = NSUnderlineStyle.single.rawValue
            case "s": attributes[.strikethroughStyle] = NSUnderlineStyle.single.rawValue
            case "hl": attributes[.backgroundColor] = PageMarkdown.highlightBackground
            case "code":
                attributes[.font] = NSFont.monospacedSystemFont(ofSize: 13.5, weight: .regular)
                attributes[.backgroundColor] = PageMarkdown.codeBackground
            default:
                if part.hasPrefix("#"), part.count == 7, let value = Int(part.dropFirst(), radix: 16) {
                    attributes[.foregroundColor] = NSColor(srgbRed: CGFloat((value >> 16) & 0xFF) / 255,
                                                           green: CGFloat((value >> 8) & 0xFF) / 255,
                                                           blue: CGFloat(value & 0xFF) / 255, alpha: 1)
                }
            }
        }
    }

    // MARK: Reading the document

    struct Paragraph {
        var range: NSRange
        var day: PlanDate?
        var isHeading: Bool
        var id: String?
        var kind: DocLine.Kind?
        var depth: Int
        var text: String
        var isNote: Bool
        /// Part of a Markdown paste still being drawn.
        var pasting = false
        /// Put back by ⌘Z and not edited since: not saved again on its own.
        var held = false
    }

    /// The page read back line by line. Reading the whole page costs real time and happens on every pause and
    /// cursor move, so the result is kept until the text changes.
    private var paragraphCache: (edits: Int, list: [Paragraph])?

    /// The lines a selection covers as a Markdown list: "- " each, a tab for each level below the shallowest. None
    /// for words inside one line (those are just words).
    func outline(of range: NSRange) -> String? {
        guard range.length > 0 else { return nil }
        let lines = paragraphs().filter {
            !$0.isHeading && NSIntersectionRange($0.range, range).length > 0
                && !$0.text.trimmingCharacters(in: .whitespaces).isEmpty
        }
        guard let first = lines.first else { return nil }
        if lines.count == 1, range.length < (first.text as NSString).length { return nil }
        let base = lines.map(\.depth).min() ?? 0
        return lines.map { String(repeating: "\t", count: $0.depth - base) + "- " + $0.text }.joined(separator: "\n")
    }

    func paragraphs() -> [Paragraph] {
        if let cached = paragraphCache, cached.edits == edits { return cached.list }
        let list = readParagraphs()
        paragraphCache = (edits, list)
        return list
    }

    private func readParagraphs() -> [Paragraph] {
        guard let storage = view?.textStorage else { return [] }
        let string = storage.string as NSString
        var result: [Paragraph] = []
        var location = 0
        var currentDay: PlanDate?
        var claims: [String: [Int]] = [:]
        while location < string.length {
            let range = string.paragraphRange(for: NSRange(location: location, length: 0))
            location = NSMaxRange(range)
            let start = range.location
            if let key = storage.attribute(.asmoDay, at: start, effectiveRange: nil) as? String {
                if let known = dayKeys[key] { currentDay = known } else {
                    currentDay = JournalDays.date(forKey: key)
                    dayKeys[key] = currentDay
                }
                result.append(Paragraph(range: range, day: currentDay, isHeading: true, id: nil, kind: nil, depth: 0,
                                        text: "", isNote: false))
                continue
            }
            // The line's identity is any item marker inside it (not the line break).
            var id: String?
            var kind: DocLine.Kind?
            let content = NSRange(location: range.location, length: max(0, range.length - (string.substring(with: range).hasSuffix("\n") ? 1 : 0)))
            storage.enumerateAttribute(.asmoLine, in: content) { value, sub, stop in
                if let value = value as? String {
                    id = value
                    kind = (storage.attribute(.asmoKind, at: sub.location, effectiveRange: nil) as? String).flatMap(DocLine.Kind.init)
                    stop.pointee = true
                }
            }
            let raw = string.substring(with: range)
            let depth = PageIndent.depth(of: raw)
            // Text without tabs, checkbox, tag and trailing newline.
            var visible = ""
            var pasting = false
            var held = content.length > 0
            storage.enumerateAttributes(in: range) { attributes, sub, _ in
                if attributes[.asmoPasting] != nil { pasting = true }
                if attributes[.asmoHeld] == nil, NSLocationInRange(sub.location, content) { held = false }
                if attributes[.asmoTag] != nil || attributes[.asmoCheck] != nil || attributes[.attachment] != nil { return }
                visible += string.substring(with: sub)
            }
            visible = visible.trimmingCharacters(in: .whitespacesAndNewlines)
            if kind == .event, visible.hasPrefix("◆") { visible = String(visible.dropFirst()).trimmed }
            if kind == .occasion, visible.hasPrefix("✦") { visible = String(visible.dropFirst()).trimmed }
            // A bullet typed on an item's line (it was split, or a copy of it) isn't part of its words.
            // (An item whose whole title is a mark, "-" or "☑", keeps it.)
            if kind == .task || kind == .routine {
                let words = Self.stripMarker(visible).trimmed
                if !words.isEmpty || !(id != nil && ["-", "*", "☑", "☐", "•", "◦", "▪", "‣"].contains(visible)) { visible = words }
            }
            let note = storage.attribute(.asmoNote, at: start, effectiveRange: nil) != nil
            if let id, !(kind?.readOnly ?? false) { claims[id, default: []].append(result.count) }
            result.append(Paragraph(range: range, day: currentDay, isHeading: false, id: id, kind: kind, depth: depth,
                                    text: visible, isNote: note, pasting: pasting, held: held))
        }
        // Lines claiming the same item (one split before its words, a copy): the first with words is the item, the
        // rest are just writing. Drawn lines nobody writes (a date, a calendar event, the history) stay what they
        // are, so a copy of one never becomes a new item.
        for indices in claims.values where indices.count > 1 {
            let keep = indices[PageIdentity.claimant(indices.map { result[$0].text })]
            for index in indices where index != keep { result[index].id = nil; result[index].kind = nil }
        }
        return result
    }

    /// A line typed under a day that will be saved as an item (not a note, a heading's line or a drawn line).
    /// (`orHeld`: words ⌘Z put back count too, as the lines under a line being sent to another day.)
    private func isTyped(_ paragraph: Paragraph, orHeld: Bool = false) -> Bool {
        !paragraph.isHeading && paragraph.id == nil && !paragraph.isNote && paragraph.day != nil && !paragraph.pasting
            && (orHeld || !paragraph.held) && !Self.stripMarker(paragraph.text).trimmed.isEmpty
    }

    /// The lines of the day that `index` is in, as shapes for `PageParents` (with the index of the day's first line).
    private func dayShapes(around index: Int, in list: [Paragraph]) -> (start: Int, shapes: [PageLineShape]) {
        var start = index
        while start > 0, !list[start - 1].isHeading { start -= 1 }
        var end = index + 1
        while end < list.count, !list[end].isHeading { end += 1 }
        let shapes = list[start..<end].map { [self] line in
            PageLineShape(depth: line.depth, isItem: line.kind == .task || isTyped(line),
                          isBlank: Self.stripMarker(line.text).trimmed.isEmpty)
        }
        return (start, shapes)
    }

    /// The line `index` hangs from (an index into `list`), by the page's outline (`PageParents`): a typed line
    /// counts as the item it is about to be.
    private func parentLine(for index: Int, in list: [Paragraph]) -> Int? {
        let above = stride(from: index - 1, through: 0, by: -1).lazy.prefix { !list[$0].isHeading }
        let shapes = above.map { [self] in
            PageLineShape(depth: list[$0].depth, isItem: list[$0].kind == .task || isTyped(list[$0]),
                          isBlank: Self.stripMarker(list[$0].text).trimmed.isEmpty)
        }
        return PageParents.parent(depth: list[index].depth, above: shapes).map { index - 1 - $0 }
    }

    /// The item a line hangs from: `.some(nil)` at the top level; nil while that line is typed but not saved yet.
    private func parentID(for index: Int, in list: [Paragraph]) -> UUID?? {
        guard let line = parentLine(for: index, in: list) else { return .some(nil) }
        guard let id = list[line].id else { return nil }
        return .some(UUID(uuidString: id))
    }

    // MARK: Editing → store

    func textDidChange(_ notification: Notification) {
        guard !applying else { return }
        broughtTo = nil
        readTimeNow = false
        sentAway = []
        if let keep = keepIdentity, let storage = view?.textStorage, keep.line < storage.length {
            keepIdentity = nil
            // All of an item's line was replaced (its words selected with its bullet, and pasted over): the new
            // words are still that item, retitled.
            let string = storage.string as NSString
            let paragraph = string.paragraphRange(for: NSRange(location: keep.line, length: 0))
            let content = NSRange(location: paragraph.location, length: paragraph.length - (string.substring(with: paragraph).hasSuffix("\n") ? 1 : 0))
            var marked = false
            storage.enumerateAttribute(.asmoLine, in: content) { value, _, stop in if value != nil { marked = true; stop.pointee = true } }
            if !marked, content.length > 0 {
                applying = true
                storage.addAttributes([.asmoLine: keep.id, .asmoKind: keep.kind], range: content)
                applying = false
            }
        }
        if !storeAdded.isEmpty, view?.undoManager?.isUndoing == true {
            let shown = Set(paragraphs().compactMap(\.id))
            undoneInserts.formUnion(storeAdded.subtracting(shown))
        }
        steppedBack = view?.undoManager?.isUndoing == true || view?.undoManager?.isRedoing == true
        if view?.undoManager?.isUndoing == true { refuseTimes() }
        if view?.selectedRange().length == 0 { view?.hideSelectionBar() }
        // (Markdown as you type is handled before the change, in markdownShortcut, so it can be undone.)
        // Struck words go quiet right away, however they were struck (toolbar, ⌘ key, ~~ ~~).
        if let view, let storage = view.textStorage, storage.length > 0 {
            let paragraph = (storage.string as NSString).paragraphRange(for: NSRange(location: min(view.selectedRange().location, storage.length - 1), length: 0))
            Self.strikeQuietly(storage, in: paragraph, quiet: quiet, ink: ink)
            linkNotes(in: paragraph)
            writingLineAt = paragraph.location
            // Words ⌘Z put back and edited since are saved like any other writing.
            if view.undoManager?.isUndoing != true, view.undoManager?.isRedoing != true {
                storage.removeAttribute(.asmoHeld, range: paragraph)
            }
        }
        roomForLabels()
        (view as? DocTextView)?.updateHashMenu()
        scheduleSync()
    }

    /// Runs `body` once the last keystroke's undo step is closed. It closes with the next event, and with no event since
    /// (the keys are quiet) what the page does on its own would be taken back by the same ⌘Z as the typing. An empty
    /// event closes it: closing it by hand makes the text view fail on the next key.
    private func afterTypingStep(tries: Int = 5, _ body: @escaping () -> Void) {
        guard tries > 0, let undo = view?.undoManager, undo.groupingLevel > 0,
              let nudge = NSEvent.otherEvent(with: .applicationDefined, location: .zero, modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
                                             windowNumber: 0, context: nil, subtype: 0, data1: 0, data2: 0) else { body(); return }
        NSApp.postEvent(nudge, atStart: false)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.02) { [weak self] in
            if let self { self.afterTypingStep(tries: tries - 1, body) }
        }
    }

    /// ⌘Z put back the words a time was read from ("8点到10点 看电影" instead of 20:00–22:00): that was a no. Changed
    /// after that (their time, not the words after it), they are read again.
    private func refuseTimes() {
        for paragraph in paragraphs() where paragraph.kind == .task {
            guard let id = paragraph.id, let day = paragraph.day, let saved = synced[id]?.text, saved != paragraph.text else { continue }
            if !drawsTime(paragraph.range), PageLineRead.arranges(paragraph.text, clock: PageLineRead.clock(CaptureClock(), page: day), day: day) {
                refused[id] = paragraph.text
            }
        }
    }

    /// The last change was ⌘Z or ⇧⌘Z: a time it brought back isn't being written.
    private var steppedBack = false

    /// Whether the line shows a time drawn as one.
    private func drawsTime(_ range: NSRange) -> Bool {
        var drawn = false
        view?.textStorage?.enumerateAttribute(.asmoTime, in: range) { value, _, stop in if value != nil { drawn = true; stop.pointee = true } }
        return drawn
    }

    /// The words are still the ones ⌘Z put back, or only what follows their time was written on: they stay words.
    private func keepsRefusal(_ id: String, _ text: String, day: PlanDate) -> Bool {
        guard let words = refused[id] else { return false }
        if words == text { return true }
        guard PageLineRead.arranges(text, clock: PageLineRead.clock(CaptureClock(), page: day), day: day),
              !PageLineRead.arrangesAnew(text, was: words, clock: PageLineRead.clock(CaptureClock(), page: day), day: day) else {
            refused[id] = nil
            return false
        }
        refused[id] = text
        return true
    }

    /// Whether this line is still being written and saving it would read a time or a day out of it.
    private func stillWriting(_ paragraph: Paragraph, was: String? = nil) -> Bool {
        guard let view, let day = paragraph.day, view.window?.firstResponder === view,
              cursorIsOn(paragraph.range, view.selectedRange().location),
              !(steppedBack && drawsTime(paragraph.range)) else { return false }
        let clock = PageLineRead.clock(CaptureClock(), page: day)
        if let was { return PageLineRead.arrangesAnew(paragraph.text, was: was, clock: clock, day: day) }
        let words = Self.stripMarker(paragraph.text)
        return PageLineRead.arranges(words, clock: clock, day: day) || RoutineParser.parse(words, clock: clock) != nil
    }

    /// The time drawn before an item's words that `location` is right after or inside of.
    private func timeRun(at location: Int, in storage: NSTextStorage) -> NSRange? {
        guard location >= 0, location < storage.length else { return nil }
        let line = (storage.string as NSString).paragraphRange(for: NSRange(location: location, length: 0))
        var run = NSRange(location: 0, length: 0)
        guard storage.attribute(.asmoTime, at: location, longestEffectiveRange: &run, in: line) != nil,
              let kind = (storage.attribute(.asmoKind, at: location, effectiveRange: nil) as? String).flatMap(DocLine.Kind.init),
              !kind.readOnly else { return nil }
        return run
    }

    /// Changes or takes away a drawn time, as one step for ⌘Z.
    private func replaceTime(_ run: NSRange, with label: String?) {
        guard let storage = view?.textStorage, NSMaxRange(run) <= storage.length else { return }
        let attributes = storage.attributes(at: run.location, effectiveRange: nil)
        replaceUndoably(run, with: NSAttributedString(string: label.map { $0 + " " } ?? "", attributes: attributes))
    }

    /// Right-click on an item's time: the other half of the day, or no time.
    func textView(_ textView: NSTextView, menu: NSMenu, for event: NSEvent, at charIndex: Int) -> NSMenu? {
        guard let storage = textView.textStorage, let run = timeRun(at: charIndex, in: storage) else { return menu }
        let label = (storage.string as NSString).substring(with: run).trimmed
        var items: [NSMenuItem] = []
        if let other = PlannerClockTime.otherHalf(label) {
            items.append(TimeMenuItem(String(localized: "改成 \(other)")) { [weak self] in self?.replaceTime(run, with: other); self?.save() })
        }
        items.append(TimeMenuItem(String(localized: "去掉时间")) { [weak self] in self?.replaceTime(run, with: nil); self?.save() })
        for item in items.reversed() { menu.insertItem(item, at: 0) }
        menu.insertItem(.separator(), at: items.count)
        return menu
    }

    /// The page is saved once the keys have been quiet for a moment (never in the middle of an input-method
    /// composition). Leaving the page or the app saves at once.
    private func scheduleSync(after delay: TimeInterval = 2.5) {
        pendingSync?.cancel()
        weak var planned: DispatchWorkItem?
        let work = DispatchWorkItem { [weak self] in
            guard let self else { return }
            if self.view?.hasMarkedText() == true { self.scheduleSync(); return }
            self.afterTypingStep { [weak self] in
                // Typed on meanwhile: that asked for its own save.
                guard let self, self.pendingSync === planned else { return }
                self.syncEdits(pausing: true)
            }
        }
        planned = work
        pendingSync = work
        DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: work)
    }

    /// Saves now if something is waiting (the app is going to the background or quitting).
    // MARK: Repeating (the toolbar's 重复 menu)

    /// The ways the line at the cursor can repeat, named for its day ("每周日", "每月15日"); nil on a date.
    func repeatChoices() -> [(label: String, tag: String)]? {
        guard let view, let storage = view.textStorage else { return nil }
        let at = min(view.selectedRange().location, max(0, storage.length - 1))
        guard let paragraph = paragraphs().last(where: { $0.range.location <= at }), !paragraph.isHeading,
              let day = paragraph.day ?? self.day(at: at), let date = day.dayOnly.date(in: Calendar.current) else { return nil }
        if let kind = paragraph.kind, kind.readOnly { return nil }
        let index = Calendar.current.component(.weekday, from: date) - 1
        // "每周三" in Chinese; "Every Wednesday" in English (the tag written into the line stays "每周三").
        let english = AppLanguage.isEnglish
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US")
        let names: [String] = english ? formatter.weekdaySymbols : []
        let weekday = ["日", "一", "二", "三", "四", "五", "六"][index]
        let shown = names.indices.contains(index) ? names[index] : weekday
        let dayOfMonth = day.day ?? 1
        return [(String(localized: "每天"), "每天"),
                (String(localized: "工作日（周一到周五）"), "工作日"),
                (String(localized: "每周\(shown)"), "每周\(weekday)"),
                (String(localized: "每月\(dayOfMonth)日"), "每月\(dayOfMonth)号")]
    }

    /// Makes the line at the cursor repeat by `tag` ("每天", "每周三", "每月15号"), right away: an item becomes a
    /// repeating one, a repeating one changes its rule, a line of writing becomes a repeating item. On an empty
    /// line the rule waits at its end for the words.
    func applyRepeat(_ tag: String) {
        guard let view, let storage = view.textStorage else { return }
        let string = storage.string as NSString
        let at = min(view.selectedRange().location, max(0, storage.length - 1))
        let paragraphRange = string.paragraphRange(for: NSRange(location: at, length: 0))
        guard let paragraph = paragraphs().last(where: { $0.range.location <= at }), !paragraph.isHeading else { return }
        var end = NSMaxRange(paragraphRange)
        if end > paragraphRange.location, string.character(at: end - 1) == 10 { end -= 1 }
        // A rule typed earlier at the end of the line is replaced, not added to.
        var start = end
        let typed = string.substring(with: NSRange(location: paragraphRange.location, length: end - paragraphRange.location))
        if let old = typed.range(of: #"\s*[#＃]\s*(每天|每日|天天|工作日|周末|每周[一二三四五六日天、和,，\s]*|每月\d{0,2}[号日]?)\s*$"#, options: .regularExpression) {
            start = paragraphRange.location + typed.utf16.distance(from: typed.utf16.startIndex, to: old.lowerBound.samePosition(in: typed.utf16)!)
        }
        var attributes = view.typingAttributes
        for key in [NSAttributedString.Key.asmoTag, .asmoCheck, .asmoTime, .asmoLine, .asmoDay, .attachment, .link] { attributes[key] = nil }
        attributes[.font] = attributes[.font] ?? NSFont.systemFont(ofSize: 15)
        let addition = " #" + tag
        let range = NSRange(location: start, length: end - start)
        guard view.shouldChangeText(in: range, replacementString: addition) else { return }
        storage.replaceCharacters(in: range, with: NSAttributedString(string: addition, attributes: attributes))
        view.didChangeText()
        view.breakUndoCoalescing()
        let words = paragraph.text
            .replacingOccurrences(of: #"^[\s•◦▪‣☐☑*-]*"#, with: "", options: .regularExpression)
            .replacingOccurrences(of: #"\s*[#＃].*$"#, with: "", options: .regularExpression).trimmed
        if words.isEmpty {
            // Nothing written yet (an empty line, or just its bullet): the words go before the rule.
            view.setSelectedRange(NSRange(location: start, length: 0))
            return
        }
        save()
    }

    /// Saves the page at once (leaving it, ⌘↵, the app going to the background). `leaving`: the page is closing,
    /// so an emptied item line goes even with the cursor still on it.
    func save(leaving: Bool = false) {
        guard !applying else { return }
        pendingSync?.cancel()
        syncEdits(leaving: leaving)
        // An item line redrawn later (it changed while the cursor was on it): drawn now.
        if waitingLine != nil {
            DispatchQueue.main.async { [weak self] in
                guard let self else { return }
                self.reconciled = []
                self.reconcile(self.parent.days)
            }
        }
    }

    private func retryFailedSave() {
        guard !retryingFailedSave else { return }
        retryingFailedSave = true
        DispatchQueue.main.asyncAfter(deadline: .now() + 3) { [weak self] in
            self?.retryingFailedSave = false
            self?.scheduleSync()
        }
    }

    func saveTypedLines() {
        guard !applying else { return }
        commitTyped()
    }

    /// Every typed line under a day becomes an item, top down, so the line a line hangs from is an item before
    /// it is. While an input method is composing, they all wait.
    /// `pausing`: the keys are only quiet for a moment, so a line with a time or a day waits until the cursor leaves it.
    private func commitTyped(pausing: Bool = false) {
        guard let view, let storage = view.textStorage else { return }
        // Making an item draws its line again, and any change to the text ends an input method's composition (its
        // unconfirmed letters would be kept as typed): lines wait until the composition is confirmed.
        guard !view.hasMarkedText() else { return }
        // Saving an item refreshes the view: that refresh waits until every line is in place.
        let was = applying
        applying = true
        defer { applying = was }
        // Lines are taken top down, so a line passed over (or just made) keeps its place while the rest are made.
        var skipped = Set<Int>()
        while true {
            let list = paragraphs()
            guard let index = list.indices.first(where: { !skipped.contains(list[$0].range.location) && isTyped(list[$0]) }),
                  let day = list[index].day else { return }
            let paragraph = list[index]
            if pausing, stillWriting(paragraph) {
                writingLineAt = paragraph.range.location
                skipped.insert(paragraph.range.location)
                continue
            }
            guard let parentTask = parentID(for: index, in: list) else {
                skipped.insert(paragraph.range.location)
                continue
            }
            skipped.insert(paragraph.range.location)
            commitLine(paragraph, at: index, in: list, day: day, parent: parentTask, storage: storage)
        }
    }

    /// The cursor stands on this line (at its end too, when it is the page's last line).
    private func cursorIsOn(_ range: NSRange, _ cursor: Int) -> Bool {
        if NSLocationInRange(cursor, range) { return true }
        guard cursor == NSMaxRange(range), let storage = view?.textStorage else { return false }
        return range.length == 0 || cursor == storage.length && (storage.string as NSString).character(at: cursor - 1) != 10
    }

    /// The marked (input-method) text intersects this range: what's in it isn't written yet.
    private func composing(_ range: NSRange) -> Bool {
        guard let view, view.hasMarkedText() else { return false }
        let marked = view.markedRange()
        return NSIntersectionRange(marked, range).length > 0 || (marked.location >= range.location && marked.location < NSMaxRange(range))
    }

    /// An item line's id as the store knows it (a repeating line's id is "routine|day").
    private static func storeID(_ id: String, kind: DocLine.Kind) -> UUID? {
        UUID(uuidString: kind == .routine ? String(id.split(separator: "|").first ?? "") : id)
    }

    private func lineState(_ paragraph: Paragraph, parent: UUID?) -> PageLineState? {
        guard let day = paragraph.day else { return nil }
        let format = titleFormat(in: paragraph.range)
        return PageLineState(text: paragraph.text, depth: paragraph.depth, parent: parent?.uuidString, style: format.style,
                             struck: format.struck, day: day.key)
    }

    /// `pausing`: the save a pause in typing makes. The line being written keeps its time and its place until the
    /// cursor leaves it.
    func syncEdits(leaving: Bool = false, itemsOnly: Bool = false, pausing: Bool = false) {
        guard let view, !applying else { return }
        // This save is running: it is no longer pending (a redraw it causes must not wait on it).
        pendingSync = nil
        #if DEBUG
        let started = Date.now
        defer { PerfLog.note("syncEdits", since: started) }
        #endif
        commitTyped(pausing: pausing)
        let list = paragraphs()
        let version = edits
        syncing = true
        defer { syncing = false }
        var present = Set<String>()
        var emptied = Set<String>()
        let cursor = view.selectedRange().location
        // Where each item line stands (under which item, after which line): a move changes it. The page's order is
        // what the store keeps, so moved and new lines are stamped into their place after this pass.
        var placed: [PlanDate: [(id: UUID, parent: UUID?, routine: Bool)]] = [:]
        var placedChanged: [PlanDate: Set<UUID>] = [:]
        var lineEdits: [(DocLine, DocEdit)] = []
        // What each pushed line was saved as before: if the store refuses this pass, it is pushed again later.
        var pushedFrom: [String: PageLineState?] = [:]
        let failuresBefore = parent.actions.saveFailures()
        var previousLine = ""
        for (index, paragraph) in list.enumerated() where !paragraph.isHeading {
            guard let id = paragraph.id, let kind = paragraph.kind, let day = paragraph.day else { continue }
            // An emptied item line that the cursor has left: the item is gone (its line stays, as an empty line).
            // While the cursor is on it, it may be getting new words: saved once the cursor leaves.
            if !kind.readOnly, paragraph.text.isEmpty {
                if leaving || !cursorIsOn(paragraph.range, cursor) {
                    emptied.insert(id)
                    continue
                }
                emptiedUnderCursor = id
            }
            let after = previousLine
            previousLine = id
            present.insert(id)
            kinds[id] = kind
            lineDays[id] = day
            undoneInserts.remove(id)
            // A line deleted here is back (undo): its item comes back with it.
            if removedHere[id] != nil {
                removedHere[id] = nil
                // Saved again whole: it hangs where the page shows it, whatever order the items came back in.
                if parent.actions.restore(id) { synced[id] = nil }
            }
            guard !kind.readOnly, !paragraph.text.isEmpty else { continue }
            // Words still in an input method's composition aren't written yet.
            if composing(paragraph.range) { continue }
            // Hanging from a line still being composed: saved once that line is an item.
            guard let parentLine = parentID(for: index, in: list), let state = lineState(paragraph, parent: parentLine) else { continue }
            let saved = synced[id]
            if let uuid = Self.storeID(id, kind: kind), kind == .task || kind == .routine {
                placed[day, default: []].append((uuid, parentLine, kind == .routine))
                if saved != state || syncedAfter[id] != after { placedChanged[day, default: []].insert(uuid) }
            }
            syncedAfter[id] = after
            // Only what the page changed since the last save is pushed: a change made elsewhere meanwhile (checked
            // off by an agent, moved in Reminders) isn't written back over with what the page last showed.
            let changes = state.changes(since: saved)
            if changes.isEmpty { continue }
            let plain = keepsRefusal(id, paragraph.text, day: day)
            if changes.contains(.text), let was = saved?.text {
                if pausing, !plain, stillWriting(paragraph, was: was) {
                    writingLineAt = paragraph.range.location
                    continue
                }
                if !plain, kind == .task, PageLineRead.arrangesAnew(paragraph.text, was: was, clock: PageLineRead.clock(CaptureClock(), page: day), day: day) {
                    retimed.insert(id)
                }
            }
            pushedFrom[id] = .some(saved)
            synced[id] = state
            let line = DocLine(kind: kind, id: id, depth: paragraph.depth, title: paragraph.text)
            if !changes.isDisjoint(with: [.text, .day, .parent, .depth]) {
                let edit = DocEdit(text: changes.contains(.text) ? paragraph.text : nil, day: day,
                                   movedDay: saved != nil && changes.contains(.day),
                                   parent: changes.contains(.parent) || changes.contains(.depth) ? .some(parentLine) : nil,
                                   was: saved?.text, plain: plain, drawn: drawsTime(paragraph.range))
                lineEdits.append((line, edit))
            }
            if kind == .task, changes.contains(.style) { parent.actions.restyle(id, state.style) }
            // Striking the whole of an item through is how a doc says "done" (there are no checkboxes while writing).
            if changes.contains(.struck) { parent.actions.strike(line, day, state.struck) }
        }
        // Where lines hang is saved before what their words say: a line renamed to another day ("明天 …") takes
        // along only what still hangs under it on the page, not a line outdented from it in the same pause.
        for (line, edit) in lineEdits where edit.parent != nil {
            var hanging = edit
            hanging.text = nil
            hanging.movedDay = false
            parent.actions.update(line, hanging)
        }
        for (line, edit) in lineEdits where edit.text != nil || edit.movedDay {
            var words = edit
            words.parent = nil
            parent.actions.update(line, words)
        }
        for (day, order) in placed { if let changed = placedChanged[day] { parent.actions.arrange(day, order, changed) } }
        if parent.actions.saveFailures() != failuresBefore {
            // Refused: nothing of this pass counts as saved; the lines are pushed again a little later.
            for (id, before) in pushedFrom { synced[id] = before }
            retryFailedSave()
        }
        // The store's answers above can redraw the page (an item just made appears on its day): what counts as
        // "its line is gone" is the page as it is now, never the list read before. (Reading the old list here
        // once deleted an item the moment it was drawn.)
        if edits != version {
            let now = paragraphs()
            present = Set(now.compactMap(\.id)).subtracting(emptied)
        }
        for (id, kind) in kinds where !present.contains(id) && (!kind.readOnly || kind.removable) && confirmed.contains(id) {
            if undoneInserts.contains(id) {
                // A line the store put here, taken away by ⌘Z: the item isn't deleted, its line comes back.
                undoneInserts.remove(id)
                reconciled = []
                DispatchQueue.main.async { [weak self] in
                    guard let self else { return }
                    self.reconcile(self.parent.days)
                }
            } else if let day = lineDays[id] {
                parent.actions.delete(DocLine(kind: kind, id: id, title: ""), day)
                removedHere[id] = .now
            }
            storeAdded.remove(id)
            kinds[id] = nil
            drawn[id] = nil
            lineDays[id] = nil
        }
        // An emptied line is plain writing now (⌘Z brings its words back with its marks).
        if !emptied.isEmpty, let storage = view.textStorage {
            let was = applying
            applying = true
            for paragraph in paragraphs() where paragraph.id.map(emptied.contains) ?? false {
                storage.removeAttribute(.asmoLine, range: paragraph.range)
                storage.removeAttribute(.asmoKind, range: paragraph.range)
                storage.removeAttribute(.asmoCheck, range: paragraph.range)
            }
            applying = was
        }
        // The store's answers can redraw the page meanwhile: then read it again.
        // (Before an agent's page is drawn, only the items are saved: the writing it has is newer than the page's.)
        if !itemsOnly { saveNotes(edits == version && emptied.isEmpty ? list : paragraphs()) }
    }

    /// The page's own inks (both looks): never saved as a line's color.
    static func isThemeColor(_ color: NSColor, includingAccent: Bool = true) -> Bool {
        let palette = [false, true].flatMap { dark -> [Color] in
            let theme = PlannerTheme(dark: dark)
            return includingAccent ? [theme.ink, theme.quiet, theme.accent] : [theme.ink, theme.quiet]
        }
        guard let color = color.usingColorSpace(.sRGB) else { return false }
        return palette.contains { NSColor($0).usingColorSpace(.sRGB).map {
            abs($0.redComponent - color.redComponent) + abs($0.greenComponent - color.greenComponent) + abs($0.blueComponent - color.blueComponent) < 0.08
        } ?? false }
    }

    /// Notes keep only colors someone chose: the text ink of either look is left out when saving and drawn in the
    /// current look's ink when loading (so a note written in light mode stays readable in dark, and back).
    static func neutralizeInk(_ text: NSMutableAttributedString, ink: NSColor?, quiet: NSColor? = nil) {
        let whole = NSRange(location: 0, length: text.length)
        // Saving as RTFD stamps a black line color on struck and underlined text: invisible on the dark look.
        // The line takes the text's color instead.
        text.removeAttribute(.strikethroughColor, range: whole)
        text.removeAttribute(.underlineColor, range: whole)
        text.enumerateAttribute(.foregroundColor, in: whole) { value, range, _ in
            guard let color = value as? NSColor, isThemeColor(color, includingAccent: false) else { return }
            if let ink { text.addAttribute(.foregroundColor, value: ink, range: range) }
            else { text.removeAttribute(.foregroundColor, range: range) }
        }
        // Struck words are drawn quiet, like a finished item: on Chinese the line alone runs along the strokes
        // (二 struck reads as 三) and disappears.
        if let quiet { strikeQuietly(text, in: whole, quiet: quiet) }
    }

    /// Struck words in the quiet ink; with `ink`, words no longer struck get their ink back (items keep their own look).
    static func strikeQuietly(_ text: NSMutableAttributedString, in range: NSRange, quiet: NSColor, ink: NSColor? = nil) {
        text.enumerateAttributes(in: range) { attributes, sub, _ in
            let struck = (attributes[.strikethroughStyle] as? Int ?? 0) != 0
            let color = attributes[.foregroundColor] as? NSColor
            if let color, !isThemeColor(color, includingAccent: false) { return }
            if struck {
                if color != quiet { text.addAttribute(.foregroundColor, value: quiet, range: sub) }
            } else if let ink, color == quiet, attributes[.asmoLine] == nil, attributes[.asmoTag] == nil, attributes[.asmoDay] == nil {
                text.addAttribute(.foregroundColor, value: ink, range: sub)
            }
        }
    }

    /// The formatting of an item line's title, read from its last written character (the time before it is
    /// drawn in its own style, so it's skipped).
    /// The formatting of one stretch of text, as style words (and its link).
    private func styleWords(_ attributes: [NSAttributedString.Key: Any]) -> (style: String, link: String?) {
        var parts: [String] = []
        if let font = (attributes[.font] as? NSFont).map(SharedFonts.base) {
            let traits = NSFontManager.shared.traits(of: font)
            if font.isFixedPitch || font.fontName.lowercased().contains("mono") { parts.append("code") }
            else if traits.contains(.boldFontMask) || NSFontManager.shared.weight(of: font) >= 8 { parts.append("b") }
            if traits.contains(.italicFontMask) || ((attributes[.obliqueness] as? CGFloat) ?? 0) > 0.05 { parts.append("i") }
        }
        if attributes[.underlineStyle] != nil, attributes[.link] == nil { parts.append("u") }
        if attributes[.strikethroughStyle] != nil { parts.append("s") }
        // A color is the writer's only when it isn't one the page draws with, in either look.
        if let color = (attributes[.foregroundColor] as? NSColor)?.usingColorSpace(.sRGB), !DocCoordinator.isThemeColor(color), attributes[.link] == nil {
            parts.append(String(format: "#%02X%02X%02X", Int(color.redComponent * 255), Int(color.greenComponent * 255), Int(color.blueComponent * 255)))
        }
        if let background = attributes[.backgroundColor] as? NSColor, !parts.contains("code"), PageMarkdown.isHighlight(background) { parts.append("hl") }
        let link = (attributes[.link] as? URL)?.absoluteString ?? attributes[.link] as? String
        return (parts.joined(separator: " "), link)
    }

    /// A line's words with their formatting, piece by piece (without its bullet, time and tag; trimmed).
    private func titleRuns(in range: NSRange) -> [TitleRun] {
        guard let storage = view?.textStorage, NSMaxRange(range) <= storage.length else { return [] }
        let string = storage.string as NSString
        var runs: [TitleRun] = []
        // A typed list marker ("• ") is the line's bullet, not part of its words (nor of whether they're struck).
        for piece in PageController.withoutMarkers(range, in: storage) {
        storage.enumerateAttributes(in: piece) { attributes, sub, _ in
            if attributes[.asmoTag] != nil || attributes[.asmoCheck] != nil || attributes[.asmoTime] != nil || attributes[.attachment] != nil { return }
            let text = string.substring(with: sub).replacingOccurrences(of: "\n", with: "").replacingOccurrences(of: "\t", with: "")
            guard !text.isEmpty else { return }
            let words = styleWords(attributes)
            if var last = runs.last, last.s == words.style, last.l == words.link {
                last.t += text
                runs[runs.count - 1] = last
            } else {
                runs.append(TitleRun(t: text, s: words.style, l: words.link))
            }
        }
        }
        // Spaces at the ends aren't part of the title.
        while let first = runs.first, first.t.trimmingCharacters(in: .whitespaces).isEmpty { runs.removeFirst() }
        while let last = runs.last, last.t.trimmingCharacters(in: .whitespaces).isEmpty { runs.removeLast() }
        if !runs.isEmpty {
            runs[0].t = String(runs[0].t.drop { $0 == " " })
            while runs[runs.count - 1].t.hasSuffix(" ") { runs[runs.count - 1].t.removeLast() }
        }
        return runs
    }

    /// How a line's title is formatted, as stored, and whether the whole of it is struck through (= done).
    private func titleFormat(in range: NSRange) -> (style: String?, struck: Bool) {
        var runs = titleRuns(in: range)
        let struck = !runs.isEmpty && runs.allSatisfy { $0.s.split(separator: " ").contains("s") }
        if struck {
            // Done is the item's state, not a formatting of its words.
            runs = runs.map { run in
                var run = run
                run.s = run.s.split(separator: " ").filter { $0 != "s" }.joined(separator: " ")
                return run
            }
        }
        return (RichTitle.encode(runs), struck)
    }

    /// The lines as drawn match the store: remember them, so the next save only pushes what's edited after.
    /// `ids`: only those lines (the rest may hold edits not saved yet).
    private func markSynced(ids: Set<String>? = nil) {
        let list = paragraphs()
        var previousLine = ""
        for (index, paragraph) in list.enumerated() where !paragraph.isHeading {
            guard let id = paragraph.id else { continue }
            let after = previousLine
            previousLine = id
            guard ids?.contains(id) ?? true else { continue }
            syncedAfter[id] = after
            synced[id] = lineState(paragraph, parent: parentID(for: index, in: list) ?? nil)
        }
        guard ids == nil else { return }
        // Days just drawn are as stored: the next save writes only days edited after (a jump that brings a month of
        // history onto the page otherwise wrote every one of its days back).
        let notes = gatherNotes(list)
        for day in Set(list.compactMap(\.day)) where savedNotes[day] == nil {
            savedNotes[day] = (notes.text[day]?.copy() as? NSAttributedString, notes.pending[day] ?? [], notes.anchors[day] ?? [])
        }
    }

    /// Each day's note text, its unorganized lines and, for each note paragraph, the item line it is under, gathered
    /// in one pass. Words still in an input method's composition are left out.
    private func gatherNotes(_ list: [Paragraph]) -> (text: [PlanDate: NSMutableAttributedString], pending: [PlanDate: [String]],
                                                      anchors: [PlanDate: [String]]) {
        guard let view, let storage = view.textStorage else { return ([:], [:], [:]) }
        let marked = view.hasMarkedText() ? view.markedRange() : nil
        var byDay: [PlanDate: NSMutableAttributedString] = [:]
        var pendingByDay: [PlanDate: [String]] = [:]
        var anchorsByDay: [PlanDate: [String]] = [:]
        var anchor = ""
        for paragraph in list {
            if paragraph.isHeading { anchor = ""; continue }
            if let id = paragraph.id { anchor = id; continue }
            guard let day = paragraph.day, NSMaxRange(paragraph.range) <= storage.length else { continue }
            let piece = NSMutableAttributedString(attributedString: storage.attributedSubstring(from: paragraph.range))
            var text = paragraph.text
            if let marked, NSIntersectionRange(marked, paragraph.range).length > 0 {
                let cut = NSIntersectionRange(marked, paragraph.range)
                piece.deleteCharacters(in: NSRange(location: cut.location - paragraph.range.location, length: cut.length))
                text = piece.string.trimmingCharacters(in: .whitespacesAndNewlines)
            }
            // A bullet with nothing after it is an empty line.
            if Self.stripMarker(text).trimmed.isEmpty { text = "" }
            // (A paste still being drawn is kept as writing, not as lines to make items of.)
            // Words ⌘Z put back after a move to another day stay as written: not lines to be sent off again on reopen.
            let held = paragraph.range.length > 0 && storage.attribute(.asmoHeld, at: paragraph.range.location, effectiveRange: nil) != nil
            if !paragraph.isNote && !paragraph.pasting && !held && !text.isEmpty { pendingByDay[day, default: []].append(Self.stripMarker(text)) }
            guard !text.isEmpty || containsAttachment(paragraph.range) else { continue }
            if !piece.string.hasSuffix("\n") { piece.append(NSAttributedString(string: "\n", attributes: bodyAttributes)) }
            let all = byDay[day] ?? NSMutableAttributedString()
            all.append(piece)
            byDay[day] = all
            anchorsByDay[day, default: []].append(anchor)
        }
        return (byDay, pendingByDay, anchorsByDay)
    }

    private func saveNotes(_ list: [Paragraph]) {
        guard let storage = view?.textStorage else { return }
        // A list read before the page changed under it: leave this save to the next one.
        if list.contains(where: { NSMaxRange($0.range) > storage.length }) { return }
        let notes = gatherNotes(list)
        for day in Set(list.compactMap(\.day)) {
            let text = notes.text[day]
            let pendingNow = notes.pending[day] ?? []
            let anchors = notes.anchors[day] ?? []
            // Unchanged since the last save: nothing to encode or write. A day never written in stays unwritten.
            if savedNotes[day] == nil, text == nil, pendingNow.isEmpty, !daysWithNotes.contains(day) { savedNotes[day] = (nil, [], []); continue }
            if let last = savedNotes[day], last.pending == pendingNow, last.anchors == anchors,
               (last.text == nil && text == nil) || (text.map { last.text?.isEqual(to: $0) ?? false } ?? false) { continue }
            let lastSaved = savedNotes[day]
            savedNotes[day] = (text?.copy() as? NSAttributedString, pendingNow, anchors)
            let failuresBefore = parent.actions.saveFailures()
            let data = text.flatMap { original -> Data? in
                let neutral = NSMutableAttributedString(attributedString: original)
                Self.neutralizeInk(neutral, ink: nil)
                return try? neutral.data(from: NSRange(location: 0, length: neutral.length),
                             documentAttributes: [.documentType: NSAttributedString.DocumentType.rtfd])
            }
            parent.actions.saveNotes(day, data, pendingNow, anchors)
            if parent.actions.saveFailures() != failuresBefore {
                // Refused: not saved, so it is written again a little later.
                savedNotes[day] = lastSaved
                retryFailedSave()
            }
        }
    }

    private func containsAttachment(_ range: NSRange) -> Bool {
        var found = false
        view?.textStorage?.enumerateAttribute(.attachment, in: range) { value, _, stop in
            if value != nil { found = true; stop.pointee = true }
        }
        return found
    }

    static func stripMarker(_ text: String) -> String { NoteRule.stripMarker(text) }

    /// Saves a typed line as what it says: one item in the writer's words (a time or date at its start is when and
    /// where it goes, "每天…" repeats), or a note when it reads as one (a heading, a quote, a picture). The line
    /// keeps its place, its depth and its formatting.
    private func commitLine(_ paragraph: Paragraph, at index: Int, in list: [Paragraph], day: PlanDate, parent parentTask: UUID?,
                            storage: NSTextStorage) {
        let words = Self.stripMarker(paragraph.text)
        if DocCoordinator.looksLikeNote(words, heading: isHeadingStyled(paragraph.range)) || containsAttachment(paragraph.range) {
            mark(paragraph.range, note: true)
            return
        }
        // A line struck through, or written with a checked box, is a thing already done.
        let format = titleFormat(in: paragraph.range)
        let done = format.struck || NoteRule.isChecked(paragraph.text)
        var lines: [DocLine]
        switch parent.actions.commit(Dictation.verbatimMarker + words, day, day, parentTask, done) {
        case .note:
            mark(paragraph.range, note: true)
            return
        case .failed:
            // Not saved: the line stays as written and is tried again a little later (not as a pending save: the
            // failed save redraws the app, and a redraw runs a pending save at once, so it would fail on and on).
            retryFailedSave()
            return
        case .saved(let made, let moved, let to):
            if made.isEmpty, let to, let head = moved.first {
                moveBlock(at: index, in: list, head: head, made: moved, to: to, page: day, storage: storage)
                return
            }
            lines = made
        }
        let was = applying
        applying = true
        defer { applying = was }
        let string = storage.string as NSString
        let hadBreak = string.substring(with: paragraph.range).hasSuffix("\n")
        let replacement = NSMutableAttributedString()
        // The line keeps the formatting it was written with (bold words, links): the item is drawn with it now and
        // the next save stores it.
        if lines.count == 1, lines[0].kind == .task { lines[0].style = format.style }
        for var line in lines {
            line.depth = paragraph.depth
            replacement.append(render(line, day: day))
            if line.style != nil { synced[line.id] = nil; drawn[line.id] = nil }
        }
        if lines.contains(where: { $0.style != nil }) { scheduleSync() }
        // Nothing left here (it went to another day, or ran as a command): the line stays, empty.
        let target = lines.isEmpty ? NSRange(location: paragraph.range.location, length: paragraph.range.length - (hadBreak ? 1 : 0)) : paragraph.range
        if !hadBreak, replacement.string.hasSuffix("\n") {
            replacement.deleteCharacters(in: NSRange(location: replacement.length - 1, length: 1))
        }
        // What is already written as it is drawn (the words, usually) only takes the item's marks: ⌘Z never brings
        // those words back unmarked, as a line to be made a second item.
        var kept = PageIdentity.sharedEnd(string.substring(with: target), replacement.string)
        // A drawn time is put in whole, the space after it too: a space kept from the typing would go on counting as
        // a drawn time once ⌘Z has brought the typed words back.
        replacement.enumerateAttribute(.asmoTime, in: NSRange(location: 0, length: replacement.length)) { value, range, _ in
            if value != nil { kept = min(kept, replacement.length - NSMaxRange(range)) }
        }
        let keptAt = replacement.length - kept
        replacement.enumerateAttributes(in: NSRange(location: keptAt, length: kept)) { attributes, range, _ in
            storage.setAttributes(attributes, range: NSRange(location: NSMaxRange(target) - kept + range.location - keptAt, length: range.length))
        }
        // Typed the way it is drawn (its bullet, then the words): the typing history is left as it is.
        if kept == target.length, kept == replacement.length { return }
        // A bullet put before the words, a time drawn as a time: changed through the text view, so ⌘Z still goes
        // back through what was typed. The cursor keeps its place in the words.
        guard let view else { return }
        let contentEnd = NSMaxRange(paragraph.range) - (hadBreak ? 1 : 0)
        let cursor = view.selectedRange().location
        let fromEnd = cursor >= paragraph.range.location && cursor <= contentEnd ? contentEnd - cursor : nil
        let changed = NSRange(location: target.location, length: target.length - kept)
        let added = replacement.attributedSubstring(from: NSRange(location: 0, length: keptAt))
        view.breakUndoCoalescing()
        var drewIt = false
        asOwnStep {
            guard view.shouldChangeText(in: changed, replacementString: added.string) else { return }
            storage.replaceCharacters(in: changed, with: added)
            view.didChangeText()
            drewIt = true
        }
        guard drewIt else { return }
        if lines.contains(where: { $0.time != nil }) { readTimeNow = true }
        view.breakUndoCoalescing()
        if let fromEnd {
            let end = target.location + replacement.length - (hadBreak && !lines.isEmpty ? 1 : 0)
            view.setSelectedRange(NSRange(location: max(target.location, end - fromEnd), length: 0))
        }
    }

    /// A typed line went to another day ("明天 交材料", made there as `head`): what hangs under it goes along, so the
    /// outline stays whole. Lines still typed are made there under it, items already made move there with it (and
    /// what hangs under them). Its own line stays here, empty; the lines under it go, notes and pictures stay.
    /// One ⌘Z brings the words back and takes the items back to where they were.
    private func moveBlock(at index: Int, in list: [Paragraph], head: UUID, made: [UUID], to target: PlanDate, page: PlanDate,
                           storage: NSTextStorage) {
        guard let view else { return }
        let (start, shapes) = dayShapes(around: index, in: list)
        let block = PageParents.block(of: index - start, in: shapes).map { $0 + start }
        // Where the day's lines hang now is saved first: a line outdented out of the block in the same pause stays.
        for line in start..<(start + shapes.count) where line < list.count && list[line].kind == .task {
            guard let id = list[line].id, let saved = synced[id], let hangs = parentID(for: line, in: list),
                  let state = lineState(list[line], parent: hangs), state.parent != saved.parent || state.depth != saved.depth else { continue }
            parent.actions.update(DocLine(kind: .task, id: id, depth: list[line].depth, title: saved.text),
                                  DocEdit(text: nil, day: page, parent: .some(hangs)))
            synced[id] = PageLineState(text: saved.text, depth: state.depth, parent: state.parent, style: saved.style,
                                       struck: saved.struck, day: saved.day)
        }
        let existing = block.compactMap { list[$0].kind == .task ? list[$0].id.flatMap(UUID.init(uuidString:)) : nil }
        let before = parent.actions.snapshot(existing)
        var newParent: [Int: UUID] = [index: head]
        var created = made
        var carried: [UUID] = []
        var taken: [Int] = []
        var inOrder: [(id: UUID, parent: UUID)] = []
        for line in block {
            let paragraph = list[line]
            let words = Self.stripMarker(paragraph.text).trimmed
            if paragraph.id == nil, words.isEmpty, !containsAttachment(paragraph.range) { taken.append(line); continue }
            guard let above = parentLine(for: line, in: list), let under = newParent[above] else { continue }
            if paragraph.kind == .task, let id = paragraph.id.flatMap(UUID.init(uuidString:)) {
                // Words changed on it and not saved yet: saved first, so the item goes with what the page shows.
                if let saved = synced[id.uuidString], saved.text != paragraph.text, !paragraph.text.isEmpty {
                    // (Saved as words only: a "每天 …" written on it is not made a repeat while it moves.)
                    parent.actions.update(DocLine(kind: .task, id: id.uuidString, depth: paragraph.depth, title: paragraph.text),
                                          DocEdit(text: paragraph.text, day: page, was: paragraph.text))
                }
                parent.actions.carry([id], target, under)
                carried.append(id)
                inOrder.append((id, under))
                newParent[line] = id
                taken.append(line)
            } else if isTyped(paragraph, orHeld: true), !composing(paragraph.range),
                      !DocCoordinator.looksLikeNote(words, heading: isHeadingStyled(paragraph.range)) {
                let done = titleFormat(in: paragraph.range).struck || NoteRule.isChecked(paragraph.text)
                guard case .saved(let lines, let moved, _) = parent.actions.commit(Dictation.verbatimMarker + words, target, page, under, done)
                else { continue }
                let ids = lines.compactMap { UUID(uuidString: $0.id) } + moved
                created += ids
                if let first = ids.first { newParent[line] = first; inOrder.append((first, under)) }
                taken.append(line)
            }
        }
        forget(carried.map(\.uuidString))
        // On the new day the lines keep the order they were written in (an older item under a newer one too).
        if !inOrder.isEmpty {
            parent.actions.arrange(target, inOrder.map { (id: $0.id, parent: Optional($0.parent), routine: false) }, Set(inOrder.map(\.id)))
        }
        let after = parent.actions.snapshot(created + carried)
        // The head's words go (its line stays, to go on writing); the lines that went along go with their breaks.
        let string = storage.string as NSString
        let headRange = list[index].range
        let headBreak = string.substring(with: headRange).hasSuffix("\n") ? 1 : 0
        var ranges = [NSRange(location: headRange.location, length: headRange.length - headBreak)]
        ranges += taken.map { list[$0].range }
        ranges.sort { $0.location < $1.location }
        let cursor = view.selectedRange().location
        var caret = cursor
        for range in ranges where range.location < cursor {
            caret = NSMaxRange(range) <= cursor ? caret - range.length : headRange.location
            if NSMaxRange(range) > cursor { break }
        }
        let was = applying
        applying = true
        defer { applying = was }
        view.breakUndoCoalescing()
        asOwnStep {
            registerStoreUndo(remove: created, putBack: before, redo: after, lines: carried.map(\.uuidString), words: ranges)
            if view.shouldChangeText(inRanges: ranges.map { NSValue(range: $0) }, replacementStrings: ranges.map { _ in "" }) {
                for range in ranges.reversed() where NSMaxRange(range) <= storage.length { storage.replaceCharacters(in: range, with: "") }
                view.didChangeText()
            }
        }
        view.breakUndoCoalescing()
        sentAway = Set((created + carried).map(\.uuidString))
        view.setSelectedRange(NSRange(location: max(0, min(caret, storage.length)), length: 0))
    }

    /// ⌘Z of a move to another day: the items made there go, the ones moved go back; ⌘⇧Z does it again.
    private func registerStoreUndo(remove: [UUID], putBack: [TaskSnapshot], redo: [TaskSnapshot], lines: [String], words: [NSRange]) {
        view?.undoManager?.registerUndo(withTarget: self) { coordinator in
            coordinator.parent.actions.remove(remove)
            coordinator.parent.actions.putBack(putBack)
            for id in lines { coordinator.synced[id] = nil }
            // The words are back (the text's own undo runs first): they stay as written, not sent off again.
            if let storage = coordinator.view?.textStorage {
                for range in words where NSMaxRange(range) <= storage.length { storage.addAttribute(.asmoHeld, value: true, range: range) }
            }
            coordinator.view?.undoManager?.registerUndo(withTarget: coordinator) { again in
                again.forget(lines)
                again.parent.actions.putBack(redo)
                again.registerStoreUndo(remove: remove, putBack: putBack, redo: redo, lines: lines, words: words)
            }
        }
    }

    /// Item lines leaving the page without their items being deleted (they moved to another day).
    private func forget(_ ids: [String]) {
        for id in ids {
            kinds[id] = nil
            drawn[id] = nil
            lineDays[id] = nil
            synced[id] = nil
            confirmed.remove(id)
        }
    }

    private func isHeadingStyled(_ range: NSRange) -> Bool {
        guard let storage = view?.textStorage, range.length > 0 else { return false }
        // The words' size, not the indent's or a bullet's in front of them.
        let string = storage.string as NSString
        var at = range.location
        while at < NSMaxRange(range) - 1, let scalar = UnicodeScalar(string.character(at: at)),
              scalar == "\t" || scalar == " " || Self.bulletGlyphs.contains(String(scalar)) { at += 1 }
        let font = storage.attribute(.font, at: at, effectiveRange: nil) as? NSFont
        // Above the body size: "###" (16) and up are headings.
        return (font?.pointSize ?? 15) > 15.5
    }

    private func mark(_ range: NSRange, note: Bool) {
        guard let storage = view?.textStorage else { return }
        let was = applying
        applying = true
        storage.addAttribute(.asmoNote, value: note, range: range)
        applying = was
    }

    static func looksLikeNote(_ text: String, heading: Bool) -> Bool { NoteRule.looksLikeNote(text, heading: heading) }

    // MARK: Keys

    func textView(_ textView: NSTextView, doCommandBy selector: Selector) -> Bool {
        guard let storage = textView.textStorage else { return false }
        let string = storage.string as NSString
        let cursor = textView.selectedRange().location
        let paragraph = string.paragraphRange(for: NSRange(location: min(cursor, max(0, string.length - 1)), length: 0))
        switch selector {
        case #selector(NSResponder.insertNewline(_:)):
            // The line is finished: its time is read now, not after the pause that ends a stretch of typing.
            defer { DispatchQueue.main.async { [weak self] in self?.scheduleSync(after: 0.35) } }
            if NSApp.currentEvent?.modifierFlags.contains(.command) == true {
                save()
                return true
            }
            // On a calendar event, a holiday or the history (whose words aren't the page's): Return starts the next
            // bullet under it, like under any line. (At its very start it pushes the line down, below.)
            if textView.selectedRange().length == 0, cursor > paragraph.location, isFixedLine(paragraph, in: storage) {
                let end = NSMaxRange(paragraph) - (string.substring(with: paragraph).hasSuffix("\n") ? 1 : 0)
                let line = NSMutableAttributedString(string: "\n", attributes: bodyAttributes)
                line.append(bullet(depth: 0))
                redirecting = true
                insertStyled(line, in: textView, replacing: NSRange(location: end, length: 0))
                redirecting = false
                textView.setSelectedRange(NSRange(location: end + line.length, length: 0))
                return true
            }
            // Return on words ⌘Z put back: they are saved again, like any line Return finishes.
            storage.removeAttribute(.asmoHeld, range: paragraph)
            // Lists continue, like in any doc: Return after a bullet (an item or one just typed) starts the next
            // bullet at the same level; Return on an empty bullet steps out a level, then out of the list.
            let raw = string.substring(with: paragraph).trimmingCharacters(in: .newlines)
            let indent = String(raw.prefix { $0 == "\t" })
            let body = String(raw.dropFirst(indent.count))
            let isItem = string.length > 0 && storage.attribute(.asmoLine, at: min(paragraph.location, string.length - 1), effectiveRange: nil) != nil
            let selection = textView.selectedRange()
            // At the very start of a line, or of an item's words (after its indent and bullet): push the line down,
            // nothing else (the item stays one line, with its words).
            let beforeWords = cursor > paragraph.location && cursor <= paragraph.location + raw.utf16.count
                && string.substring(with: NSRange(location: paragraph.location, length: cursor - paragraph.location))
                    .allSatisfy { $0 == "\t" || $0 == " " || $0 == "\u{3000}" || Self.bulletGlyphs.contains(String($0)) }
            if selection.length == 0, isItem, beforeWords, !Self.stripMarker(body.trimmed).trimmed.isEmpty {
                textView.insertText(NSAttributedString(string: "\n", attributes: bodyAttributes),
                                    replacementRange: NSRange(location: paragraph.location, length: 0))
                textView.setSelectedRange(NSRange(location: paragraph.location, length: 0))
                return true
            }
            if selection.length == 0, cursor == paragraph.location, !raw.isEmpty {
                textView.insertText(NSAttributedString(string: "\n", attributes: bodyAttributes), replacementRange: selection)
                textView.setSelectedRange(NSRange(location: cursor, length: 0))
                return true
            }
            var marker: NSAttributedString?
            if isItem {
                marker = bullet(depth: indent.count)
            } else if let glyph = body.first, Self.bulletGlyphs.contains(String(glyph)) || glyph == "☐" || glyph == "☑" {
                if String(body.dropFirst()).trimmed.isEmpty {
                    // An empty bullet: one level out, or out of the list.
                    let range = NSRange(location: paragraph.location, length: raw.utf16.count)
                    if indent.isEmpty {
                        textView.insertText(NSAttributedString(string: "", attributes: bodyAttributes), replacementRange: range)
                    } else {
                        let out = NSMutableAttributedString(string: String(indent.dropLast()), attributes: bodyAttributes)
                        out.append(glyph == "☐" || glyph == "☑" ? NSAttributedString(string: "☐ ", attributes: bodyAttributes) : bullet(depth: indent.count - 1))
                        textView.insertText(out, replacementRange: range)
                    }
                    textView.typingAttributes = bodyAttributes
                    return true
                }
                marker = glyph == "☐" || glyph == "☑" ? NSAttributedString(string: "☐ ", attributes: bodyAttributes) : bullet(depth: indent.count)
            } else if selection.length == 0, becomesItem(body, in: paragraph, storage: storage) {
                // Words typed under a day are an item: the line takes its bullet now (one ⌘Z with the Return),
                // and the next line starts as one.
                let mark = bullet(depth: indent.count)
                insertStyled(mark, in: textView, replacing: NSRange(location: paragraph.location + indent.utf16.count, length: 0))
                textView.setSelectedRange(NSRange(location: selection.location + mark.length, length: 0))
                marker = bullet(depth: indent.count)
            }
            // What the Return pushes down starts with its own bullet (words typed in front of an item's): no second one.
            let live = storage.string as NSString
            let restStart = min(NSMaxRange(textView.selectedRange()), live.length)
            let lineNow = live.paragraphRange(for: NSRange(location: restStart, length: 0))
            let lineEnd = NSMaxRange(lineNow) - (live.substring(with: lineNow).hasSuffix("\n") ? 1 : 0)
            let rest = live.substring(with: NSRange(location: restStart, length: max(0, lineEnd - restStart)))
            if let first = rest.first, Self.bulletGlyphs.contains(String(first)) || first == "☐" || first == "☑" { marker = nil }
            let line = NSMutableAttributedString(string: "\n" + indent, attributes: bodyAttributes)
            if let marker { line.append(marker) }
            insertStyled(line, in: textView, replacing: textView.selectedRange())
            return true
        case #selector(NSResponder.deleteBackward(_:)), #selector(NSResponder.deleteWordBackward(_:)):
            // At the start of an item's words: the time before them goes in one press. (Inside the time, digits are
            // changed one by one.)
            guard textView.selectedRange().length == 0, cursor > 0, !textView.hasMarkedText() else { return false }
            guard let run = timeRun(at: cursor - 1, in: storage),
                  NSMaxRange(run) == cursor, string.character(at: cursor - 1) == 32 else {
                return deleteAtBullet(textView, storage: storage, cursor: cursor)
            }
            replaceTime(run, with: nil)
            return true
        case #selector(NSResponder.insertTab(_:)):
            shiftLevel(textView, by: 1)
            return true
        case #selector(NSResponder.insertBacktab(_:)):
            shiftLevel(textView, by: -1)
            return true
        default:
            return false
        }
    }

    /// A line of plain words under a day, which saving makes an item (not a heading, a note, a quote or a picture).
    private func becomesItem(_ body: String, in paragraph: NSRange, storage: NSTextStorage) -> Bool {
        let words = Self.stripMarker(body.trimmed)
        guard !words.isEmpty, paragraph.location < storage.length, day(at: paragraph.location) != nil,
              storage.attribute(.asmoNote, at: paragraph.location, effectiveRange: nil) == nil,
              storage.attribute(.asmoDay, at: paragraph.location, effectiveRange: nil) == nil else { return false }
        return !Self.looksLikeNote(words, heading: isHeadingStyled(paragraph)) && !containsAttachment(paragraph)
    }

    /// Inserts text that keeps exactly its own look. The text view otherwise gives what it inserts the size of the
    /// text the cursor was next to: after a repeating line's small "# 每天", the next bullet came out small.
    private func insertStyled(_ text: NSAttributedString, in textView: NSTextView, replacing range: NSRange) {
        textView.typingAttributes = bodyAttributes
        textView.insertText(text, replacementRange: range)
        if let storage = textView.textStorage, range.location + text.length <= storage.length,
           (storage.string as NSString).substring(with: NSRange(location: range.location, length: text.length)) == text.string {
            storage.beginEditing()
            text.enumerateAttributes(in: NSRange(location: 0, length: text.length)) { attributes, piece, _ in
                storage.setAttributes(attributes, range: NSRange(location: range.location + piece.location, length: piece.length))
            }
            storage.endEditing()
        }
        textView.typingAttributes = bodyAttributes
    }

    /// Writing is never smaller than the page's own size (only code is, in its own font): the size of a label
    /// such as "# 每天", picked up by what was typed next to it, is put right.
    static func bodySized(_ font: NSFont, body: CGFloat = 15) -> NSFont {
        guard font.pointSize < body - 0.25, !font.isFixedPitch, !font.fontName.lowercased().contains("mono") else { return font }
        return NSFontManager.shared.convert(font, toSize: body)
    }

    /// Bullets by level, the same for items and for bullets being typed.
    static let bulletGlyphs = PageIndent.bullets

    /// A bullet as typed text (it looks like an item's bullet, so nothing shifts when the line becomes one).
    func bullet(depth: Int) -> NSAttributedString {
        let text = NSMutableAttributedString(string: PageIndent.bullet(depth: depth),
                                             attributes: bodyAttributes.merging([.foregroundColor: accent.withAlphaComponent(0.85)]) { $1 })
        text.append(NSAttributedString(string: "  ", attributes: bodyAttributes))
        return text
    }

    /// Tab / ⇧Tab: every line in the selection goes a level in or out, and its bullet follows the level.
    private func shiftLevel(_ textView: NSTextView, by step: Int) {
        guard let storage = textView.textStorage, storage.length > 0 else { return }
        let string = storage.string as NSString
        let selection = textView.selectedRange()
        let covered = string.paragraphRange(for: NSRange(location: min(selection.location, string.length), length: selection.length))
        var starts: [Int] = []
        var location = covered.location
        repeat {
            let paragraph = string.paragraphRange(for: NSRange(location: min(location, string.length - 1), length: 0))
            let fixed = storage.attribute(.asmoDay, at: paragraph.location, effectiveRange: nil) != nil
                || ((storage.attribute(.asmoKind, at: paragraph.location, effectiveRange: nil) as? String).flatMap(DocLine.Kind.init)?.readOnly ?? false)
            if !fixed { starts.append(paragraph.location) }
            location = NSMaxRange(paragraph)
            if paragraph.length == 0 { break }
        } while location < NSMaxRange(covered)
        guard !starts.isEmpty else { return }
        // Its own step for ⌘Z, never part of the typing around it.
        textView.breakUndoCoalescing()
        defer { textView.breakUndoCoalescing() }
        let undo = textView.undoManager
        undo?.beginUndoGrouping()
        var caret = selection.location
        for start in starts.reversed() {
            let now = storage.string as NSString
            let paragraph = now.paragraphRange(for: NSRange(location: start, length: 0))
            let raw = now.substring(with: paragraph)
            let depth = PageIndent.depth(of: raw)
            let next = max(0, min(PageIndent.maxDepth, depth + step))
            guard next != depth else { continue }
            // The bullet after the indent takes the new level's shape (an item's bullet keeps its markers).
            let glyphAt = start + PageIndent.indentLength(of: raw)
            if glyphAt < now.length, Self.bulletGlyphs.contains(now.substring(with: NSRange(location: glyphAt, length: 1))) {
                var attributes = storage.attributes(at: glyphAt, effectiveRange: nil)
                attributes[.paragraphStyle] = bodyAttributes[.paragraphStyle]
                textView.insertText(NSAttributedString(string: PageIndent.bullet(depth: next), attributes: attributes),
                                    replacementRange: NSRange(location: glyphAt, length: 1))
            }
            if step > 0 {
                // The tab takes the line's own markers, so an item's line stays one line of that item.
                var attributes = storage.attributes(at: start, effectiveRange: nil)
                for key in [NSAttributedString.Key.asmoCheck, .asmoTag, .attachment, .cursor, .link] { attributes[key] = nil }
                attributes[.font] = bodyFont
                textView.insertText(NSAttributedString(string: "\t", attributes: attributes), replacementRange: NSRange(location: start, length: 0))
                if start <= caret { caret += 1 }
            } else {
                // One level out: a tab, or two spaces of a pasted outline.
                let level = raw.hasPrefix("\t") ? 1 : min(2, PageIndent.indentLength(of: raw))
                textView.insertText("", replacementRange: NSRange(location: start, length: level))
                if start < caret { caret -= min(level, caret - start) }
            }
        }
        undo?.endUndoGrouping()
        if selection.length == 0 { textView.setSelectedRange(NSRange(location: min(caret, storage.length), length: 0)) }
    }

    /// The parts of the page that are fixed: each day's heading (with the line breaks on both sides, so it can't be
    /// merged into the line above or below) and read-only lines (events, important dates, the history).
    /// `readOnly` tells the two apart: typing that lands on a heading goes to that day's first line instead.
    /// `line` is the whole line itself; `removable` lines (events, holidays) can be deleted, but not edited.
    struct Fixed { var range: NSRange; var heading: Bool; var line: NSRange; var removable = false }

    private func isFixedLine(_ paragraph: NSRange, in storage: NSTextStorage) -> Bool {
        guard paragraph.location < storage.length else { return false }
        return (storage.attribute(.asmoKind, at: paragraph.location, effectiveRange: nil) as? String)
            .flatMap(DocLine.Kind.init)?.readOnly ?? false
    }

    func fixedRanges(near range: NSRange, in storage: NSTextStorage) -> [Fixed] {
        let string = storage.string as NSString
        guard string.length > 0 else { return [] }
        var result: [Fixed] = []
        var location = string.paragraphRange(for: NSRange(location: min(max(0, range.location - 1), string.length - 1), length: 0)).location
        let end = min(string.length, NSMaxRange(range) + 1)
        while location < string.length, location <= end {
            let paragraph = string.paragraphRange(for: NSRange(location: location, length: 0))
            let heading = storage.attribute(.asmoDay, at: paragraph.location, effectiveRange: nil) != nil
            let kind = (storage.attribute(.asmoKind, at: paragraph.location, effectiveRange: nil) as? String).flatMap(DocLine.Kind.init)
                ?? (paragraph.length > 1 ? (storage.attribute(.asmoKind, at: NSMaxRange(paragraph) - 2, effectiveRange: nil) as? String).flatMap(DocLine.Kind.init) : nil)
            if heading || kind?.readOnly == true {
                let start = max(0, paragraph.location - 1)
                result.append(Fixed(range: NSRange(location: start, length: NSMaxRange(paragraph) - start), heading: heading,
                                    line: paragraph, removable: !heading && kind?.removable == true))
            }
            location = NSMaxRange(paragraph)
            if paragraph.length == 0 { break }
        }
        return result
    }

    /// Headings and read-only lines never change, whatever the edit: an edit across them changes everything else,
    /// and typing that would land inside them lands next to them. Nothing beeps and nothing is refused.
    func textView(_ textView: NSTextView, shouldChangeTextIn range: NSRange, replacementString: String?) -> Bool {
        guard !applying, !redirecting, let storage = textView.textStorage else { return true }
        // ⌘Z and ⌘⇧Z put back text that was on the page, headings and marks included: never changed on the way.
        // (Taken for an edit across a heading, the day was put back as plain words over the next day's date.)
        if let undo = textView.undoManager, undo.isUndoing || undo.isRedoing { keepIdentity = nil; return true }
        if let replacementString, redirectBuffer != nil, range.length == 0 { redirectBuffer! += replacementString; return false }
        let fixed = fixedRanges(near: range, in: storage)
        let text = replacementString ?? ""
        if range.length == 0 {
            // Inserting at a fixed range's first position is the end of the line above: fine.
            guard let hit = fixed.first(where: { range.location > $0.range.location && range.location < NSMaxRange($0.range) }) else {
                return finishChange(textView, range: range, replacement: replacementString)
            }
            guard !text.isEmpty else { return false }
            // Keys typed before the moved text lands join it (fast typing stays in order, on one line).
            if redirectBuffer != nil { redirectBuffer! += text; return false }
            redirectBuffer = text
            let string = storage.string as NSString
            let end = min(NSMaxRange(hit.range), string.length)
            // On a date: write on the day's first line. On an event or the history: on a new line below it.
            let target = hit.heading ? end : (end > 0 && string.character(at: end - 1) == 10 ? end - 1 : end)
            // Under a heading, a line of its own unless the day's first line is empty (never glued onto an item).
            let nextEmpty = target >= string.length || string.character(at: target) == 10
            let heading = hit.heading
            // Made right after AppKit's question, not inside it.
            DispatchQueue.main.async { [weak self, weak textView] in
                guard let self else { return }
                let typed = self.redirectBuffer ?? ""
                self.redirectBuffer = nil
                guard let textView, let storage = textView.textStorage, target <= storage.length, !typed.isEmpty else { return }
                let insert = heading ? (nextEmpty ? typed : typed + "\n") : "\n" + typed
                let caret = target + (insert as NSString).length - (heading && !nextEmpty ? 1 : 0)
                self.redirecting = true
                textView.insertText(NSAttributedString(string: insert, attributes: self.bodyAttributes),
                                    replacementRange: NSRange(location: target, length: 0))
                textView.setSelectedRange(NSRange(location: min(caret, storage.length), length: 0))
                self.redirecting = false
            }
            return false
        }
        let hits = fixed.filter { NSIntersectionRange(range, $0.range).length > 0 }
        guard !hits.isEmpty else { return finishChange(textView, range: range, replacement: replacementString) }
        // Backspace at the start of the line under a calendar line: up to that line's end (an empty line goes, as
        // in any list). A second Backspace then takes the calendar line away.
        if text.isEmpty, range.length == 1, hits.count == 1, let hit = hits.first, !hit.heading,
           range.location == NSMaxRange(hit.line) - 1 {
            let string = storage.string as NSString
            let below = string.paragraphRange(for: NSRange(location: min(NSMaxRange(range), string.length), length: 0))
            let words = Self.stripMarker(string.substring(with: below).trimmed).trimmed
            // Never the day's last line: there is always one to write on.
            let next = NSMaxRange(below)
            let last = next >= string.length || storage.attribute(.asmoDay, at: next, effectiveRange: nil) != nil
            let end = range.location
            DispatchQueue.main.async { [weak self, weak textView] in
                guard let self, let textView, let storage = textView.textStorage, NSMaxRange(below) <= storage.length else { return }
                if words.isEmpty, below.length > 0, !last {
                    self.redirecting = true
                    textView.insertText("", replacementRange: below)
                    self.redirecting = false
                }
                textView.setSelectedRange(NSRange(location: min(end, storage.length), length: 0))
            }
            return false
        }
        // An event or a holiday deleted (a key in its line, or a selection over the whole of it): its line goes.
        let gone = hits.filter { hit in
            guard hit.removable else { return false }
            let end = NSMaxRange(hit.line) - 1
            let covered = range.location <= hit.line.location && NSMaxRange(range) >= end
            let inside = text.isEmpty && range.location >= hit.line.location && NSMaxRange(range) <= NSMaxRange(hit.line)
            return covered || inside
        }.map(\.line)
        let kept = hits.filter { hit in !gone.contains(hit.line) }
        // What's left of the edit once the fixed parts are taken out.
        var pieces: [NSRange] = []
        let whole = gone.reduce(range) { NSUnionRange($0, $1) }
        var cursor = whole.location
        for hit in kept.sorted(by: { $0.range.location < $1.range.location }) {
            // The break above a fixed line stays, unless it is the end of a line that goes.
            let from = gone.contains { NSMaxRange($0) == hit.line.location } ? hit.line.location : hit.range.location
            if from > cursor { pieces.append(NSRange(location: cursor, length: from - cursor)) }
            cursor = max(cursor, NSMaxRange(hit.range))
        }
        if cursor < NSMaxRange(whole) { pieces.append(NSRange(location: cursor, length: NSMaxRange(whole) - cursor)) }
        // Only fixed text selected (part of a date): typing over it is typing on it.
        if pieces.isEmpty, let last = hits.last, last.range.length > 1 {
            return self.textView(textView, shouldChangeTextIn: NSRange(location: last.range.location + 1, length: 0), replacementString: replacementString)
        }
        let target = pieces.first?.location ?? min(NSMaxRange(hits.last!.range), storage.length)
        DispatchQueue.main.async { [weak self, weak textView] in
            guard let self, let textView, let storage = textView.textStorage,
                  pieces.allSatisfy({ NSMaxRange($0) <= storage.length }) else { return }
            let undo = textView.undoManager
            undo?.beginUndoGrouping()
            self.redirecting = true
            for piece in pieces.reversed() { textView.insertText("", replacementRange: piece) }
            if !text.isEmpty {
                textView.insertText(NSAttributedString(string: text, attributes: self.bodyAttributes),
                                    replacementRange: NSRange(location: min(target, storage.length), length: 0))
            } else {
                textView.setSelectedRange(NSRange(location: min(target, storage.length), length: 0))
            }
            self.redirecting = false
            undo?.endUndoGrouping()
        }
        return false
    }

    /// An ordinary edit: as-you-type Markdown and clean typing attributes.
    private func finishChange(_ textView: NSTextView, range: NSRange, replacement replacementString: String?) -> Bool {
        cleanTypingAttributes(textView)
        keepIdentity = nil
        if let replacementString, range.length > 0, let storage = textView.textStorage, range.location < storage.length {
            let string = storage.string as NSString
            let paragraph = string.paragraphRange(for: NSRange(location: range.location, length: 0))
            let contentEnd = NSMaxRange(paragraph) - (string.substring(with: paragraph).hasSuffix("\n") ? 1 : 0)
            if PageIdentity.replacesWholeLine(lineStart: paragraph.location, contentEnd: contentEnd, editLocation: range.location,
                                              editLength: range.length, replacement: replacementString),
               let id = storage.attribute(.asmoLine, at: paragraph.location, effectiveRange: nil) as? String,
               let kind = storage.attribute(.asmoKind, at: paragraph.location, effectiveRange: nil) as? String,
               !(DocLine.Kind(rawValue: kind)?.readOnly ?? true) {
                keepIdentity = (id, kind, paragraph.location)
            }
        }
        if let replacementString, range.length == 0, markdownShortcut(textView, at: range.location, typed: replacementString) {
            return false
        }
        return true
    }

    /// Markdown as you write it: "# " a heading, "- " a bullet, "[] " a checkbox at the start of a line;
    /// **bold**, *italic*, ~~strike~~, `code` and ==highlight== when the closing mark is typed.
    private func markdownShortcut(_ textView: NSTextView, at location: Int, typed: String) -> Bool {
        guard typed.count == 1, let storage = textView.textStorage, textView.markedRange().length == 0 else { return false }
        let string = storage.string as NSString
        let line = string.paragraphRange(for: NSRange(location: min(location, string.length), length: 0))
        guard storage.length == 0 || line.location >= storage.length
                || storage.attribute(.asmoLine, at: line.location, effectiveRange: nil) == nil else { return false }
        let before = string.substring(with: NSRange(location: line.location, length: location - line.location))
        let indent = before.prefix { $0 == "\t" }
        let typedBody = String(before.dropFirst(indent.count))
        let lineStart = line.location + indent.utf16.count
        var body = bodyAttributes
        if typed == " " || typed == "\u{3000}" {
            let bullets = ["-": "• ", "*": "• ", "+": "• ", "[]": "☐ ", "[ ]": "☐ ", "【】": "☐ ", "[x]": "☑ ", "[X]": "☑ "]
            if let marker = bullets[typedBody] {
                insertStyled(marker == "• " ? bullet(depth: indent.count) : NSAttributedString(string: marker, attributes: body),
                             in: textView, replacing: NSRange(location: lineStart, length: typedBody.utf16.count))
                return true
            }
            let sizes: [String: CGFloat] = ["#": 19, "##": 17, "###": 16]
            if let size = sizes[typedBody] {
                body[.font] = NSFont.systemFont(ofSize: size, weight: .semibold)
                textView.insertText(NSAttributedString(string: "", attributes: body),
                                    replacementRange: NSRange(location: lineStart, length: typedBody.utf16.count))
                let live = storage.string as NSString
                let rest = live.paragraphRange(for: NSRange(location: min(lineStart, live.length), length: 0))
                if rest.length > 0, NSMaxRange(rest) <= storage.length { storage.addAttribute(.font, value: body[.font]!, range: rest) }
                textView.typingAttributes[.font] = body[.font]
                return true
            }
            return false
        }
        // Inline marks: the closing mark finishes the span.
        let typedText = before + typed
        let patterns: [(String, (inout [NSAttributedString.Key: Any]) -> Void)] = [
            (#"\*\*([^*\n]+)\*\*$"#, { $0[.font] = NSFont.systemFont(ofSize: 15, weight: .semibold) }),
            (#"__([^_\n]+)__$"#, { $0[.font] = NSFont.systemFont(ofSize: 15, weight: .semibold) }),
            (#"(?<![*])\*([^*\s][^*\n]*)\*$"#, { $0[.obliqueness] = 0.18 }),
            (#"[~～]{2}([^~～\n]+)[~～]{2}$"#, { [quiet] in $0[.strikethroughStyle] = NSUnderlineStyle.single.rawValue; $0[.foregroundColor] = quiet }),
            (#"`([^`\n]+)`$"#, {
                $0[.font] = NSFont.monospacedSystemFont(ofSize: 13.5, weight: .regular)
                $0[.backgroundColor] = PageMarkdown.codeBackground
            }),
            (#"==([^=\n]+)==$"#, { $0[.backgroundColor] = PageMarkdown.highlightBackground }),
        ]
        guard "*_~～`=".contains(typed) else { return false }
        for (pattern, style) in patterns {
            guard let regex = try? NSRegularExpression(pattern: pattern),
                  let match = regex.firstMatch(in: typedText, range: NSRange(location: 0, length: (typedText as NSString).length)) else { continue }
            let inner = (typedText as NSString).substring(with: match.range(at: 1))
            var attributes = bodyAttributes
            style(&attributes)
            let replaced = NSRange(location: line.location + match.range.location, length: match.range.length - typed.utf16.count)
            textView.insertText(NSAttributedString(string: inner, attributes: attributes), replacementRange: replaced)
            // What comes next is plain again.
            textView.typingAttributes = bodyAttributes
            return true
        }
        return false
    }

    /// Typed text keeps the user's formatting but never item, heading or note markers.
    private func cleanTypingAttributes(_ textView: NSTextView) {
        var attributes = textView.typingAttributes
        // Next to a label the page draws (the "# 每天" of a repeating line, an item's time): writing is plain,
        // not in the label's small or bold type.
        if attributes[.asmoTag] != nil || attributes[.asmoTime] != nil {
            attributes[.font] = bodyFont
            attributes[.foregroundColor] = ink
        }
        for key in [NSAttributedString.Key.asmoLine, .asmoKind, .asmoCheck, .asmoTag, .asmoTime, .asmoDay, .asmoNote, .asmoPasting,
                    .asmoHeld, .attachment, .cursor] {
            attributes[key] = nil
        }
        // After a day heading (or with no font) writing starts plain; a heading the writer made keeps its size.
        if textView.typingAttributes[.asmoDay] != nil || attributes[.font] == nil { attributes[.font] = bodyFont }
        // Typing goes on in the page's own font, not the substitute the last Chinese character was drawn with
        // (English after Chinese came out in PingFang).
        if let font = attributes[.font] as? NSFont { attributes[.font] = Self.bodySized(SharedFonts.base(of: font)) }
        if attributes[.strikethroughStyle] != nil { attributes[.strikethroughStyle] = nil; attributes[.foregroundColor] = ink }
        textView.typingAttributes = attributes
    }

    /// The cursor never stands on a date: a click on a heading puts it at the start of that day's writing, and
    /// moving up past a heading goes on to the end of the day before. (Selections can cross headings freely, to
    /// copy; what an edit can't change is decided in shouldChangeTextIn.)
    /// On a bullet with nothing after it the cursor stands where its words go, however it got there (← from there
    /// goes on to the line above).
    func textView(_ textView: NSTextView, willChangeSelectionFromCharacterRange old: NSRange,
                  toCharacterRange new: NSRange) -> NSRange {
        let to = offTheDate(textView, from: old, to: new)
        guard !applying, to.length == 0, let storage = textView.textStorage, to.location < storage.length,
              let bullet = loneBullet(at: to.location, in: storage), to.location < NSMaxRange(bullet) else { return to }
        let left = old.length == 0 && old.location == NSMaxRange(bullet) && NSApp.currentEvent?.type == .keyDown
        return left && bullet.location > 0 ? offTheDate(textView, from: old, to: NSRange(location: bullet.location - 1, length: 0))
            : NSRange(location: NSMaxRange(bullet), length: 0)
    }

    /// The indent, bullet and spaces of the line at `location`, when it has nothing else.
    private func loneBullet(at location: Int, in storage: NSTextStorage) -> NSRange? {
        let string = storage.string as NSString
        let line = string.paragraphRange(for: NSRange(location: min(location, string.length), length: 0))
        let content = NSRange(location: line.location, length: line.length - (string.substring(with: line).hasSuffix("\n") ? 1 : 0))
        return content.length > 0 && bulletLength(string.substring(with: content)) == content.length ? content : nil
    }

    /// How much of a line is its indent, its bullet and the spaces after it (0: no bullet).
    private func bulletLength(_ line: String) -> Int {
        let indent = line.prefix { $0 == "\t" }
        let rest = line.dropFirst(indent.count)
        guard let glyph = rest.first, Self.bulletGlyphs.contains(String(glyph)) else { return 0 }
        let spaces = rest.dropFirst().prefix { $0 == " " }
        return indent.utf16.count + String(glyph).utf16.count + spaces.utf16.count
    }

    /// ⌫ right after a line's bullet, as in any outliner: a line inside another comes out a level; an empty line goes
    /// and the cursor is at the end of the line above; words join the line above. A day's first bullet stays.
    private func deleteAtBullet(_ textView: NSTextView, storage: NSTextStorage, cursor: Int) -> Bool {
        let string = storage.string as NSString
        let line = string.paragraphRange(for: NSRange(location: min(cursor, string.length), length: 0))
        let text = string.substring(with: line)
        let ends = text.hasSuffix("\n")
        let head = bulletLength(ends ? String(text.dropLast()) : text)
        guard head > 0, cursor == line.location + head, !isFixedLine(line, in: storage), day(at: line.location) != nil else { return false }
        if text.hasPrefix("\t") { shiftLevel(textView, by: -1); return true }
        let empty = head == line.length - (ends ? 1 : 0)
        func isDate(_ at: Int) -> Bool { at < string.length && storage.attribute(.asmoDay, at: at, effectiveRange: nil) != nil }
        guard line.location > 0 else { return true }
        let above = string.paragraphRange(for: NSRange(location: line.location - 1, length: 0))
        let first = isDate(above.location)
        let last = NSMaxRange(line) >= string.length || isDate(NSMaxRange(line))
        textView.breakUndoCoalescing()
        redirecting = true
        defer { redirecting = false; textView.breakUndoCoalescing() }
        if empty {
            if first, last { return true }
            // There is always a line to write on at the end of a day.
            textView.insertText("", replacementRange: last ? NSRange(location: line.location, length: head) : line)
            textView.setSelectedRange(NSRange(location: first ? line.location : line.location - 1, length: 0))
            return true
        }
        guard !first else { return true }
        if string.substring(with: above).trimmed.isEmpty || loneBullet(at: above.location, in: storage) != nil {
            // An empty line above: that one goes, this line stays the item it is.
            textView.insertText("", replacementRange: above)
            textView.setSelectedRange(NSRange(location: above.location + head, length: 0))
        } else if isFixedLine(above, in: storage) || containsAttachment(above) {
            textView.setSelectedRange(NSRange(location: line.location - 1, length: 0))
        } else {
            textView.insertText("", replacementRange: NSRange(location: line.location - 1, length: head + 1))
            textView.setSelectedRange(NSRange(location: line.location - 1, length: 0))
        }
        return true
    }

    private func offTheDate(_ textView: NSTextView, from old: NSRange, to new: NSRange) -> NSRange {
        guard !applying, new.length == 0, let storage = textView.textStorage, storage.length > 0 else { return new }
        let string = storage.string as NSString
        let probe = min(new.location, string.length - 1)
        let paragraph = string.paragraphRange(for: NSRange(location: probe, length: 0))
        guard new.location < string.length || string.character(at: string.length - 1) != 10,
              storage.attribute(.asmoDay, at: paragraph.location, effectiveRange: nil) != nil,
              NSLocationInRange(new.location, paragraph) || new.location == string.length else { return new }
        let below = min(NSMaxRange(paragraph), string.length)
        // Only ↑ / ← continue up to the day before; a click (or anything else) lands below the date.
        let event = NSApp.currentEvent
        let arrowUp = event?.type == .keyDown && [123, 126, 115, 116].contains(event?.keyCode ?? 0)
        let goingUp = arrowUp && new.location < old.location
        if goingUp, paragraph.location > 0 { return NSRange(location: paragraph.location - 1, length: 0) }
        if event?.type == .keyDown { return NSRange(location: below, length: 0) }
        // A click on a date: write in that day, on its writing line (the empty line at the end of its section),
        // never at the start of its first item.
        var line = below
        var last = below
        while line < string.length {
            let next = string.paragraphRange(for: NSRange(location: line, length: 0))
            if storage.attribute(.asmoDay, at: next.location, effectiveRange: nil) != nil { break }
            last = next.location
            line = NSMaxRange(next)
            if next.length == 0 { break }
        }
        let writing = string.paragraphRange(for: NSRange(location: min(last, max(0, string.length - 1)), length: 0))
        let empty = Self.stripMarker(string.substring(with: writing).trimmed).trimmed.isEmpty
            && storage.attribute(.asmoLine, at: writing.location, effectiveRange: nil) == nil
        if empty { return NSRange(location: writing.location, length: 0) }
        return NSRange(location: below, length: 0)
    }

    /// The day a position is in: the nearest date heading above it. Looked up on every cursor move, so it only
    /// walks up the few lines to that heading (never reads the whole page).
    func day(at location: Int) -> PlanDate? {
        guard let storage = view?.textStorage, storage.length > 0 else { return nil }
        let string = storage.string as NSString
        var probe = min(location, string.length - 1)
        while true {
            let paragraph = string.paragraphRange(for: NSRange(location: probe, length: 0))
            if let key = storage.attribute(.asmoDay, at: paragraph.location, effectiveRange: nil) as? String {
                if let known = dayKeys[key] { return known }
                let day = JournalDays.date(forKey: key)
                dayKeys[key] = day
                return day
            }
            guard paragraph.location > 0 else { return nil }
            probe = paragraph.location - 1
        }
    }

    func textView(_ textView: NSTextView, clickedOnLink link: Any, at charIndex: Int) -> Bool {
        if let url = link as? URL, openNoteLink(url, at: charIndex) { return true }
        return false
    }

    func textViewDidChangeSelection(_ notification: Notification) {
        guard let textView = notification.object as? NSTextView, !applying else { return }
        (textView as? DocTextView)?.updateHashMenu()
        // The cursor left the line a day's order waited on: put in order now.
        if let waiting = waitingOrderAt, let storage = textView.textStorage {
            let string = storage.string as NSString
            let at = min(textView.selectedRange().location, string.length)
            let line = at < string.length || at == 0 ? string.paragraphRange(for: NSRange(location: at, length: 0)).location : at
            if line != waiting {
                waitingOrderAt = nil
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { [weak self] in
                    guard let self, !self.applying else { return }
                    self.reconciled = []
                    self.reconcile(self.parent.days)
                }
            }
        }
        // The cursor left the line that was being written: now its time is read and it goes to its place.
        if let writing = writingLineAt, let storage = textView.textStorage {
            let string = storage.string as NSString
            let at = min(textView.selectedRange().location, string.length)
            if string.paragraphRange(for: NSRange(location: at, length: 0)).location != writing {
                writingLineAt = nil
                // After the change that moved the cursor (a Return) has asked for its own, later save.
                DispatchQueue.main.async { [weak self] in self?.scheduleSync(after: 0.35) }
            }
        }
        if let emptied = emptiedUnderCursor {
            let cursor = textView.selectedRange().location
            let line = paragraphs().first { $0.id == emptied }
            if line.map({ !cursorIsOn($0.range, cursor) }) ?? true {
                emptiedUnderCursor = nil
                scheduleSync()
            }
        }
        // The cursor left a line whose item changed while it was being written: drawn as the item is now.
        if let waiting = waitingLine, let storage = textView.textStorage, storage.length > 0 {
            let at = min(textView.selectedRange().location, storage.length - 1)
            if storage.attribute(.asmoLine, at: at, effectiveRange: nil) as? String != waiting {
                waitingLine = nil
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { [weak self] in
                    guard let self else { return }
                    self.syncEdits()
                    self.reconciled = []
                    self.reconcile(self.parent.days)
                }
            }
        }
        // The format bar follows a selection made with the keyboard too (a mouse selection shows it on mouse up).
        if NSEvent.pressedMouseButtons & 1 == 0 { (textView as? DocTextView)?.refreshSelectionBar(after: 0.25) }
        cleanTypingAttributes(textView)
    }

    // MARK: Checkboxes

    func toggleCheck(at index: Int) {
        guard let storage = view?.textStorage,
              let id = storage.attribute(.asmoCheck, at: index, effectiveRange: nil) as? String,
              let kind = kinds[id], let day = lineDays[id] else { return }
        parent.actions.toggle(DocLine(kind: kind, id: id, title: ""), day)
    }

    // MARK: Store → document

    /// Brings the document in line with stored data without disturbing the line being edited:
    /// redraws lines that changed elsewhere, adds lines for new items, removes lines for items that are gone.
    /// An item line the store changed while the cursor was on it (drawn again when the cursor leaves).
    private var waitingLine: String?

    /// A redraw waiting for an input method's composition to be confirmed.
    private var reconcileAfterComposing = false

    func reconcile(_ days: [DocDay]) {
        guard let view, let storage = view.textStorage, !applying else { return }
        // Drawing changes the text, which would end a composition (keeping its unconfirmed letters): drawn after.
        if view.hasMarkedText() {
            guard !reconcileAfterComposing else { return }
            reconcileAfterComposing = true
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { [weak self] in
                guard let self else { return }
                self.reconcileAfterComposing = false
                self.reconcile(self.parent.days)
            }
            return
        }
        #if DEBUG
        let started = Date.now
        defer { PerfLog.note("reconcile", since: started) }
        #endif
        // Edits not saved yet (deleting lines, say): save them first and wait for the store to catch up, or the
        // stale store would draw the deleted lines right back.
        if let pending = pendingSync, !pending.isCancelled {
            pending.cancel()
            pendingSync = nil
            syncEdits(pausing: true)
            // What changed elsewhere is drawn once the store has the page's edits (even if they changed nothing).
            DispatchQueue.main.async { [weak self] in
                guard let self, self.pendingSync == nil else { return }
                self.reconcile(self.parent.days)
            }
            return
        }
        // Nothing the page shows changed (most updates: a timer, the window, another view): nothing to do.
        // Reading a long page back costs real time, so don't.
        if days == reconciled { return }
        reconciled = days
        let list = paragraphs()
        let editing = view.window?.firstResponder === view ? view.selectedRange() : nil
        let place = readerPlace(list)
        var wanted: [String: (DocLine, PlanDate)] = [:]
        for day in days { for line in day.lines { wanted[line.id] = (line, day.day) } }
        confirmed.formUnion(wanted.keys)
        applying = true
        var changed = false
        // Lines changed in place (not through the text view): the typed history no longer matches the text.
        var rewritten = false
        // Lines drawn as the store has them: saved as they are, so a later save doesn't write them back changed.
        var asStored = Set<String>()
        defer {
            applying = false
            if !asStored.isEmpty { markSynced(ids: asStored) }
            if changed { roomForLabels(); linkNotes(); restore(place); view.setNeedsDisplay(view.visibleRect) }
        }
        // Redraw or remove, bottom-up.
        for (index, paragraph) in list.enumerated().reversed() where !paragraph.isHeading {
            guard let id = paragraph.id else { continue }
            let string = storage.string as NSString
            let underCursor = editing.map { NSLocationInRange($0.location, paragraph.range) } ?? false
            if let (line, day) = wanted[id] {
                // Put under another item elsewhere (an agent's move; the page didn't change where it hangs since):
                // drawn at the store's depth. Where the page put it and hasn't saved yet stays.
                let saved = synced[id]
                // Its own parent or one further up changed elsewhere: the page hasn't moved this line since it saved
                // it (same depth, same line above it), but the store's depth for it is different now.
                let storeDepth = line.kind == .task && saved != nil && saved?.depth == paragraph.depth
                    && (parentID(for: index, in: list) ?? nil)?.uuidString == saved?.parent && line.depth != paragraph.depth
                let depth = storeDepth ? line.depth : paragraph.depth
                if paragraph.day != day {
                    storage.deleteCharacters(in: paragraph.range)
                    changed = true
                    rewritten = true
                    drawn[id] = nil
                } else if drawn[id] != line.signature && !storeDepth && pageShows(line, in: paragraph) {
                    // Already as stored (the store took it from this page): only the indent of wrapped lines follows.
                    var shown = line
                    shown.depth = paragraph.depth
                    drawn[id] = line.signature
                    storage.addAttribute(.paragraphStyle, value: hangingStyle(for: shown), range: paragraph.range)
                } else if (drawn[id] != line.signature || storeDepth) && underCursor {
                    // Left alone while being written in: drawn again once the cursor leaves the line (a time
                    // written over as "5点到7点半" then shows as 17:00–19:30).
                    reconciled = []
                    waitingLine = id
                } else if drawn[id] != line.signature || storeDepth {
                    var redrawn = line
                    redrawn.depth = depth
                    let text = NSMutableAttributedString(attributedString: render(redrawn, day: day))
                    changed = true
                    if retimed.remove(id) != nil {
                        // The time just written here, drawn as one: ⌘Z brings the words back.
                        if !string.substring(with: paragraph.range).hasSuffix("\n") { text.deleteCharacters(in: NSRange(location: text.length - 1, length: 1)) }
                        if replaceUndoably(paragraph.range, with: text) { readTimeNow = true }
                    } else {
                        storage.replaceCharacters(in: paragraph.range, with: text)
                        rewritten = true
                    }
                    asStored.insert(id)
                }
            } else if confirmed.contains(id) {
                // The item is gone (turned into a repeating one, deleted elsewhere): its line goes, even under
                // the cursor (the cursor stays where the line was).
                _ = underCursor
                confirmed.remove(id)
                storage.deleteCharacters(in: paragraph.range)
                changed = true
                rewritten = true
                drawn[id] = nil
                kinds[id] = nil
                lineDays[id] = nil
            }
        }
        if rewritten { resetUndo() }
        // Add lines for items that aren't in the document yet, each right after the line that comes before it in
        // the day's order (a subtask straight under its parent, or under the sibling before it), else right under
        // the heading. Never after the day's last item: a subtask put there sits under another item, and the next
        // save would take that item for its parent. (Never one just deleted here: the store may not have caught up.)
        var present = Set(paragraphs().compactMap(\.id))
        let fresh = Set(removedHere.filter { Date.now.timeIntervalSince($0.value) < 3 }.keys)
        for day in days {
            for (index, line) in day.lines.enumerated() where !present.contains(line.id) && !fresh.contains(line.id) {
                let current = paragraphs()
                guard let headingIndex = current.firstIndex(where: { $0.isHeading && $0.day == day.day }) else { continue }
                var end = headingIndex + 1
                while end < current.count, !current[end].isHeading { end += 1 }
                let section = current[(headingIndex + 1)..<end]
                let before = day.lines[..<index].reversed().first { earlier in section.contains { $0.id == earlier.id } }
                let insertAt = before.flatMap { earlier in section.first { $0.id == earlier.id } }.map { NSMaxRange($0.range) }
                    ?? NSMaxRange(current[headingIndex].range)
                // Its own line: after a line without a break (the page's last), a break first.
                let text = NSMutableAttributedString()
                if PageIdentity.needsBreak(before: insertAt, in: storage.string) {
                    text.append(NSAttributedString(string: "\n", attributes: bodyAttributes))
                }
                text.append(render(line, day: day.day))
                // Put in through the text view, as a step of its own: ⌘Z still goes back through what was typed.
                let sent = sentAway.remove(line.id) != nil
                guard replaceUndoably(NSRange(location: insertAt, length: 0), with: text, andBefore: sent) else { continue }
                present.insert(line.id)
                storeAdded.insert(line.id)
                asStored.insert(line.id)
                changed = true
            }
        }
        if orderItems(days) { changed = true }
    }

    /// The line on the page already reads as the stored item: the same time (drawn as a time), words, repeat tag
    /// and done state. Its depth is the page's own and isn't compared.
    private func pageShows(_ line: DocLine, in paragraph: Paragraph) -> Bool {
        guard let storage = view?.textStorage, NSMaxRange(paragraph.range) <= storage.length else { return false }
        let string = storage.string as NSString
        var time = "", words = "", tag = ""
        var bullet = false
        storage.enumerateAttributes(in: paragraph.range) { attributes, range, _ in
            if attributes[.asmoCheck] != nil { bullet = true }
            guard attributes[.asmoCheck] == nil, attributes[.attachment] == nil else { return }
            let piece = string.substring(with: range)
            if attributes[.asmoTag] != nil { tag += piece } else if attributes[.asmoTime] != nil { time += piece } else { words += piece }
        }
        let shownTag = tag.trimmed.hasPrefix("#") ? String(tag.trimmed.dropFirst()).trimmed : tag.trimmed
        // An item's line without its bullet (pasted over with the bullet selected) is drawn again.
        if line.kind == .task || line.kind == .routine, !bullet { return false }
        return time.trimmed == (line.time ?? "") && words.trimmed == line.title && shownTag == (line.tag ?? "")
            && titleFormat(in: paragraph.range).struck == line.done
    }

    /// Each day's items stand under its heading in the day's order: timed ones by time first, then the rest (the
    /// order `days` gives). A line written at the bottom that became an item, or an item given a time, moves up
    /// into its place, with the writing under it (a quote, a picture) going along. The cursor goes with the line
    /// it's on. Not while a line between two items is being written (it'd be pushed away under the writer): that
    /// day waits until the cursor leaves the line.
    @discardableResult
    private func orderItems(_ days: [DocDay]) -> Bool {
        guard let view, let storage = view.textStorage else { return false }
        var moved = false
        for day in days where !day.lines.isEmpty {
            let list = paragraphs()
            guard let headingIndex = list.firstIndex(where: { $0.isHeading && $0.day == day.day }) else { continue }
            var end = headingIndex + 1
            while end < list.count, !list[end].isHeading { end += 1 }
            let section = Array(list[(headingIndex + 1)..<end])
            guard let sectionStart = section.first?.range.location, let sectionEnd = section.last.map({ NSMaxRange($0.range) }) else { continue }
            let wantedIDs = day.lines.map(\.id)
            let wantedSet = Set(wantedIDs)
            let ids = section.map { paragraph in paragraph.id.flatMap { wantedSet.contains($0) ? $0 : nil } }
            // Empty lines and writing not saved yet below the last item stay at the bottom, where they're written.
            let blank = section.map { (Self.stripMarker($0.text).trimmed.isEmpty && !containsAttachment($0.range)) || isTyped($0) }
            // Every wanted line must be on the page (a line still to be added comes on the next pass).
            guard let order = PageSegments.order(ids: ids, blank: blank, wanted: wantedIDs) else { continue }
            if order == Array(section.indices) { continue }
            let cursor = view.selectedRange()
            let cursorLine = section.firstIndex { NSLocationInRange(cursor.location, $0.range) }
            let items = section.indices.filter { ids[$0] != nil }
            if let line = cursorLine, ids[line] == nil, let first = items.first, let last = items.last, line > first, line < last {
                reconciled = []
                waitingOrderAt = section[line].range.location
                continue
            }
            let text = NSMutableAttributedString()
            var starts: [Int: Int] = [:]
            for line in order {
                starts[line] = sectionStart + text.length
                let piece = storage.attributedSubstring(from: section[line].range)
                text.append(piece)
                if !piece.string.hasSuffix("\n") { text.append(NSAttributedString(string: "\n", attributes: bodyAttributes)) }
            }
            let endsWithBreak = (storage.string as NSString).character(at: sectionEnd - 1) == 10
            if !endsWithBreak, text.string.hasSuffix("\n") { text.deleteCharacters(in: NSRange(location: text.length - 1, length: 1)) }
            guard replaceUndoably(NSRange(location: sectionStart, length: sectionEnd - sectionStart), with: text, andBefore: readTimeNow) else { continue }
            readTimeNow = false
            moved = true
            if let line = cursorLine, let start = starts[line] {
                let offset = cursor.location - section[line].range.location
                view.setSelectedRange(NSRange(location: min(storage.length, start + offset), length: 0))
            }
        }
        return moved
    }

    /// What stays where it is on screen while the page changes around it.
    enum Place {
        case caret(CGFloat), heading(PlanDate, CGFloat), item(String, CGFloat)
    }

    /// The day the page was brought to the top for, while the reader hasn't scrolled away or written since.
    private var broughtTo: (day: PlanDate, y: CGFloat)?

    /// Where a character's line is, in the text view.
    private func lineTop(at location: Int) -> CGFloat? {
        guard let view, let layout = view.layoutManager, let storage = view.textStorage, storage.length > 0 else { return nil }
        if location >= storage.length, layout.extraLineFragmentTextContainer != nil {
            return layout.extraLineFragmentRect.minY + view.textContainerOrigin.y
        }
        let glyph = layout.glyphIndexForCharacter(at: min(location, storage.length - 1))
        return layout.lineFragmentRect(forGlyphAt: glyph, effectiveRange: nil).minY + view.textContainerOrigin.y
    }

    /// Where a day's heading itself is: under the room above it (the rule, the goals, yesterday's label), which comes
    /// and goes with what the days hold.
    private func headingTop(_ heading: Paragraph) -> CGFloat? {
        let style = view?.textStorage?.attribute(.paragraphStyle, at: heading.range.location, effectiveRange: nil) as? NSParagraphStyle
        return lineTop(at: heading.range.location).map { $0 + (style?.paragraphSpacingBefore ?? 0) }
    }

    /// The day just opened; else the line being written, when it's in the window; else the first line in the window.
    func readerPlace(_ known: [Paragraph]? = nil) -> Place? {
        guard parent.scrolls, let view, let clip = view.enclosingScrollView?.contentView, clip.bounds.height > 0,
              let layout = view.layoutManager, let container = view.textContainer else { return nil }
        let list = known ?? paragraphs()
        let top = clip.bounds.minY
        if let broughtTo, abs(broughtTo.y - top) < 1,
           let heading = list.first(where: { $0.isHeading && $0.day == broughtTo.day }), let y = headingTop(heading) {
            return .heading(broughtTo.day, y - top)
        }
        if view.window?.firstResponder === view, let y = lineTop(at: view.selectedRange().location), y >= top, y < clip.bounds.maxY {
            return .caret(y - top)
        }
        let point = NSPoint(x: view.textContainerInset.width + 1, y: top - view.textContainerOrigin.y + 1)
        let index = layout.characterIndex(for: point, in: container, fractionOfDistanceBetweenInsertionPoints: nil)
        guard let first = list.firstIndex(where: { NSMaxRange($0.range) > index }) else { return nil }
        for paragraph in list[first...].prefix(40) {
            if paragraph.isHeading, let day = paragraph.day, let y = headingTop(paragraph) { return .heading(day, y - top) }
            if let id = paragraph.id, let y = lineTop(at: paragraph.range.location) { return .item(id, y - top) }
        }
        return nil
    }

    func restore(_ place: Place?) {
        guard let place, let view, let scroll = view.enclosingScrollView, let layout = view.layoutManager, let container = view.textContainer else { return }
        // Heights above an unlaid stretch are guesses: laid out first, down to the end of the window.
        layout.ensureLayout(for: container)
        let now: CGFloat?, offset: CGFloat
        switch place {
        case .caret(let y): (now, offset) = (lineTop(at: view.selectedRange().location), y)
        case .heading(let day, let y): (now, offset) = (paragraphs().first { $0.isHeading && $0.day == day }.flatMap(headingTop), y)
        case .item(let id, let y): (now, offset) = (paragraphs().first { $0.id == id }.flatMap { lineTop(at: $0.range.location) }, y)
        }
        guard let y = now else { return }
        let clip = scroll.contentView
        let wanted = max(0, min(y - offset, view.frame.height - clip.bounds.height))
        if abs(clip.bounds.minY - wanted) > 0.5 {
            clip.scroll(to: NSPoint(x: clip.bounds.minX, y: wanted))
            scroll.reflectScrolledClipView(clip)
        }
        if case .heading(let day, _) = place, broughtTo?.day == day { broughtTo = (day, clip.bounds.minY) }
    }

    func scroll(to day: PlanDate) {
        anchor = day
        guard let view else { return }
        // Put the cursor on the day's empty writing line (the last line of its section).
        let list = paragraphs()
        if let start = list.firstIndex(where: { $0.isHeading && $0.day == day }) {
            var last = list[start]
            var cursor = start + 1
            while cursor < list.count, !list[cursor].isHeading { last = list[cursor]; cursor += 1 }
            view.setSelectedRange(NSRange(location: last.range.location + (last.id == nil ? max(0, last.range.length - 1) : last.range.length), length: 0))
            // In a long document (many days), bring the day's heading to the top of the window.
            if let layout = view.layoutManager, let container = view.textContainer, let clip = view.enclosingScrollView?.contentView {
                layout.ensureLayout(for: container)
                let glyphs = layout.glyphRange(forCharacterRange: list[start].range, actualCharacterRange: nil)
                var top = layout.boundingRect(forGlyphRange: glyphs, in: container).minY + view.textContainerInset.height
                // Today: from the top of what's shown above it (长期目标).
                if todayHost != nil, list[start].range.length > 0,
                   view.textStorage?.attribute(.asmoToday, at: list[start].range.location, effectiveRange: nil) != nil {
                    top -= todaySpace + 16
                }
                if clip.bounds.height > 0, view.bounds.height > clip.bounds.height {
                    // Straight to the place: `scrollToVisible` stops wherever it finds the day visible, and that
                    // isn't the same on every macOS (on 27 the section above today was left off the window).
                    clip.scroll(to: NSPoint(x: clip.bounds.minX, y: max(0, min(top - 14, view.frame.height - clip.bounds.height))))
                    view.enclosingScrollView?.reflectScrolledClipView(clip)
                    broughtTo = (day, clip.bounds.minY)
                }
            }
        }
    }
}
#endif
