import ArgumentParser
import Foundation
import ZoneCore

struct LiveState: Codable {
    struct Session: Codable {
        let id, name: String
        let endsAt: Date
        let paused, protected: Bool
        let websites, apps, pathRules: Int
    }

    let sessions: [Session]
    let browserAccess: [String: String]
    let websiteBlockingReady, degraded: Bool
    let sessionId: String?

    static func fetch(_ request: SessionControl) throws -> LiveState {
        let data = try ControlClient.send(request, bundleID: LocalData.bundleID)
        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        decoder.dateDecodingStrategy = .iso8601
        do { return try decoder.decode(Self.self, from: data) }
        catch { throw CLIError("Unexpected reply from Fokus. Check status before retrying.") }
    }

    var summary: String {
        var lines = ["Website blocking · \(degraded ? "degraded" : websiteBlockingReady ? "ready" : "not connected")"]
        for key in browserAccess.keys.sorted() {
            lines.append("  \(key) · \(browserAccess[key]!)")
        }
        lines.append("\n\(sessions.count) active session\(sessions.count == 1 ? "" : "s")")
        for s in sessions {
            let flags = [s.protected ? "protected" : nil, s.paused ? "paused" : nil].compactMap { $0 }
            lines.append(([s.name] + flags + ["until " + localTime(s.endsAt)]).joined(separator: " · "))
            lines.append("  \(s.websites) domains, \(s.pathRules) paths, \(s.apps) apps")
            if s.id.hasPrefix("mcp-") { lines.append("  fokus stop \(s.id)") }
        }
        return lines.joined(separator: "\n")
    }
}

struct Status: ParsableCommand {
    static let configuration = CommandConfiguration(abstract: "Show live sessions and browser connections.")
    @OptionGroup var output: Output
    func run() throws {
        let state = try LiveState.fetch(.init(.status))
        try output.write(state, text: state.summary)
    }
}

struct Block: ParsableCommand {
    static let configuration = CommandConfiguration(abstract: "Start a temporary block for up to 25 domains, including subdomains.")
    @Argument(help: "Domain names separated by spaces.") var domains: [String]
    @Option(name: .shortAndLong, help: "Required length in minutes or hours, e.g. 25m, 90 or 2h (maximum 4h).")
    var duration: String
    @OptionGroup var output: Output

    static func minutes(_ duration: String) throws -> Int {
        let text = duration.lowercased()
        let multiplier = text.hasSuffix("h") ? 60 : 1
        let digits = text.hasSuffix("m") || text.hasSuffix("h") ? String(text.dropLast()) : text
        guard let value = Int(digits), (1...(240 / multiplier)).contains(value) else {
            throw ValidationError("Specify 1–240 minutes or 1–4 whole hours, e.g. --duration 45m.")
        }
        return value * multiplier
    }

    func request() throws -> SessionControl {
        guard (1...25).contains(domains.count) else { throw ValidationError("Supply 1–25 domains.") }
        let sites = try Set(domains.map(DomainRule.normalize)).sorted()
        return try SessionControl(.start, domains: sites, minutes: Self.minutes(duration))
    }

    func run() throws {
        let request = try request()
        let state = try LiveState.fetch(request)
        guard let id = state.sessionId, let session = state.sessions.first(where: { $0.id == id }) else {
            throw CLIError("Start not confirmed. Run fokus status before retrying.")
        }
        let sites = request.domains?.joined(separator: ", ") ?? ""
        let warning = state.degraded ? "\nBrowser access is degraded. Check fokus status." : ""
        try output.write(state, text: "Started \(sites) until \(localTime(session.endsAt)).\nStop with fokus stop \(id)\(warning)")
    }
}

struct Stop: ParsableCommand {
    static let configuration = CommandConfiguration(abstract: "End one temporary CLI or MCP block by its full ID.")
    @Argument(help: "ID printed by fokus block or fokus status.") var sessionId: String
    @OptionGroup var output: Output

    func validate() throws {
        guard sessionId.hasPrefix("mcp-"), UUID(uuidString: String(sessionId.dropFirst(4))) != nil else {
            throw ValidationError("Use a full temporary session ID from fokus status. Protected and scheduled sessions cannot be stopped here.")
        }
    }

    func run() throws {
        let state = try LiveState.fetch(.init(.stop, sessionID: sessionId))
        guard state.sessionId == sessionId, !state.sessions.contains(where: { $0.id == sessionId }) else {
            throw CLIError("Stop not confirmed. Run fokus status before retrying.")
        }
        try output.write(state, text: "Stopped \(sessionId). \(state.sessions.count) sessions remain.")
    }
}
