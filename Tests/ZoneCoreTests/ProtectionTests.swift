import Foundation
import Testing
@testable import ZoneCore

struct ProtectionTests {
    let now = Date(timeIntervalSince1970: 1800000000)
    func fixture() -> ZoneDocument {
        var fixed = FocusSession(name: "Fixed", blockList: BlockList(domains: ["games.test"],
            apps: [BlockedApp(bundleID: "test.game", name: "Game")]), startsAt: now, endsAt: now.addingTimeInterval(5000))
        fixed.protection = Protection(blockedPaths: ["social.test/games*", "store.test/*/games*"])
        var delayed = FocusSession(name: "Delayed", blockList: BlockList(domains: ["social.test", "video.test"],
            exceptions: ["work.social.test"]), startsAt: now, endsAt: fixed.endsAt)
        delayed.protection = Protection(window: .init(waitMinutes: 10, openMinutes: 30), allowedPaths: ["social.test/login*"])
        return ZoneDocument(sessions: [fixed, delayed])
    }

    @Test func pathsAndExceptionsStayScoped() throws {
        var doc = fixture()
        let policy = BrowserPolicy()
        policy.update(doc, enabled: true)
        #expect(!policy.blocks("https://www.social.test/login.php?next=/", at: now))
        #expect(!policy.blocks("https://work.social.test/", at: now))
        #expect(policy.blocks("https://social.test/?next=/login", at: now))
        #expect(policy.blocks("https://store.test/us/games/top", at: now))
        #expect(!policy.blocks("https://store.test/us/news", at: now))
        #expect(!policy.blocks("https://otherstore.test/us/games", at: now))
        #expect(policy.blocks("https://social.test/login/../feed", at: now))
        try SessionEngine.unlock(&doc, domain: nil, minutes: 10, reason: "test", at: now)
        let rules = EffectiveRules(document: doc, at: now)
        #expect(rules.blocks(host: "social.test"))
        #expect(rules.blocks(host: "games.test"))
        #expect(rules.applicationIDs.contains("test.game"))
        #expect(throws: ZoneError.self) { try SessionEngine.pause(&doc.sessions[0], at: now) }
        #expect(throws: ZoneError.self) { try SessionEngine.stop(&doc.sessions[1], at: now) }
        #expect(throws: ZoneError.self) { try SessionEngine.requestWindow(&doc, id: doc.sessions[0].id, at: now) }
    }

    @Test func sharedWindowSurvivesRestartAndExpiresPrecisely() throws {
        var doc = fixture()
        let id = doc.sessions[1].id
        try SessionEngine.requestWindow(&doc, id: id, at: now)
        doc = try JSONDecoder().decode(ZoneDocument.self, from: JSONEncoder().encode(doc))
        func rules(_ t: Double) -> EffectiveRules { EffectiveRules(document: doc, at: now.addingTimeInterval(t)) }
        #expect(rules(599).blocks(host: "social.test"))
        #expect(!rules(600).blocks(host: "social.test"))
        #expect(!rules(2399).blocks(host: "video.test"))
        #expect(rules(700).blocks(host: "social.test", path: "/games/1"))
        #expect(rules(700).blocks(host: "games.test"))
        #expect(rules(2400).blocks(host: "video.test"))
        #expect(!rules(5000).blocks(host: "games.test"))
        SessionEngine.materialize(&doc, at: now.addingTimeInterval(720))
        #expect(doc.unlockEntries.count == 1)
        #expect(throws: ZoneError.self) { try SessionEngine.requestWindow(&doc, id: id, at: now.addingTimeInterval(750)) }
        try SessionEngine.startHard(&doc, list: BlockList(domains: ["other.test"]), minutes: 5, at: now.addingTimeInterval(800))
        #expect(rules(801).blocks(host: "social.test"))
    }
}
