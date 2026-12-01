import Foundation
import XCTest
@testable import SSHAutoTunnelCore

final class InteractiveSSHSessionRegistryTests: XCTestCase {
    func testCountsOnlyTheForegroundCommandForItsOwnHopWhileTerminalStaysOpen() throws {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("SSH session 'test' \(UUID())", isDirectory: true)
        try FileProtection.protectDirectory(directory)
        defer { try? FileManager.default.removeItem(at: directory) }

        let registry = InteractiveSSHSessionRegistry(directoryProvider: { directory })
        let endpoint = HopEndpointKey(user: "alice", host: "hopx.psi.ch", port: 22)
        let otherEndpoint = HopEndpointKey(user: "alice", host: "other.psi.ch", port: 22)
        let masterPID: Int32 = 123
        let child = SSHCommand(executable: "/bin/sh", arguments: ["-c", "read -r line && exit 7"])
        let tracked = try registry.tracking(child, through: endpoint, masterPID: masterPID)
        let completed = directory.appendingPathComponent("completed")
        let terminal = Process()
        let input = Pipe()
        terminal.executableURL = URL(fileURLWithPath: "/bin/zsh")
        terminal.arguments = ["-fc", """
            \(tracked.shellCommand)
            echo $? > \(SSHCommand.shellQuoted(completed.path))
            read -r line
            """]
        terminal.standardInput = input
        try terminal.run()
        defer {
            try? input.fileHandleForWriting.close()
            terminal.waitUntilExit()
        }

        // Old releases recorded the terminal's PID, which remains valid after SSH exits.
        let legacy = directory.appendingPathComponent(UUID().uuidString)
        let record = """
            {"id":"\(UUID())","profileID":"\(UUID())","profileName":"PSI General","jumpHost":"alice@hopx.psi.ch","startedAt":0}
            """
        try Data(record.utf8).write(to: legacy.appendingPathExtension("json"))
        try Data("\(terminal.processIdentifier)\n".utf8).write(to: legacy.appendingPathExtension("pid"))

        XCTAssertTrue(waitUntil { registry.activeSessionCount(through: endpoint, masterPID: masterPID) == 1 })
        XCTAssertEqual(registry.activeSessionCount(through: otherEndpoint, masterPID: masterPID), 0)
        XCTAssertEqual(registry.activeSessionCount(through: endpoint, masterPID: masterPID + 1), 0)

        try input.fileHandleForWriting.write(contentsOf: Data("finish SSH\n".utf8))
        XCTAssertTrue(waitUntil { (try? String(contentsOf: completed, encoding: .utf8)) == "7\n" })
        XCTAssertTrue(terminal.isRunning)

        // Even a leftover file named for the current hop must have a live lock.
        let abandoned = directory.appendingPathComponent("\(endpoint.stableHash).\(masterPID).\(UUID()).lock")
        try Data().write(to: abandoned)
        XCTAssertEqual(registry.activeSessionCount(through: endpoint, masterPID: masterPID), 0)
    }

    private func waitUntil(_ condition: () -> Bool) -> Bool {
        let deadline = Date().addingTimeInterval(3)
        while !condition() && Date() < deadline {
            Thread.sleep(forTimeInterval: 0.01)
        }
        return condition()
    }
}
