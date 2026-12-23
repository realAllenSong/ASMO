import Observation
import SwiftUI

extension String {
    /// Every `String(localized:)` in the app comes through here (it wins over Foundation's, which only knows the
    /// language the app was opened in): the words follow a language chosen while 逐日 is open.
    init(localized words: String.LocalizationValue) {
        self.init(localized: words, table: nil, bundle: AppLanguage.words, locale: AppLanguage.locale)
    }

    /// This text in the app's language, when it is fixed wording the app ships (helpers that take a plain string
    /// look their titles up here). Anything that isn't a known phrase comes back unchanged.
    var localized: String { AppLanguage.words.localizedString(forKey: self, value: self, table: nil) }
}

extension Date {
    /// "Dec 23, 2026 at 7:02 PM" in the language spoken now (wins over Foundation's, as above).
    func formatted(date: Date.FormatStyle.DateStyle, time: Date.FormatStyle.TimeStyle) -> String {
        formatted(Date.FormatStyle(date: date, time: time, locale: AppLanguage.locale))
    }
}

/// The language the app's interface is shown in, and the dates and weekdays written in it.
enum AppLanguage {
    /// What Settings ▸ 语言 offers. Stored as the app's own AppleLanguages, which macOS reads at launch.
    enum Choice: String, CaseIterable {
        case system, chinese, english

        var label: String {
            switch self {
            case .system: String(localized: "跟随系统")
            case .chinese: "中文"
            case .english: "English"
            }
        }

        var languages: [String]? {
            switch self {
            case .system: nil
            case .chinese: ["zh-Hans"]
            case .english: ["en"]
            }
        }
    }

    /// The choice saved for this app (not the system-wide list macOS falls back to).
    static var choice: Choice {
        get {
            let own = UserDefaults.standard.persistentDomain(forName: Bundle.main.bundleIdentifier ?? "")?["AppleLanguages"] as? [String]
            guard let first = own?.first else { return .system }
            return first.hasPrefix("en") ? .english : first.hasPrefix("zh") ? .chinese : .system
        }
        set {
            if let languages = newValue.languages { UserDefaults.standard.set(languages, forKey: "AppleLanguages") }
            else { UserDefaults.standard.removeObject(forKey: "AppleLanguages") }
        }
    }

    #if os(macOS)
    /// The welcome's first answer: 逐日 goes on in `choice` at once, without closing. macOS reads the saved choice the
    /// next time it opens (test runs share the settings with the app in use, so theirs isn't saved).
    @MainActor
    static func speak(_ choice: Choice) {
        guard choice != .system else { return }
        if ProcessInfo.processInfo.environment["ASMO_TEST_STORE"] == nil { self.choice = choice }
        shown = choice
        guard (choice == .english) != isEnglish else { return }
        let code = choice == .english ? "en" : "zh-Hans"
        var region = Locale.Components(locale: .current)
        region.languageComponents = Locale.Language.Components(identifier: code)
        region.hourCycle = Locale.current.hourCycle
        english = choice == .english
        words = Bundle.main.path(forResource: code, ofType: "lproj").flatMap(Bundle.init(path:)) ?? .main
        locale = Locale(components: region)
        MenuWords.speak(english: isEnglish)
        spoken.changes += 1
        // The days under the welcome are a lot to draw again: once its next screen has come in, or that would stutter.
        let change = spoken.changes
        Task { @MainActor in
            try? await Task.sleep(for: .seconds(0.7))
            if spoken.changes == change { spoken.settled = change }
        }
    }
    #endif

    /// The choice on screen now (one made in Settings shows after reopening).
    nonisolated(unsafe) static private(set) var shown = choice
    /// Set only by `speak`; until then everything is what macOS opened the app in.
    nonisolated(unsafe) private static var english: Bool?
    nonisolated(unsafe) static private(set) var words = Bundle.main
    /// For dates and numbers in the interface.
    nonisolated(unsafe) static private(set) var locale = Locale.current

    /// Counts the changes, for views to draw again: the welcome at once, the rest a moment later.
    @Observable final class Spoken { var changes = 0; var settled = 0 }
    @MainActor static let spoken = Spoken()

    /// People who used 逐日 before it spoke English keep the Chinese interface; new installs follow the system.
    static func keepChineseForEarlierUsers(_ defaults: UserDefaults) {
        guard !defaults.bool(forKey: "languageChosen") else { return }
        defaults.set(true, forKey: "languageChosen")
        if defaults.bool(forKey: "paperLookApplied") { choice = .chinese }
    }

    static var isEnglish: Bool { english ?? openedInEnglish }
    /// What macOS opened the app in.
    static var openedInEnglish: Bool { Bundle.main.preferredLocalizations.first?.hasPrefix("en") ?? false }

    private static var plain: Locale { isEnglish ? Locale(identifier: "en_US") : Locale(identifier: "zh_Hans_CN") }

    private static func date(_ year: Int, _ month: Int, _ day: Int = 1) -> Date {
        Calendar(identifier: .gregorian).date(from: DateComponents(year: year, month: month, day: day, hour: 12)) ?? .now
    }

    /// "2026年11月" / "November 2026".
    static func monthTitle(year: Int, month: Int) -> String {
        isEnglish ? date(year, month).formatted(.dateTime.month(.wide).year().locale(plain)) : "\(year)年\(month)月"
    }

    /// "11 月 11 日" / "Nov 11".
    static func dayTitle(month: Int, day: Int) -> String {
        isEnglish ? date(2001, month, day).formatted(.dateTime.month(.abbreviated).day().locale(plain)) : "\(month) 月 \(day) 日"
    }

    /// Weekday names by calendar index (1 = Sunday): "周日" / "Sun"; `short` gives "日" / "S".
    static func weekday(_ index: Int, short: Bool = false) -> String {
        let chinese = ["日", "一", "二", "三", "四", "五", "六"][(index - 1 + 7) % 7]
        guard isEnglish else { return short ? chinese : "周" + chinese }
        var calendar = Calendar(identifier: .gregorian)
        calendar.locale = plain
        let symbols = short ? calendar.veryShortWeekdaySymbols : calendar.shortWeekdaySymbols
        return symbols[(index - 1 + 7) % 7]
    }
}

extension View {
    /// The words of `Text("…")` in the language spoken now. On the window's content and on every SwiftUI view AppKit holds.
    func inAppLanguage(atOnce: Bool = false) -> some View { modifier(InAppLanguage(atOnce: atOnce)) }
}

private struct InAppLanguage: ViewModifier {
    let atOnce: Bool

    func body(content: Content) -> some View {
        // (One expression: an if would make the content a new view at the change, and lose what it holds.)
        content.environment(\.locale, (atOnce ? AppLanguage.spoken.changes : AppLanguage.spoken.settled) > 0 ? AppLanguage.locale : .current)
    }
}
