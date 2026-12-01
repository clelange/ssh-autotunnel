import XCTest
@testable import SSHAutoTunnelCore

final class QuitConnectionWarningPolicyTests: XCTestCase {
    func testNoOwnedProcessesQuitWithoutConsultingTerminalMarkers() {
        let warnings = QuitConnectionWarningPolicy.warnings(connections: []) { _, _ in
            XCTFail("Terminal markers must never trigger the quit dialog")
            return 1
        }
        XCTAssertTrue(warnings.isEmpty)
    }

    func testOnlyTheMatchingOwnedHopListsItsInteractiveSessions() {
        let hop = HopEndpointKey(user: "alice", host: "hopx.psi.ch", port: 22)
        let tunnel = QuitConnectionWarning(profileName: "CERN", pid: 123)
        let sharedHop = QuitConnectionWarning(profileName: "PSI", pid: 456, hopEndpoint: hop)
        let warnings = QuitConnectionWarningPolicy.warnings(connections: [sharedHop, tunnel]) { endpoint, pid in
            XCTAssertEqual(endpoint, hop)
            XCTAssertEqual(pid, 456)
            return 1
        }
        XCTAssertEqual(warnings.map(\.displayLine), [
            "CERN: Tunnel (pid 123)",
            "PSI: Hop via alice@hopx.psi.ch (pid 456) — 1 interactive SSH session"
        ])
    }
}
