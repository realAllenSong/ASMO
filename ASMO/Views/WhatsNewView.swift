#if os(macOS)
import AppKit
import Observation
import SwiftUI

/// Decides, once per launch, whether to tell the person what's new (see `WhatsNew`), and waits for a quiet moment.
@MainActor
@Observable
final class WhatsNewCenter {
    static let shared = WhatsNewCenter()
    /// The last version the person was told about. Test runs keep their own, so they never mark the real one seen.
    static let seenKey: String = {
        #if DEBUG
        if ProcessInfo.processInfo.environment["ASMO_TEST_STORE"] != nil { return "whatsNewSeen.test" }
        #endif
        return "whatsNewSeen"
    }()

    /// The releases to tell about at the next quiet moment; empty once shown or when there is nothing.
    private(set) var pending: [WhatsNew.Entry] = []
    @ObservationIgnored private var lastKey = Date.distantPast
    @ObservationIgnored private var monitor: Any?
    @ObservationIgnored private var started = false

    /// Every release's highlights carried in the app (ASMO/Resources/WhatsNew.json).
    static let bundled: [WhatsNew.Entry] = {
        guard let url = Bundle.main.url(forResource: "WhatsNew", withExtension: "json"),
              let data = try? Data(contentsOf: url) else { return [] }
        return WhatsNew.decode(data)
    }()

    static var chinese: Bool { !AppLanguage.isEnglish }

    /// At launch. `usedBefore`: the welcome was finished before, so this isn't a new install.
    func start(usedBefore: Bool, defaults: UserDefaults = .standard) {
        guard !started else { return }
        started = true
        let decision = WhatsNew.decide(lastSeen: defaults.string(forKey: Self.seenKey), current: Updater.currentVersion,
                                       usedBefore: usedBefore, entries: Self.bundled)
        if decision.entries.isEmpty {
            defaults.set(decision.record, forKey: Self.seenKey)
            return
        }
        pending = decision.entries
        record = decision.record
        // Key presses only mark the time; the event goes on untouched.
        monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            self?.lastKey = .now
            return event
        }
    }

    @ObservationIgnored private var record: String?

    /// Whether it may show now (the page decides about its own sheets).
    func canShow(otherSheetOpen: Bool) -> Bool {
        guard !pending.isEmpty else { return false }
        return WhatsNew.canShow(windowOpen: NSApp.windows.contains { $0.title == AppName.window && $0.isVisible && !$0.isMiniaturized }, otherSheetOpen: otherSheetOpen,
                                focusWriting: UserDefaults.standard.bool(forKey: "writingFocus"),
                                installing: Updater.shared.state == .installing,
                                secondsSinceTyping: Date.now.timeIntervalSince(lastKey))
    }

    /// Shown and closed: never again for these versions.
    func seen() {
        if let record { UserDefaults.standard.set(record, forKey: Self.seenKey) }
        pending = []
        if let monitor { NSEvent.removeMonitor(monitor) }
        monitor = nil
    }

    /// For Settings ▸ What's new: this version's highlights (or the latest release that has some).
    static var current: [WhatsNew.Entry] {
        let upTo = bundled.filter { !WhatsNew.isNewer($0.version, than: Updater.currentVersion) }
        return Array(upTo.prefix(1))
    }

    #if DEBUG
    /// Debug: pretend the last version seen was `version` (nil: forget it) and decide again.
    func debugRestart(lastSeen version: String?, usedBefore: Bool = true) {
        if let version { UserDefaults.standard.set(version, forKey: Self.seenKey) }
        else { UserDefaults.standard.removeObject(forKey: Self.seenKey) }
        if let monitor { NSEvent.removeMonitor(monitor) }
        monitor = nil
        started = false
        pending = []
        start(usedBefore: usedBefore)
    }
    #endif
}

/// 「已更新到 2.16」: a few lines of what's new, the full changelog one click away, and OK.
struct WhatsNewView: View {
    let entries: [WhatsNew.Entry]
    /// Opened from Settings rather than after an update.
    var fromSettings = false
    let done: () -> Void
    @Environment(\.colorScheme) private var scheme

    private var theme: PlannerTheme { PlannerTheme(dark: scheme == .dark) }
    private var version: String { fromSettings ? (entries.first?.version ?? Updater.currentVersion) : Updater.currentVersion }
    private var lines: [String] { WhatsNew.lines(entries, chinese: WhatsNewCenter.chinese) }
    private var changelog: URL {
        URL(string: WhatsNewCenter.chinese
            ? "https://github.com/realAllenSong/ASMO/blob/main/CHANGELOG.zh.md"
            : "https://github.com/realAllenSong/ASMO/blob/main/CHANGELOG.md")!
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(fromSettings ? String(localized: "\(version) 的新功能") : String(localized: "已更新到 \(version)"))
                .font(.system(size: 19, weight: .semibold))
                .accessibilityAddTraits(.isHeader)
                .padding(.bottom, 16)
            VStack(alignment: .leading, spacing: 11) {
                ForEach(lines, id: \.self) { line in
                    HStack(alignment: .firstTextBaseline, spacing: 10) {
                        Circle().fill(theme.accent).frame(width: 5, height: 5)
                            .alignmentGuide(.firstTextBaseline) { $0[.bottom] + 3 }
                        Text(line).font(.system(size: 14)).lineSpacing(3)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
            HStack {
                Link(destination: changelog) {
                    HStack(spacing: 3) {
                        Text(String(localized: "完整更新记录"))
                        Image(systemName: "arrow.up.right").font(.system(size: 10, weight: .semibold))
                    }
                }
                .font(.system(size: 13)).foregroundStyle(theme.quiet)
                Spacer()
                Button(action: done) { Text(String(localized: "好")).frame(minWidth: 46) }
                    .buttonStyle(PlannerActionStyle(theme: theme, primary: true))
                    .keyboardShortcut(.defaultAction)
            }
            .padding(.top, 24)
        }
        .padding(.horizontal, 26).padding(.top, 24).padding(.bottom, 20)
        .frame(width: 420, alignment: .leading)
        .background(theme.paper, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay { RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(theme.line) }
        .shadow(color: .black.opacity(scheme == .dark ? 0.33 : 0.12), radius: 22, y: 12)
        .foregroundStyle(theme.ink)
        .tint(theme.accent)
        .accessibilityAddTraits(.isModal)
        .onExitCommand(perform: done)
    }
}
#endif
