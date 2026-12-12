import Foundation

/// Only short, flexible domain sessions created by this interface are controllable.
public struct SessionControl: Codable, Sendable {
    public enum Action: String, Codable, Sendable { case status, start, stop }
    public let action: Action
    public let domains: [String]?
    public let minutes: Int?
    public let sessionID: String?
    public let issued: Date

    public init(_ action: Action, domains: [String]? = nil, minutes: Int? = nil, sessionID: String? = nil, issued: Date = Date()) {
        self.action = action
        self.domains = domains
        self.minutes = minutes
        self.sessionID = sessionID
        self.issued = issued
    }

    public enum Failure: String, LocalizedError {
        case invalid = "Use 1–25 domains and 1–240 whole minutes, or a running MCP session ID."
        case expired = "Request expired. Check live status before retrying."
        case unavailable = "Connect a browser in Fokus first."
        case limit = "At most four MCP sessions can run at once."
        public var errorDescription: String? { rawValue }
    }

    public func apply(to doc: inout ZoneDocument, at now: Date, ready: Bool) throws -> String? {
        guard abs(now.timeIntervalSince(issued)) < 5 else { throw Failure.expired }
        switch action {
        case .status: return nil
        case .start:
            guard let minutes, (1...240).contains(minutes), let domains, (1...25).contains(domains.count) else { throw Failure.invalid }
            guard ready else { throw Failure.unavailable }
            guard doc.sessions.filter({ $0.id.hasPrefix("mcp-") && $0.isActive(at: now) }).count < 4 else { throw Failure.limit }
            let normalized = try Set(domains.map(DomainRule.normalize)).sorted()
            let list = BlockList(name: "MCP · " + normalized[0], domains: normalized)
            var session = try SessionEngine.start(list: list, minutes: minutes, options: .init(), at: now)
            session.id = "mcp-" + session.id
            doc.sessions.append(session)
            return session.id
        case .stop:
            guard let sessionID, sessionID.hasPrefix("mcp-"),
                  let i = doc.sessions.firstIndex(where: { $0.id == sessionID }) else { throw Failure.invalid }
            try SessionEngine.stop(&doc.sessions[i], at: now)
            return sessionID
        }
    }
}
