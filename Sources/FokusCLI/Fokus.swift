import ArgumentParser
import Foundation
import ZoneCore

@main
struct Fokus: ParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "fokus",
        abstract: "Inspect Mac activity and manage local focus sessions.",
        discussion: """
        fokus status
        fokus usage --last 7d --limit 10
        fokus report --weekly
        fokus block example.org --duration 25m
        fokus stop <session-id>

        Use --json on any command for scripts. Live commands require the Fokus app.
        """,
        version: "0.1.0",
        subcommands: [Status.self, Block.self, Stop.self, Check.self, Lists.self, Schedule.self,
                      Usage.self, Today.self, Report.self, Unlocks.self])
}

struct Output: ParsableArguments {
    @Flag(help: "Print JSON instead of the terminal view.") var json = false

    func write<T: Encodable>(_ value: T, text: @autoclosure () -> String) throws {
        if json {
            let encoder = JSONEncoder()
            encoder.keyEncodingStrategy = .convertToSnakeCase
            encoder.dateEncodingStrategy = .iso8601
            encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
            print(String(decoding: try encoder.encode(value), as: UTF8.self))
        } else {
            print(text())
        }
    }
}

struct LocalData {
    let directory: URL
    static let environment = ProcessInfo.processInfo.environment
    static let bundleID = environment["FOKUS_BUNDLE_ID"]
        ?? Bundle(path: "/Applications/Fokus.app")?.bundleIdentifier ?? "local.fokus.app"
    static let current = LocalData(directory: environment["FOKUS_DATA_DIR"].map { URL(fileURLWithPath: $0) }
        ?? FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("Fokus"))

    func document() throws -> ZoneDocument {
        let url = directory.appendingPathComponent("sessions.json")
        guard FileManager.default.fileExists(atPath: url.path) else {
            throw CLIError("No sessions file in \(directory.path). Open Fokus first or check FOKUS_DATA_DIR.")
        }
        return try DocumentStore(url: url).load()
    }

    func read<T: Decodable>(_ path: String, as type: T.Type) throws -> T? {
        let url = directory.appendingPathComponent(path)
        do { return try JSONDecoder().decode(type, from: Data(contentsOf: url)) }
        catch CocoaError.fileReadNoSuchFile { return nil }
        catch { throw CLIError("Cannot read \(url.path): \(error.localizedDescription)") }
    }
}

struct CLIError: LocalizedError {
    let errorDescription: String?
    init(_ message: String) { errorDescription = message }
}

func localTime(_ date: Date) -> String {
    date.formatted(date: .abbreviated, time: .shortened)
}
