import XCTest
@testable import SSHAutoTunnelCore

final class ConnectionActionAvailabilityTests: XCTestCase {
    func testActionsForEachRuntimeState() {
        let cases: [(TunnelHealth, ConnectionActionAvailability.PrimaryAction, connect: Bool, disconnect: Bool, reconnect: Bool)] = [
            (.stopped, .connect, true, false, false),
            (.failed, .connect, true, false, false),
            (.connecting, .cancel, false, true, false),
            (.reconnecting, .cancel, false, true, false),
            (.healthy, .disconnect, false, true, true),
            (.degraded, .disconnect, false, true, true),
            (.unhealthy, .disconnect, false, true, true),
            (.stopping, .stopping, false, false, false)
        ]
        XCTAssertEqual(Set(cases.map { $0.0 }), Set(TunnelHealth.allCases))
        for (health, primaryAction, connect, disconnect, reconnect) in cases {
            for allowsLaunch in [true, false] {
                let actions = ConnectionActionAvailability(health: health, allowsLaunch: allowsLaunch)
                XCTAssertEqual(actions.primaryAction, primaryAction, health.rawValue)
                XCTAssertEqual(actions.canConnect, connect && allowsLaunch, health.rawValue)
                XCTAssertEqual(actions.canDisconnect, disconnect, health.rawValue)
                XCTAssertEqual(actions.canReconnect, reconnect && allowsLaunch, health.rawValue)
                XCTAssertEqual(actions.canToggle, (connect && allowsLaunch) || disconnect, health.rawValue)
            }
        }
    }

    func testPendingStartCanBeCancelledEvenAfterAStopOrWhileLaunchIsBlocked() {
        for health in [TunnelHealth.stopped, .stopping, .failed] {
            for allowsLaunch in [true, false] {
                let actions = ConnectionActionAvailability(health: health, allowsLaunch: allowsLaunch, hasPendingStart: true)
                XCTAssertEqual(actions.primaryAction, .cancel)
                XCTAssertFalse(actions.canConnect)
                XCTAssertTrue(actions.canDisconnect)
                XCTAssertFalse(actions.canReconnect)
            }
        }
    }

    func testFailedStopOffersForceDisconnectEvenOfflineOrWithADeferredStart() {
        let actions = ConnectionActionAvailability(health: .failed, allowsLaunch: false, hasPendingStart: true, retryStopPID: 123)
        XCTAssertEqual(actions.primaryAction, .retryStop(pid: 123))
        XCTAssertTrue(actions.canDisconnect)
        XCTAssertFalse(actions.canConnect)
        XCTAssertFalse(actions.canReconnect)
    }
}
