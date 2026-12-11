import Foundation

/// Dates written in a note's text: 「12月10日」, 「12/10」, 「2026-12-10」, 「2026年12月10日」, 「2026/12/10」. Each is a
/// day in the planner (shown underlined; a click shows that day's items). A date written without a year is the
/// one nearest to today (「12/10」 written in December is this December, 「1/3」 written then is next January).
enum NoteDates {
    struct Found: Equatable, Sendable {
        /// Where the date is, in UTF-16 units (NSString ranges, as the editor uses).
        var range: NSRange
        var day: PlanDate
    }

    // Not inside a number, a word, a path or an address ("1.2/3", "v12/10", "/12/10", "a-12/10"); "\w" would also
    // stop at Chinese, which sits right next to dates ("是12月10日").
    private static let before = #"(?<![0-9A-Za-z/\.\-:_])"#
    private static let after = #"(?![0-9A-Za-z/_%]|\.[0-9])"#

    /// Tried in order; a later pattern never takes text an earlier one found.
    private static let patterns: [(regex: NSRegularExpression, year: Int?, month: Int, day: Int)] = [
        (before + #"(\d{4})年(\d{1,2})月(\d{1,2})[日号]"#, 1, 2, 3),
        (before + #"(\d{4})-(\d{1,2})-(\d{1,2})"# + after, 1, 2, 3),
        (before + #"(\d{4})/(\d{1,2})/(\d{1,2})"# + after, 1, 2, 3),
        (#"(?<![0-9年])(\d{1,2})月(\d{1,2})[日号]"#, nil, 1, 2),
        (before + #"(\d{1,2})/(\d{1,2})"# + after, nil, 1, 2),
    ].compactMap { pattern, year, month, day in
        (try? NSRegularExpression(pattern: pattern)).map { ($0, year, month, day) }
    }

    static func find(in text: String, today: PlanDate) -> [Found] {
        let string = text as NSString
        let whole = NSRange(location: 0, length: string.length)
        var found: [Found] = []
        for pattern in patterns {
            for match in pattern.regex.matches(in: text, range: whole) {
                guard !found.contains(where: { NSIntersectionRange($0.range, match.range).length > 0 }) else { continue }
                func number(_ group: Int) -> Int? { Int(string.substring(with: match.range(at: group))) }
                guard let month = number(pattern.month), let day = number(pattern.day) else { continue }
                let year = pattern.year.flatMap(number) ?? nearestYear(month: month, day: day, today: today)
                guard let year, isValid(year: year, month: month, day: day) else { continue }
                found.append(Found(range: match.range, day: PlanDate(year: year, month: month, day: day)))
            }
        }
        return found.sorted { $0.range.location < $1.range.location }
    }

    /// The year that puts month/day nearest to today (last year, this year or next).
    static func nearestYear(month: Int, day: Int, today: PlanDate) -> Int? {
        guard (1...12).contains(month), (1...31).contains(day) else { return nil }
        let base = today.year
        let todayNumber = serial(base, today.month, today.day ?? 1)
        return [base, base - 1, base + 1]
            .filter { isValid(year: $0, month: month, day: day) }
            .min { abs(serial($0, month, day) - todayNumber) < abs(serial($1, month, day) - todayNumber) }
    }

    static func isValid(year: Int, month: Int, day: Int) -> Bool {
        guard (1...9999).contains(year), (1...12).contains(month), day >= 1 else { return false }
        return day <= daysIn(year: year, month: month)
    }

    private static func daysIn(year: Int, month: Int) -> Int {
        switch month {
        case 2: return (year % 4 == 0 && year % 100 != 0) || year % 400 == 0 ? 29 : 28
        case 4, 6, 9, 11: return 30
        default: return 31
        }
    }

    /// Days since a fixed point (for comparing distances; exact within the years compared).
    private static func serial(_ year: Int, _ month: Int, _ day: Int) -> Int {
        var total = year * 366
        for m in 1..<month { total += daysIn(year: year, month: m) }
        return total + day
    }
}

/// Searching the planner: items on days, and important dates (by their next day).
enum PlannerSearch {
    struct Item: Sendable {
        var day: PlanDate
        var title: String
        init(day: PlanDate, title: String) { self.day = day; self.title = title }
    }

    struct Dated: Sendable {
        var title: String
        var rule: ImportantDateRule
        init(title: String, rule: ImportantDateRule) { self.title = title; self.rule = rule }
    }

    struct Hit: Equatable, Sendable {
        enum Kind: Sendable { case item, date, day }
        var kind: Kind
        var day: PlanDate
        var title: String
    }

    /// Items whose words match, nearest to today first (today and the days ahead before the same distance back).
    static func items(_ query: String, in items: [Item], today: PlanDate) -> [Hit] {
        let wanted = query.trimmingCharacters(in: .whitespaces)
        guard !wanted.isEmpty else { return [] }
        let origin = ordinal(today)
        return items
            .filter { $0.title.localizedCaseInsensitiveContains(wanted) }
            .map { Hit(kind: .item, day: $0.day.dayOnly, title: $0.title) }
            .sorted { a, b in
                let da = ordinal(a.day) - origin, db = ordinal(b.day) - origin
                if abs(da) != abs(db) { return abs(da) < abs(db) }
                return da > db
            }
    }

    /// Important dates whose names match, each on its next day from today (within a year and a bit).
    static func dates(_ query: String, in dates: [Dated], today: PlanDate, calendar: Calendar) -> [Hit] {
        let wanted = query.trimmingCharacters(in: .whitespaces)
        guard !wanted.isEmpty, let start = today.dayOnly.date(in: calendar) else { return [] }
        return dates.filter { $0.title.localizedCaseInsensitiveContains(wanted) }.compactMap { dated in
            for offset in 0..<400 {
                guard let date = calendar.date(byAdding: .day, value: offset, to: start) else { break }
                let day = PlanDate.from(date, calendar: calendar)
                if dated.rule.matches(day, calendar: calendar) { return Hit(kind: .date, day: day, title: dated.title) }
            }
            return nil
        }
        .sorted { $0.day < $1.day }
    }

    /// A date typed as the search ("12/10", "12月10日"): that day.
    static func day(_ query: String, today: PlanDate) -> Hit? {
        let wanted = query.trimmingCharacters(in: .whitespaces)
        guard let found = NoteDates.find(in: wanted, today: today).first,
              found.range.location == 0, found.range.length == (wanted as NSString).length else { return nil }
        return Hit(kind: .day, day: found.day, title: "")
    }

    private static func ordinal(_ day: PlanDate) -> Int {
        var components = DateComponents()
        components.year = day.year; components.month = day.month; components.day = day.day ?? 1; components.hour = 12
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC") ?? .current
        guard let date = calendar.date(from: components) else { return 0 }
        return Int(date.timeIntervalSinceReferenceDate / 86_400)
    }
}
