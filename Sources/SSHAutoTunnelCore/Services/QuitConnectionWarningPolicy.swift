import Foundation

/// A running process held by a tunnel or hop manager that will be stopped on quit.
public struct QuitConnectionWarning: Equatable, Sendable {
    public let profileName: String
    public let pid: Int32
    public var hopEndpoint: HopEndpointKey?
    public var interactiveSessionCount = 0

    public var displayLine: String {
        let connection = hopEndpoint.map { "Hop via \($0.destination)" } ?? "Tunnel"
        var line = "\(profileName): \(connection) (pid \(pid))"
        if interactiveSessionCount > 0 {
            line += interactiveSessionCount == 1
                ? " — 1 interactive SSH session"
                : " — \(interactiveSessionCount) interactive SSH sessions"
        }
        return line
    }
}

public enum QuitConnectionWarningPolicy {
    public static func warnings(
        connections: [QuitConnectionWarning],
        activeSessionCount: (HopEndpointKey, Int32) -> Int
    ) -> [QuitConnectionWarning] {
        connections.map { connection in
            var warning = connection
            if let endpoint = connection.hopEndpoint {
                warning.interactiveSessionCount = activeSessionCount(endpoint, connection.pid)
            }
            return warning
        }.sorted { ($0.profileName, $0.pid) < ($1.profileName, $1.pid) }
    }
}
