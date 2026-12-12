import Foundation
import ZoneCore

/// Main run loop serializes commands with UI changes. The app is the only sessions.json writer.
@MainActor
final class SessionControlPort {
    private var port: CFMessagePort?
    private let handle: (SessionControl) throws -> [String: Any]

    init(handle: @escaping (SessionControl) throws -> [String: Any]) {
        self.handle = handle
        guard let id = Bundle.main.bundleIdentifier else { return }
        var context = CFMessagePortContext(version: 0, info: Unmanaged.passUnretained(self).toOpaque(),
                                           retain: nil, release: nil, copyDescription: nil)
        port = CFMessagePortCreateLocal(nil, (id + ".session-control") as CFString, { _, _, data, info in
            guard let info, let data else { return nil }
            let server = Unmanaged<SessionControlPort>.fromOpaque(info).takeUnretainedValue()
            let input = data as Data
            guard let result = MainActor.assumeIsolated({ server.reply(input) }) else { return nil }
            return .passRetained(result as CFData)
        }, &context, nil)
        if let port, let source = CFMessagePortCreateRunLoopSource(nil, port, 0) {
            CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
        }
    }

    private func reply(_ data: Data) -> Data? {
        let response: [String: Any]
        do {
            guard data.count <= 16384 else { throw SessionControl.Failure.invalid }
            response = try handle(JSONDecoder().decode(SessionControl.self, from: data))
        } catch { response = ["error": error.localizedDescription] }
        return try? JSONSerialization.data(withJSONObject: response)
    }

    isolated deinit { if let port { CFMessagePortInvalidate(port) } }
}
