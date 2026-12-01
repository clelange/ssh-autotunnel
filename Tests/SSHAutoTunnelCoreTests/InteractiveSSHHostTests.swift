import XCTest
@testable import SSHAutoTunnelCore

final class InteractiveSSHHostTests: XCTestCase {
    private let profile = TunnelProfile(
        name: "PSI General", host: "tunnel.test", user: "profile-user", sshPort: 2202, localSocksPort: 1081,
        interactiveHost: "login.test", jumpHost: "gateway-user@hop.test", authMode: .passwordAndTOTP
    )

    func testOnlyLiteralHostsCanBeSelectedOrRestored() throws {
        for value in ["", "-v", "*.test", "!alias", "x?", "host:22", "user@host", "host command", "$(cmd)", "alias\nother", "::1\0bad"] {
            XCTAssertNil(InteractiveSSHHost(rawValue: value), value)
            XCTAssertThrowsError(try JSONDecoder().decode(InteractiveSSHHost.self, from: JSONEncoder().encode(value)), value)
        }
        for value in ["office-pc", "office_pc.test", "127.0.0.1", "2001:db8::1"] {
            XCTAssertEqual(InteractiveSSHHost(rawValue: value)?.rawValue, value)
        }
    }

    func testRememberSelectDefaultAndForgetAreScopedToOneProfile() throws {
        var choices: [UUID: InteractiveSSHHostChoices] = [:]
        let otherProfile = UUID()
        let office = try XCTUnwrap(InteractiveSSHHost(rawValue: " Office-PC "))
        let lab = try XCTUnwrap(InteractiveSSHHost(rawValue: "lab"))
        choices[profile.id, default: .init()].select(office)
        choices[profile.id]?.select(try XCTUnwrap(InteractiveSSHHost(rawValue: "office-pc")))
        choices[otherProfile, default: .init()].select(lab)
        let copy = try JSONDecoder().decode([UUID: InteractiveSSHHostChoices].self, from: JSONEncoder().encode(choices))
        XCTAssertEqual(choices, copy)
        choices[profile.id]?.select(nil)
        XCTAssertNil(choices[profile.id]?.selected)
        XCTAssertEqual(choices[profile.id]?.saved, [office])
        choices[profile.id]?.select(office)
        choices[profile.id]?.forget(office)
        XCTAssertNil(choices[profile.id]?.selected)
        XCTAssertEqual(choices[profile.id]?.saved, [])
        XCTAssertEqual(choices[otherProfile]?.selected, lab)
    }

    func testDiscoveryGroupsIncludedLiteralAliasesWithProfileSourcesFirst() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let includes = directory.appendingPathComponent("config.d")
        try FileManager.default.createDirectory(at: includes, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        try "Include config.d/*.conf".write(to: directory.appendingPathComponent("config"), atomically: true, encoding: .utf8)
        let files = [
            "aaa.conf": "Host other shared",
            "psi.conf": "Host hop.test\nHost LAB shared lab.test t3* !excluded pc? -bad\nMatch exec \"false\"\n User someone",
            "ssh-autotunnel.conf": "Host private-adapter"
        ]
        for (name, contents) in files {
            try contents.write(to: includes.appendingPathComponent(name), atomically: true, encoding: .utf8)
        }

        let groups = InteractiveSSHHostGroup.discover(near: profile, sshDirectory: directory)
        XCTAssertEqual(groups.map { $0.source.lastPathComponent }, ["psi.conf", "aaa.conf"])
        XCTAssertEqual(groups.map { $0.hosts.map(\.rawValue) }, [["hop.test", "lab", "lab.test", "shared"], ["other"]])
    }

    func testAlternateHostResolvesAliasAccountAndPortThroughVerifiedProfileHop() throws {
        let hop = try JumpHostControlMasterFactory.make(for: profile, layout: .init(rootDirectory: URL(fileURLWithPath: "/tmp/test-hop")))
        let settings = try effectiveSettings(for: .verifiedHop(hop))
        XCTAssertTrue(settings.contains("hostname workstation.test"))
        XCTAssertTrue(settings.contains("user workstation-user"))
        XCTAssertTrue(settings.contains("port 2277"))
        XCTAssertTrue(settings.contains("proxycommand \(hop.proxyCommand)"))
        XCTAssertTrue(settings.contains("clearallforwardings yes"))
        XCTAssertFalse(settings.contains(where: { $0.hasPrefix("localforward ") || $0.hasPrefix("proxyjump ") }))
        XCTAssertEqual(hop.jumpHost, "gateway-user@hop.test")
        XCTAssertEqual(hop.endpoint.port, 2202)
        XCTAssertEqual(SSHCommandBuilder.tunnelCommand(for: profile).arguments.last, "profile-user@tunnel.test")
    }

    func testAlternateHostUsesConfiguredSSHRouteOrDirectNetwork() throws {
        let configured = try effectiveSettings(for: .configured)
        XCTAssertTrue(configured.contains("proxyjump other-gateway"))
        let direct = try effectiveSettings(for: .direct)
        XCTAssertFalse(direct.contains(where: { $0.contains("other-gateway") }))
        XCTAssertTrue(direct.contains("user workstation-user"))
        XCTAssertTrue(direct.contains("port 2277"))
    }

    func testProfileDefaultKeepsTerminalHelperForEachRoute() throws {
        let hop = try JumpHostControlMasterFactory.make(for: profile, layout: .init(rootDirectory: URL(fileURLWithPath: "/tmp/test-hop")))
        let routes: [(InteractiveSSHLaunchRoute, String)] = [
            (.configured, "interactive-ssh"), (.direct, "interactive-ssh-direct"), (.verifiedHop(hop), "interactive-ssh-final-ready")
        ]
        for (route, action) in routes {
            let command = route.command(for: profile, alternateHost: nil) { "/test/helper" }
            XCTAssertEqual(command, SSHCommand(executable: "/test/helper", arguments: [action, profile.name]))
        }
    }

    private func effectiveSettings(for route: InteractiveSSHLaunchRoute) throws -> Set<String> {
        let config = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: config) }
        try """
        Host workstation
          HostName workstation.test
          User workstation-user
          Port 2277
          ProxyJump other-gateway
          LocalForward 9080 localhost:80
        """.write(to: config, atomically: true, encoding: .utf8)
        let host = try XCTUnwrap(InteractiveSSHHost(rawValue: "workstation"))
        let command = route.command(for: profile, alternateHost: host) {
            XCTFail("An alternate host must not receive the profile helper's credentials")
            return "/test/helper"
        }
        let result = try ShellRunner.run(command.executable, ["-G", "-F", config.path] + command.arguments)
        XCTAssertEqual(result.exitCode, 0, result.stderr)
        return Set(result.stdout.components(separatedBy: .newlines))
    }
}
