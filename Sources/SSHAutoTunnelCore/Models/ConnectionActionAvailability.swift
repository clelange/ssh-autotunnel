public struct ConnectionActionAvailability: Equatable, Sendable {
    public enum PrimaryAction: Equatable, Sendable {
        case connect, disconnect, cancel, stopping
    }

    public let primaryAction: PrimaryAction
    private let allowsLaunch: Bool

    public init(health: TunnelHealth, allowsLaunch: Bool, hasPendingStart: Bool = false) {
        self.allowsLaunch = allowsLaunch
        // A start waiting for a hop or network can outlive a reported stop.
        primaryAction = switch hasPendingStart ? .connecting : health {
        case .stopped, .failed: .connect
        case .connecting, .reconnecting: .cancel
        case .healthy, .degraded, .unhealthy: .disconnect
        case .stopping: .stopping
        }
    }

    public var canConnect: Bool { primaryAction == .connect && allowsLaunch }
    public var canDisconnect: Bool { primaryAction == .disconnect || primaryAction == .cancel }
    public var canReconnect: Bool { primaryAction == .disconnect && allowsLaunch }
    public var canToggle: Bool { canConnect || canDisconnect }
}
