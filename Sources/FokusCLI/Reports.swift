import ArgumentParser
import Foundation
import ZoneCore

/// Inclusive calendar days, using local midnight even on daylight saving transitions.
struct Days {
    let calendar: Calendar
    let start: Date
    let end: Date

    init(last: String? = nil, from: String? = nil, to: String? = nil,
         now: Date = Date(), zone: TimeZone = .current) throws {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = zone
        calendar = cal
        func parse(_ text: String) throws -> Date {
            let parser = DateFormatter()
            parser.locale = Locale(identifier: "en_US_POSIX")
            parser.calendar = cal
            parser.timeZone = zone
            parser.dateFormat = "yyyy-MM-dd"
            guard let date = parser.date(from: text), parser.string(from: date) == text else {
                throw ValidationError("Invalid date \(text). Use YYYY-MM-DD.")
            }
            return date
        }
        if last != nil && (from != nil || to != nil) {
            throw ValidationError("Use either --last or --from/--to.")
        }
        let until = try to.map(parse) ?? cal.startOfDay(for: now)
        end = until
        if let from {
            start = try parse(from)
        } else {
            let span = last ?? "1d"
            let value = span.hasSuffix("d") ? String(span.dropLast()) : span
            guard let count = Int(value), (1...366).contains(count),
                  let first = cal.date(byAdding: .day, value: 1 - count, to: until) else {
                throw ValidationError("Use a duration of 1–366 days, e.g. --last 7d.")
            }
            start = first
        }
        guard let diff = cal.dateComponents([.day], from: start, to: until).day, (0..<366).contains(diff) else {
            throw ValidationError("Use an ordered range of at most 366 days.")
        }
    }

    func label(_ date: Date) -> String {
        let c = calendar.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", c.year!, c.month!, c.day!)
    }
    var dates: [Date] {
        let count = calendar.dateComponents([.day], from: start, to: end).day!
        return (0...count).map { calendar.date(byAdding: .day, value: $0, to: start)! }
    }
}

private func duration(_ value: Double) -> String {
    let seconds = Int(value.rounded())
    if seconds < 60 { return "\(seconds)s" }
    let m = seconds / 60
    return m < 60 ? "\(m)m \(seconds % 60)s" : "\(m / 60)h \(m % 60)m"
}

struct Totals: Encodable {
    let activeSeconds, workSeconds, neutralSeconds, distractionSeconds: Double
    let focusPercent: Int?
    init(_ t: UsageTotals) {
        activeSeconds = t.total
        workSeconds = t.work
        neutralSeconds = t.neutral
        distractionSeconds = t.distraction
        focusPercent = t.work + t.distraction > 0 ? t.score : nil
    }
    var line: String {
        let score = focusPercent.map { " · \($0)% focus" } ?? ""
        return "\(duration(activeSeconds)) active · \(duration(workSeconds)) work · \(duration(neutralSeconds)) neutral · \(duration(distractionSeconds)) distraction\(score)"
    }
}

struct Activity: Encodable {
    struct Item: Encodable {
        let name, type, category: String
        let seconds: Double
    }
    struct Day: Encodable {
        let date: String
        let totals: Totals?
    }
    struct Hour: Encodable {
        let hour: Int
        let totals: Totals
    }
    let from, to: String
    let totals: Totals
    let days: [Day]
    let items: [Item]
    let hours: [Hour]?
    let recordedDays: Int

    init(data: LocalData, range: Days, limit: Int, hourly: Bool) throws {
        guard (1...1000).contains(limit) else { throw ValidationError("Use --limit 1–1000.") }
        let doc = try data.document()
        let config = try data.read("categories.json", as: CategoryConfig.self) ?? .defaults()
        let blocked = doc.blockLists.flatMap(\.domains)
        let classify = config.classifier(blocked: blocked), group = config.grouper(blocked: blocked)
        func summarize(_ values: [UsageDay]) -> UsageSummary {
            UsageSummary(days: values, classify: classify, group: group, titleRule: config.matcher)
        }
        var records: [UsageDay] = []
        days = try range.dates.map { date in
            let name = range.label(date)
            guard let file = try data.read("usage/\(name).json", as: UsageDay.self) else {
                return Day(date: name, totals: nil)
            }
            records.append(file)
            return Day(date: name, totals: Totals(summarize([file]).totals))
        }
        recordedDays = records.count
        let summary = summarize(records)
        from = range.label(range.start)
        to = range.label(range.end)
        totals = Totals(summary.totals)
        items = summary.items.sorted { a, b in
            if a.seconds != b.seconds { return a.seconds > b.seconds }
            if a.name != b.name { return a.name < b.name }
            return !a.isSite && b.isSite
        }.prefix(limit).map {
            Item(name: $0.name, type: $0.isSite ? "website" : "app", category: config.path($0.groupID), seconds: $0.seconds)
        }
        hours = hourly ? summary.byHour.enumerated().compactMap { i, t in
            t.total > 0 ? Hour(hour: i, totals: Totals(t)) : nil
        } : nil
    }

    var summary: String {
        let span = from == to ? from : "\(from) – \(to)"
        guard recordedDays > 0 else { return "\(span) · No recorded usage." }
        var lines = ["\(span) · \(recordedDays)/\(days.count) days recorded", totals.line]
        if days.count > 1 {
            lines += days.compactMap { d in d.totals.map { "\(d.date)  \(duration($0.activeSeconds)) active" } }
        }
        if !items.isEmpty { lines.append("\nApps and websites") }
        lines += items.map { "\(duration($0.seconds).padding(toLength: 10, withPad: " ", startingAt: 0))\($0.name) · \($0.category)" }
        if let hours {
            lines.append("\nBy hour of day")
            lines += hours.map { String(format: "%02d:00  ", $0.hour) + $0.totals.line }
        }
        return lines.joined(separator: "\n")
    }
}

struct Usage: ParsableCommand {
    static let configuration = CommandConfiguration(abstract: "Summarize apps and sites over local calendar days. Defaults to today.")
    @Option(help: "Include today and preceding days, e.g. 7d.") var last: String?
    @Option(help: "First day, YYYY-MM-DD.") var from: String?
    @Option(help: "Last day, YYYY-MM-DD. Defaults to today.") var to: String?
    @Option(help: "Maximum top apps and sites.") var limit = 10
    @Flag(help: "Include time by hour of day.") var hourly = false
    @OptionGroup var output: Output
    func run() throws {
        let range = try Days(last: last, from: from, to: to)
        let activity = try Activity(data: .current, range: range, limit: limit, hourly: hourly)
        try output.write(activity, text: activity.summary)
    }
}

struct Today: ParsableCommand {
    static let configuration = CommandConfiguration(abstract: "Show today's usage and hourly breakdown.")
    @OptionGroup var output: Output
    func run() throws {
        let activity = try Activity(data: .current, range: Days(), limit: 10, hourly: true)
        try output.write(activity, text: activity.summary)
    }
}

struct Report: ParsableCommand {
    static let configuration = CommandConfiguration(abstract: "Show weekly usage, including the same weekdays a week earlier.")
    @Flag(help: "Show the week starting Monday (default).") var weekly = false
    @Option(help: "Number of weeks back. Zero means the current partial week.") var weeksBack = 0
    @OptionGroup var output: Output

    struct Comparison: Encodable {
        let current, previous: Activity
        var summary: String {
            current.summary + "\n\nPrevious period · \(previous.from) – \(previous.to)\n" +
                (previous.recordedDays == 0 ? "No recorded usage." :
                    "\(previous.recordedDays)/\(previous.days.count) days recorded · \(previous.totals.line)")
        }
    }

    func comparison(data: LocalData, now: Date) throws -> Comparison {
        guard (0...520).contains(weeksBack) else { throw ValidationError("Use --weeks-back 0–520.") }
        var cal = Calendar(identifier: .gregorian)
        cal.firstWeekday = 2
        let monday = cal.dateInterval(of: .weekOfYear, for: now)!.start
        let count = weeksBack == 0 ? cal.dateComponents([.day], from: monday, to: now).day! + 1 : 7
        func period(_ back: Int) throws -> Activity {
            let end = cal.date(byAdding: .day, value: count - 1 - 7 * back, to: monday)!
            return try Activity(data: data, range: Days(last: "\(count)d", now: end), limit: 10, hourly: false)
        }
        return try Comparison(current: period(weeksBack), previous: period(weeksBack + 1))
    }

    func run() throws {
        let report = try comparison(data: .current, now: Date())
        try output.write(report, text: report.summary)
    }
}

struct Unlocks: ParsableCommand {
    static let configuration = CommandConfiguration(abstract: "Inspect recorded unlocks and blocked attempts over the last 1–30 days.")
    @Option(help: "Calendar days, including today.") var last = "7d"
    @OptionGroup var output: Output
    struct History: Encodable {
        let entries: [UnlockEntry]
        let blockedAttempts: [String: [String: Int]]
        var summary: String {
            let count = blockedAttempts.values.reduce(0) { $0 + $1.values.reduce(0, +) }
            var lines = ["\(entries.count) unlocks · \(count) blocked attempts"]
            lines += entries.map { "\(localTime($0.date)) · \($0.target ?? "Everything") · \($0.minutes)m" }
            for day in blockedAttempts.keys.sorted() {
                let sites = blockedAttempts[day]!.sorted { $0.key < $1.key }
                lines.append(day + "  " + sites.map { "\($0.key) ×\($0.value)" }.joined(separator: ", "))
            }
            return lines.joined(separator: "\n")
        }
    }
    func run() throws {
        let range = try Days(last: last)
        guard range.dates.count <= 30 else { throw ValidationError("Unlock history covers at most 30 days.") }
        let entries = try LocalData.current.document().unlockEntries.filter { $0.date >= range.start && $0.date <= Date() }
        let attempts = LocalData.environment["FOKUS_DATA_DIR"] == nil
            ? UserDefaults(suiteName: LocalData.bundleID)?.dictionary(forKey: "blockedAttempts") as? [String: [String: Int]] : nil
        let history = History(entries: entries, blockedAttempts: (attempts ?? [:]).filter {
            $0.key >= range.label(range.start) && $0.key <= range.label(range.end)
        })
        try output.write(history, text: history.summary)
    }
}
