import Foundation

/// Local, one-shot request to the app. Never retry a timed-out write automatically.
public enum ControlClient {
    public struct Failure: LocalizedError {
        public let message: String
        public var errorDescription: String? { message }
    }

    public static func send(_ request: SessionControl, bundleID: String) throws -> Data {
        guard ProcessInfo.processInfo.environment["FOKUS_DATA_DIR"] == nil else {
            throw Failure(message: "Live commands are disabled when FOKUS_DATA_DIR is set.")
        }
        guard let port = CFMessagePortCreateRemote(nil, (bundleID + ".session-control") as CFString) else {
            throw Failure(message: "Cannot reach \(bundleID). Open Fokus with local session control enabled and check FOKUS_BUNDLE_ID.")
        }
        let data = try JSONEncoder().encode(request)
        var reply: Unmanaged<CFData>?
        let code = CFMessagePortSendRequest(port, 1, data as CFData, 1, 4, CFRunLoopMode.defaultMode.rawValue, &reply)
        guard code == 0, let reply else {
            throw Failure(message: "No confirmation from Fokus. Check live status before retrying.")
        }
        let result = reply.takeRetainedValue() as Data
        struct Rejection: Decodable { let error: String }
        if let rejection = try? JSONDecoder().decode(Rejection.self, from: result) {
            throw Failure(message: rejection.error)
        }
        return result
    }
}
