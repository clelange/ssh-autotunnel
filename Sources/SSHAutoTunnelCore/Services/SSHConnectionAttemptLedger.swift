import Foundation

enum SSHConnectionLaunchOrigin {
    case userInitiated
    case automatic
}

struct SSHAutomaticAttemptLimitError: LocalizedError {
    var endpoint: SSHConnectionEndpoint

    var errorDescription: String? {
        "Automatic reconnect stopped: \(TunnelLifecyclePolicy.endpointAttemptLimit) SSH connection attempts to \(endpoint.displayName) occurred within 10 minutes. No more automatic attempts will be made."
    }
}

public struct SSHConnectionEndpoint: Hashable, Sendable {
    public var host: String
    public var port: Int

    public init(host: String, port: Int) {
        self.host = host.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        self.port = port
    }

    public init(profile: TunnelProfile) {
        self.init(host: profile.host, port: profile.sshPort)
    }

    public init(hopEndpoint: HopEndpointKey) {
        self.init(host: hopEndpoint.host, port: hopEndpoint.port)
    }

    public var displayName: String {
        "\(host):\(port)"
    }
}

public final class SSHConnectionAttemptLedger: @unchecked Sendable {
    public struct Reservation: Hashable, Sendable {
        fileprivate var id: UUID
        fileprivate var endpoint: SSHConnectionEndpoint
    }

    private struct Entry {
        var id: UUID
        var date: Date
    }

    private let limit: Int
    private let window: TimeInterval
    private let lock = NSLock()
    private enum Destination: Hashable {
        case endpoint(SSHConnectionEndpoint)
        case openSSHHost(InteractiveSSHHost)
    }
    private var entries: [Destination: [Entry]] = [:]

    public init(
        limit: Int = TunnelLifecyclePolicy.endpointAttemptLimit,
        window: TimeInterval = TunnelLifecyclePolicy.endpointAttemptWindow
    ) {
        self.limit = max(1, limit)
        self.window = max(0, window)
    }

    public func reserveAutomaticAttempt(to endpoint: SSHConnectionEndpoint, at date: Date = Date()) -> Reservation? {
        lock.lock()
        defer { lock.unlock() }
        pruneLocked(at: date)
        guard countLocked(for: endpoint) < limit else { return nil }
        let reservation = Reservation(id: UUID(), endpoint: endpoint)
        entries[.endpoint(endpoint), default: []].append(Entry(id: reservation.id, date: date))
        return reservation
    }

    public func recordUserInitiatedAttempt(to endpoint: SSHConnectionEndpoint, at date: Date = Date()) {
        recordAttempt(to: .endpoint(endpoint), at: date)
    }

    /// The SSH config resolves this alias's port at launch. Count it for matching hostnames on any port.
    public func recordUserInitiatedAttempt(to host: InteractiveSSHHost, at date: Date = Date()) {
        recordAttempt(to: .openSSHHost(host), at: date)
    }

    private func recordAttempt(to destination: Destination, at date: Date) {
        lock.lock()
        defer { lock.unlock() }
        pruneLocked(at: date)
        entries[destination, default: []].append(Entry(id: UUID(), date: date))
    }

    public func cancel(_ reservation: Reservation) {
        lock.lock()
        defer { lock.unlock() }
        entries[.endpoint(reservation.endpoint)]?.removeAll { $0.id == reservation.id }
        if entries[.endpoint(reservation.endpoint)]?.isEmpty == true {
            entries[.endpoint(reservation.endpoint)] = nil
        }
    }

    public func recentAttemptCount(to endpoint: SSHConnectionEndpoint, at date: Date = Date()) -> Int {
        lock.lock()
        defer { lock.unlock() }
        pruneLocked(at: date)
        return countLocked(for: endpoint)
    }

    private func countLocked(for endpoint: SSHConnectionEndpoint) -> Int {
        let exact = entries[.endpoint(endpoint)]?.count ?? 0
        guard let host = InteractiveSSHHost(rawValue: endpoint.host) else { return exact }
        return exact + (entries[.openSSHHost(host)]?.count ?? 0)
    }

    private func pruneLocked(at date: Date) {
        for endpoint in Array(entries.keys) {
            entries[endpoint]?.removeAll { date.timeIntervalSince($0.date) >= window }
            if entries[endpoint]?.isEmpty == true {
                entries[endpoint] = nil
            }
        }
    }
}
