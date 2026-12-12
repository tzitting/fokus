import Foundation
import Testing
import ZoneCore
@testable import FokusCLI

struct CommandTests {
    @Test func blockParsesNormalizesAndDeduplicates() throws {
        let command = try Block.parse(["www.EXAMPLE.org", "example.org", "other.test", "--duration", "2h", "--json"])
        let request = try command.request()
        #expect(command.output.json)
        #expect(request.domains == ["example.org", "other.test"])
        #expect(request.minutes == 120)
        #expect(try Block.minutes("1") == 1)
        #expect(try Block.minutes("240m") == 240)
        #expect(throws: (any Error).self) { try Block.parse(["example.org/news", "-d", "2m"]).request() }
        #expect(throws: (any Error).self) { try Block.parse(["example.org"]) }
    }

    @Test(arguments: ["0", "5h", "241m", "1d", "-1", "2.5h", "9223372036854775807h"])
    func invalidDuration(_ duration: String) {
        #expect(throws: (any Error).self) { try Block.minutes(duration) }
    }

    @Test func stopRequiresFullControlID() throws {
        let id = UUID().uuidString
        #expect(try Stop.parse(["mcp-" + id]).sessionId == "mcp-" + id)
        for invalid in [id, "mcp-", "all", "mcp-1234"] {
            #expect(throws: (any Error).self) { try Stop.parse([invalid]) }
        }
    }

    @Test func calendarDaysIncludeDSTBoundaries() throws {
        let range = try Days(from: "2026-03-07", to: "2026-03-09", zone: TimeZone(identifier: "America/Denver")!)
        #expect(range.dates.map(range.label) == ["2026-03-07", "2026-03-08", "2026-03-09"])
        #expect(range.end.timeIntervalSince(range.start) == 47 * 3600)
        #expect(throws: (any Error).self) { try Days(last: "7d", from: "2026-01-01") }
        #expect(throws: (any Error).self) { try Days(from: "2026-02-30") }
        #expect(throws: (any Error).self) { try Days(from: "2026-12-02", to: "2026-12-01") }
        #expect(throws: (any Error).self) { try Days(last: "367d") }
    }

    @Test func usageAndWeeksDistinguishGapsFromZero() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let data = LocalData(directory: directory)
        let doc = ZoneDocument(blockLists: [BlockList(domains: ["other.test"])])
        try DocumentStore(url: directory.appendingPathComponent("sessions.json")).save(doc)
        let store = UsageStore(directory: directory.appendingPathComponent("usage"))
        let range = try Days(from: "2026-12-07", to: "2026-12-09")
        try store.save(UsageDay(hours: ["9": ["s:other.test": 55, "a:Example": 12]]), for: range.start)
        try store.save(UsageDay(), for: range.end)
        let result = try Activity(data: data, range: range, limit: 1, hourly: true)
        #expect(result.recordedDays == 2)
        #expect(result.days[1].totals == nil)
        #expect(result.days[2].totals?.activeSeconds == 0)
        #expect(result.items.map(\.name) == ["other.test"])
        #expect(result.totals.activeSeconds == 67)
        #expect(result.hours?.first?.totals.distractionSeconds == 55)
        let weekly = try Report.parse(["--weekly"]).comparison(data: data, now: range.end)
        #expect(weekly.current.from == "2026-12-07")
        #expect(weekly.previous.to == "2026-12-02")
        #expect(weekly.previous.recordedDays == 0)
        #expect(try Report.parse(["--weeks-back", "1"]).comparison(data: data, now: range.end).current.to == "2026-12-06")
        try Data("invalid".utf8).write(to: store.directory.appendingPathComponent("2026-12-08.json"))
        #expect(throws: (any Error).self) { try Activity(data: data, range: range, limit: 10, hourly: true) }
    }

    @Test func checkReportsOnlyMatchingSessionsWithoutOpeningSites() throws {
        let now = Date()
        var session = FocusSession(name: "Test", blockList: BlockList(domains: ["example.org"]),
                                   startsAt: now, endsAt: now.addingTimeInterval(60))
        session.protection = Protection(allowedPaths: ["example.org/work*"])
        let doc = ZoneDocument(sessions: [session])
        let blocked = try Check.parse(["example.org/"]).evaluate(doc, now: now)
        #expect(blocked.matchingSessions == ["Test"])
        let allowed = try Check.parse(["https://example.org/work"]).evaluate(doc, now: now)
        #expect(!allowed.blocked)
        #expect(throws: (any Error).self) { try Check.parse(["file:///tmp/example"]).evaluate(doc, now: now) }
    }
}
