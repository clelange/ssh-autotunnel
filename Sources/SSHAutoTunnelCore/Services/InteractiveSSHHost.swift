import Darwin
import Foundation

/// A literal OpenSSH destination. Users and ports for these hosts come from OpenSSH.
public struct InteractiveSSHHost: RawRepresentable, Codable, Hashable, Sendable {
    public let rawValue: String

    public init?(rawValue: String) {
        let host = rawValue.trimmingCharacters(in: .whitespacesAndNewlines)
        if host.contains(":") {
            var address = in6_addr()
            guard inet_pton(AF_INET6, host, &address) == 1, !host.utf8.contains(0) else { return nil }
        } else {
            let allowed = CharacterSet(charactersIn: "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-_.")
            guard !host.isEmpty, !host.hasPrefix("-"), host != ".", host != "..",
                  host.unicodeScalars.allSatisfy(allowed.contains) else { return nil }
        }
        self.rawValue = host.lowercased()
    }
}

/// Local UI preferences. Picking a host never edits the tunnel profile or the SSH config.
public struct InteractiveSSHHostChoices: Codable, Equatable, Sendable {
    public private(set) var selected: InteractiveSSHHost?
    public private(set) var saved: [InteractiveSSHHost] = []

    public init() {}

    public mutating func select(_ host: InteractiveSSHHost?) {
        selected = host
        if let host, !saved.contains(host) {
            saved.append(host)
        }
    }

    public mutating func forget(_ host: InteractiveSSHHost) {
        saved.removeAll { $0 == host }
        if selected == host { selected = nil }
    }
}

public struct InteractiveSSHHostGroup: Identifiable, Sendable {
    public let source: URL
    public let hosts: [InteractiveSSHHost]
    public var id: URL { source }

    public static func discover(
        near profile: TunnelProfile,
        sshDirectory: URL = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".ssh", isDirectory: true)
    ) -> [Self] {
        let aliases = SSHConfigAuditService.literalHostAliasLocations(
            sshDirectory: sshDirectory,
            excluding: sshDirectory.appendingPathComponent(SSHConfigSetupService.managedConfigRelativePath)
        )
        let relatedNames = [profile.host, profile.resolvedInteractiveHost, (try? HopEndpointKey(profile: profile))?.host]
        let relatedFiles = Set(relatedNames.compactMap { $0?.lowercased() }.flatMap { aliases[$0] ?? [] }.map(\.path))
        var hostsByPath: [String: Set<InteractiveSSHHost>] = [:]
        for (alias, locations) in aliases {
            guard let host = InteractiveSSHHost(rawValue: alias) else { continue }
            for location in locations {
                hostsByPath[location.path, default: []].insert(host)
            }
        }
        let sortedPaths = hostsByPath.keys.sorted { left, right in
            if relatedFiles.contains(left) != relatedFiles.contains(right) { return relatedFiles.contains(left) }
            return left < right
        }
        var seen = Set<InteractiveSSHHost>()
        return sortedPaths.compactMap { path in
            let hosts = hostsByPath[path, default: []].subtracting(seen)
            guard !hosts.isEmpty else { return nil }
            seen.formUnion(hosts)
            return Self(
                source: URL(fileURLWithPath: path),
                hosts: hosts.sorted { $0.rawValue.localizedStandardCompare($1.rawValue) == .orderedAscending }
            )
        }
    }
}

public enum InteractiveSSHLaunchRoute {
    case configured
    case direct
    case verifiedHop(JumpHostControlMaster)

    public func command(
        for profile: TunnelProfile,
        alternateHost: InteractiveSSHHost?,
        helperPath: () throws -> String
    ) rethrows -> SSHCommand {
        guard let alternateHost else {
            let action: String
            switch self {
            case .configured: action = "interactive-ssh"
            case .direct: action = "interactive-ssh-direct"
            case .verifiedHop: action = "interactive-ssh-final-ready"
            }
            return SSHCommand(executable: try helperPath(), arguments: [action, profile.name])
        }

        // OpenSSH resolves the destination account, port and identity files. Profile
        // credentials are scoped to the default destination and its verified hop.
        let route: SSHInteractiveRoute
        let proxyCommand: String?
        switch self {
        case .configured:
            route = .configured
            proxyCommand = profile.curatedSSHOptions.proxyCommand?.trimmingCharacters(in: .whitespacesAndNewlines)
        case .direct:
            route = .direct
            proxyCommand = nil
        case .verifiedHop(let hop):
            route = .configured
            proxyCommand = hop.proxyCommand
        }
        var arguments = SSHCommandBuilder.interactiveOptions(hostKeyPolicy: profile.hostKeyPolicy, route: route)
        if let proxyCommand, !proxyCommand.isEmpty {
            arguments += ["-o", "ProxyCommand=\(proxyCommand)"]
        }
        arguments += ["--", alternateHost.rawValue]
        return SSHCommand(arguments: arguments)
    }
}
