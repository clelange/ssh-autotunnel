import Darwin
import Foundation

public struct InteractiveSSHSessionRegistry {
    private let directoryProvider: () throws -> URL

    public init(directoryProvider: @escaping () throws -> URL = AppPaths.interactiveSessionDirectory) {
        self.directoryProvider = directoryProvider
    }

    /// lockf holds the marker lock for the lifetime of the foreground command and
    /// removes the file when it exits. The surrounding terminal shell can stay open.
    public func tracking(_ command: SSHCommand, through endpoint: HopEndpointKey, masterPID: Int32) throws -> SSHCommand {
        let marker = try directoryProvider()
            .appendingPathComponent("\(endpoint.stableHash).\(masterPID).\(UUID().uuidString).lock")
        return SSHCommand(executable: "/usr/bin/lockf", arguments: [marker.path, command.executable] + command.arguments)
    }

    public func activeSessionCount(through endpoint: HopEndpointKey, masterPID: Int32) -> Int {
        guard let directory = try? directoryProvider(),
              let names = try? FileManager.default.contentsOfDirectory(atPath: directory.path) else { return 0 }
        let prefix = "\(endpoint.stableHash).\(masterPID)."
        return names.count { name in
            guard name.hasPrefix(prefix), name.hasSuffix(".lock") else { return false }
            let fd = open(directory.appendingPathComponent(name).path, O_RDONLY | O_NOFOLLOW | O_NONBLOCK | O_CLOEXEC)
            guard fd >= 0 else { return false }
            defer { close(fd) }
            return flock(fd, LOCK_SH | LOCK_NB) < 0 && errno == EWOULDBLOCK
        }
    }

    public static func defaultProcessIsRunning(_ pid: Int32) -> Bool {
        guard pid > 0 else { return false }
        if kill(pid, 0) == 0 { return true }
        return errno == EPERM
    }
}
