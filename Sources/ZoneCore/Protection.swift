import Foundation

/// A fixed session ignores ordinary unlocks. An optional delayed break affects only this session.
public struct Protection: Codable, Equatable, Sendable {
    public struct Window: Codable, Equatable, Sendable {
        public var waitMinutes: Int
        public var openMinutes: Int
        public init(waitMinutes: Int, openMinutes: Int) {
            self.waitMinutes = waitMinutes
            self.openMinutes = openMinutes
        }
    }
    public var window: Window?
    public var readyAt: Date?
    public var blockedPaths: [String]
    public var allowedPaths: [String]

    public init(window: Window? = nil, blockedPaths: [String] = [], allowedPaths: [String] = []) {
        self.window = window
        self.blockedPaths = blockedPaths
        self.allowedPaths = allowedPaths
    }

    /// Rules use host/path, a single segment wildcard and an optional trailing prefix wildcard.
    /// Never match a path inside the query or fragment of a different page.
    static func matches(_ rule: String, host: String, path: String) -> Bool {
        guard let slash = rule.firstIndex(of: "/"),
              DomainRule.matches(host: host, domain: String(rule[..<slash])) else { return false }
        let pattern = rule[slash...].lowercased()
        let parts = pattern.split(separator: "/", omittingEmptySubsequences: false)
        let target = path.lowercased().split(separator: "/", omittingEmptySubsequences: false)
        for (index, part) in parts.enumerated() {
            guard index < target.count else { return false }
            if index == parts.count - 1 && part.hasSuffix("*") {
                return target[index].hasPrefix(part.dropLast())
            }
            if part == "*" && !target[index].isEmpty { continue }
            if part != target[index] { return false }
        }
        return target.count == parts.count
    }
}

extension SessionEngine {
    public static func requestWindow(_ document: inout ZoneDocument, id: String, at now: Date) throws {
        guard !isHard(document, at: now) else { throw ZoneError.hardModeActive }
        guard let i = document.sessions.firstIndex(where: { $0.id == id && $0.isActive(at: now) }),
              let window = document.sessions[i].protection?.window, window.waitMinutes > 0, window.openMinutes > 0,
              document.sessions[i].protection?.readyAt == nil,
              !document.sessions[i].isPaused(at: now) else { throw ZoneError.invalidUnlock }
        document.sessions[i].protection?.readyAt = now.addingTimeInterval(Double(window.waitMinutes) * 60)
    }

    static func advanceWindows(_ document: inout ZoneDocument, at now: Date) {
        let hard = isHard(document, at: now)
        for i in document.sessions.indices {
            let session = document.sessions[i]
            guard let window = session.protection?.window else { continue }
            if hard {
                document.sessions[i].pausedUntil = nil
                document.sessions[i].protection?.readyAt = nil
            } else if let start = session.protection?.readyAt, start <= now {
                document.sessions[i].protection?.readyAt = nil
                let end = min(session.endsAt, start.addingTimeInterval(Double(window.openMinutes) * 60))
                guard end > now else { continue }
                document.sessions[i].pausedUntil = end
                document.unlockEntries.append(UnlockEntry(date: start, target: session.name, reason: "Delayed break", minutes: window.openMinutes))
            }
        }
    }
}
