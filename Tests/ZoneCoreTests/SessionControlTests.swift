import Foundation
import Testing
@testable import ZoneCore

struct SessionControlTests {
    @Test func startAndStopOnlyOwnSession() throws {
        let now = Date()
        let base = FocusSession(name: "Existing", blockList: BlockList(domains: ["other.test"]),
                                startsAt: now, endsAt: now.addingTimeInterval(3600))
        var doc = ZoneDocument(sessions: [base])
        let start = SessionControl(.start, domains: ["www.EXAMPLE.com", "example.com"], minutes: 20, issued: now)
        let id = try #require(start.apply(to: &doc, at: now, ready: true))
        #expect(doc.sessions.last?.blockList.domains == ["example.com"])
        #expect(doc.sessions.last?.endsAt == now.addingTimeInterval(1200))
        let stopBase = SessionControl(.stop, sessionID: base.id, issued: now)
        #expect(throws: SessionControl.Failure.invalid) { try stopBase.apply(to: &doc, at: now, ready: true) }
        let stop = SessionControl(.stop, sessionID: id, issued: now)
        #expect(try stop.apply(to: &doc, at: now, ready: false) == id)
        #expect(SessionEngine.activeSessions(in: doc, at: now) == [base])
    }

    @Test func refuseInvalidOrLateRequests() {
        let now = Date()
        var doc = ZoneDocument()
        let start = SessionControl(.start, domains: ["example.org"], minutes: 1, issued: now)
        #expect(throws: SessionControl.Failure.unavailable) { try start.apply(to: &doc, at: now, ready: false) }
        #expect(throws: SessionControl.Failure.expired) { try start.apply(to: &doc, at: now.addingTimeInterval(7), ready: true) }
        for request in [SessionControl(.start, domains: ["example.org"], minutes: 241),
                        SessionControl(.start, domains: ["example.org/page"], minutes: 15),
                        SessionControl(.start, domains: ["*"], minutes: 15)] {
            #expect(throws: (any Error).self) { try request.apply(to: &doc, at: now, ready: true) }
        }
        #expect(doc.sessions.isEmpty)
    }
}
