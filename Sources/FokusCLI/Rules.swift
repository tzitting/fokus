import ArgumentParser
import Foundation
import ZoneCore

struct Check: ParsableCommand {
    static let configuration = CommandConfiguration(abstract: "Evaluate a domain or URL against saved rules without visiting it.")
    @Argument var address: String
    @OptionGroup var output: Output

    struct Result: Encodable {
        let host: String
        let blocked: Bool
        let matchingSessions: [String]
    }

    func evaluate(_ doc: ZoneDocument, now: Date) throws -> Result {
        let input = address.contains("://") ? address : "https://" + address
        guard let url = URL(string: input), let host = url.host, !host.isEmpty,
              url.user == nil, url.password == nil, ["http", "https"].contains(url.scheme?.lowercased()) else {
            throw ValidationError("Provide a domain or an HTTP(S) address without credentials.")
        }
        let matches = SessionEngine.activeSessions(in: doc, at: now).filter { session in
            var single = doc
            single.schedules = []
            single.sessions = [session]
            return EffectiveRules(document: single, at: now).blocks(host: host, path: url.standardized.path)
        }
        return Result(host: host, blocked: !matches.isEmpty, matchingSessions: matches.map(\.name))
    }

    func run() throws {
        let result = try evaluate(LocalData.current.document(), now: Date())
        let detail = result.blocked ? "blocked by " + result.matchingSessions.joined(separator: ", ") : "allowed"
        try output.write(result, text: "\(result.host) · \(detail) (saved policy)")
    }
}

struct Lists: ParsableCommand {
    static let configuration = CommandConfiguration(abstract: "Show saved block lists and active session rules.")
    @Flag(help: "Include individual rules in the terminal view.") var details = false
    @OptionGroup var output: Output

    struct Entry: Encodable {
        let source: String
        let list: BlockList
        let protection: Protection?
        let pausedUntil: Date?
        func summary(details: Bool) -> String {
            let paths = protection?.blockedPaths ?? []
            let exceptions = list.exceptions + (protection?.allowedPaths ?? [])
            let domains = list.blocksEverything ? "all websites" : "\(list.domains.count) domains"
            var lines = ["\(source) · \(list.name) · \(domains), \(paths.count) paths, \(list.apps.count) apps, \(exceptions.count) exceptions"]
            if let window = protection?.window {
                lines.append("  \(window.waitMinutes)m wait → \(window.openMinutes)m access")
            }
            if let ready = protection?.readyAt { lines.append("  Waiting until \(localTime(ready))") }
            if let until = pausedUntil { lines.append("  Paused until \(localTime(until))") }
            if details {
                lines += (list.domains + paths + list.apps.map(\.name)).map { "  block  " + $0 }
                lines += exceptions.map { "  allow  " + $0 }
            }
            return lines.joined(separator: "\n")
        }
    }

    func run() throws {
        let doc = try LocalData.current.document()
        let now = Date()
        let rows = doc.blockLists.map { Entry(source: "saved", list: $0, protection: nil, pausedUntil: nil) }
            + SessionEngine.activeSessions(in: doc, at: now).map {
                Entry(source: $0.protection == nil ? "session" : "protected", list: $0.blockList,
                      protection: $0.protection, pausedUntil: $0.isPaused(at: now) ? $0.pausedUntil : nil)
            }
        try output.write(rows, text: rows.isEmpty ? "No lists." : rows.map { $0.summary(details: details) }.joined(separator: "\n"))
    }
}

struct Schedule: ParsableCommand {
    static let configuration = CommandConfiguration(abstract: "Inspect scheduled focus sessions.", subcommands: [List.self])
    struct List: ParsableCommand {
        static let configuration = CommandConfiguration(abstract: "List recurring and one-time schedules.")
        @OptionGroup var output: Output
        struct Row: Encodable {
            let schedule: FocusSchedule
            let listName: String
            var summary: String {
                let s = schedule
                let state = s.isEnabled ? "on" : "off"
                let prefix = "\(s.name) · \(state) · \(listName) · "
                if s.kind == .once { return prefix + localTime(s.onceStart) + " – " + localTime(s.onceEnd) }
                let names = Calendar.current.shortWeekdaySymbols
                let days = s.weekdays.sorted().map { (1...7).contains($0) ? names[$0 - 1] : "?" }.joined(separator: " ")
                func clock(_ minutes: Int) -> String { String(format: "%02d:%02d", minutes / 60, minutes % 60) }
                return prefix + "\(days) \(clock(s.startMinute))–\(clock(s.endMinute))"
            }
        }

        func run() throws {
            let doc = try LocalData.current.document()
            let rows = doc.schedules.map { s in
                Row(schedule: s, listName: doc.blockLists.first { $0.id == s.blockListID }?.name ?? "missing list")
            }
            try output.write(rows, text: rows.isEmpty ? "No schedules. Run fokus status for active sessions." : rows.map(\.summary).joined(separator: "\n"))
        }
    }
}
