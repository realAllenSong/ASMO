#if os(macOS)
import AppKit

/// How large the page is drawn (⌘+ / ⌘- / ⌘0, 显示 menu): the days and the notes together, kept between launches.
/// The whole page scales (words, pictures, tables) and the column re-flows to the window, as a browser zooms.
@MainActor
enum PageZoom {
    static let steps: [CGFloat] = [0.67, 0.75, 0.8, 0.9, 1, 1.1, 1.25, 1.5, 1.75, 2]
    static let changed = Notification.Name("ASMO.PageZoom")
    private static let key = "pageZoom"

    static var value: CGFloat {
        let stored = UserDefaults.standard.double(forKey: key)
        return stored > 0 ? min(2, max(0.67, CGFloat(stored))) : 1
    }

    static func zoomIn() { set(steps.first { $0 > value + 0.001 } ?? steps.last!) }
    static func zoomOut() { set(steps.last { $0 < value - 0.001 } ?? steps.first!) }
    static func reset() { set(1) }

    static func set(_ new: CGFloat) {
        guard abs(new - value) > 0.001 else { return }
        UserDefaults.standard.set(Double(new), forKey: key)
        NotificationCenter.default.post(name: changed, object: nil)
    }

    /// ⌘= (⌘+ without shift), ⌘+, ⌘- and ⌘0 from a page that has the keyboard (the menu shows ⌘+ but a US
    /// keyboard sends "=").
    static func handle(_ event: NSEvent) -> Bool {
        let flags = event.modifierFlags.intersection(.deviceIndependentFlagsMask).subtracting([.shift, .capsLock, .numericPad, .function])
        guard flags == .command, let key = event.charactersIgnoringModifiers else { return false }
        switch key {
        case "=", "+": zoomIn(); return true
        case "-", "_": zoomOut(); return true
        case "0": reset(); return true
        default: return false
        }
    }

    /// Draws a scroll view's page at the zoom (now and whenever it changes); its page keeps the visible width.
    static func follow(_ scroll: NSScrollView) {
        apply(to: scroll)
        NotificationCenter.default.addObserver(forName: changed, object: nil, queue: .main) { [weak scroll] _ in
            MainActor.assumeIsolated { if let scroll { apply(to: scroll) } }
        }
    }

    static func apply(to scroll: NSScrollView) {
        let wanted = value
        guard abs(scroll.magnification - wanted) > 0.001 else { return }
        scroll.minMagnification = 0.5
        scroll.maxMagnification = 3
        // The line at the top of the window stays there.
        let top = scroll.contentView.bounds.origin
        scroll.magnification = wanted
        fitWidth(scroll)
        scroll.contentView.scroll(to: NSPoint(x: 0, y: top.y))
        scroll.reflectScrolledClipView(scroll.contentView)
    }

    /// The page is as wide as what's visible of it (magnified, the clip view shows less of the page than its
    /// own width).
    static func fitWidth(_ scroll: NSScrollView) {
        guard let page = scroll.documentView else { return }
        let width = scroll.contentView.bounds.width
        if width > 50, abs(page.frame.width - width) > 0.5 { page.setFrameSize(NSSize(width: width, height: page.frame.height)) }
    }
}
#endif
