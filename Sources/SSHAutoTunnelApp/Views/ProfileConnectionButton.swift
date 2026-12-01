import SSHAutoTunnelCore
import SwiftUI

struct ProfileConnectionButton: View {
    @EnvironmentObject private var appState: AppState
    let profile: TunnelProfile
    var kind: ConnectionKind = .tunnel
    var showsProfileName = false

    private var availability: ConnectionActionAvailability? {
        switch kind {
        case .tunnel: appState.tunnelActions(for: profile)
        case .hop: appState.hopActions(for: profile)
        }
    }

    var body: some View {
        if let actions = availability {
            let action = actions.primaryAction
            Button {
                // A menu can stay open across a status change. Honor only the action it displayed.
                guard let current = availability, current.canToggle, current.primaryAction == action else { return }
                switch (kind, action) {
                case (.tunnel, .connect): appState.connect(profile)
                case (.hop, .connect): appState.connectHop(profile)
                case (.tunnel, .disconnect), (.tunnel, .cancel): appState.disconnect(profile)
                case (.hop, .disconnect), (.hop, .cancel): appState.disconnectHop(profile)
                case (.tunnel, .retryStop(let pid)): appState.disconnect(profile, retryingPID: pid)
                case (.hop, .retryStop(let pid)): appState.disconnectHop(profile, retryingPID: pid)
                case (_, .stopping): break
                }
            } label: {
                Label(title(for: action), systemImage: showsProfileName ? health.systemImage : action.systemImage)
            }
            .disabled(!actions.canToggle)
            .help(help(for: actions))
        }
    }

    private var health: TunnelHealth {
        switch kind {
        case .tunnel: appState.status(for: profile).health
        case .hop: appState.hopStatus(for: profile)?.health ?? .stopped
        }
    }

    private func title(for action: ConnectionActionAvailability.PrimaryAction) -> String {
        let subject = showsProfileName ? " \(profile.name.menuTruncated)" : (kind == .hop ? " Hop" : "")
        switch action {
        case .connect: return "Connect\(subject)"
        case .disconnect: return "Disconnect\(subject)"
        case .cancel: return "Cancel\(subject)"
        case .stopping: return "Stopping\(subject)…"
        case .retryStop: return "Force Disconnect\(subject)"
        }
    }

    private func help(for actions: ConnectionActionAvailability) -> String {
        if case .retryStop = actions.primaryAction {
            return "The SSH process is still running after a stop request. Retry force termination."
        }
        if actions.primaryAction == .connect && appState.isDirectAccessActive(for: profile.id) {
            return "Connection paused by a Direct Network."
        }
        if actions.primaryAction == .connect && !appState.networkPathIsStable {
            return "Waiting for a stable network connection."
        }
        if kind == .hop && actions.canDisconnect {
            return "Stopping the shared hop may close terminal sessions using it."
        }
        if actions.primaryAction == .cancel {
            return "Cancel the pending connection."
        }
        return kind == .hop ? appState.hopStatus(for: profile)?.message ?? "" : appState.status(for: profile).message
    }
}

private extension ConnectionActionAvailability.PrimaryAction {
    var systemImage: String {
        switch self {
        case .connect: "play.fill"
        case .disconnect: "stop.fill"
        case .cancel: "xmark"
        case .stopping: "hourglass"
        case .retryStop: "stop.circle"
        }
    }
}
