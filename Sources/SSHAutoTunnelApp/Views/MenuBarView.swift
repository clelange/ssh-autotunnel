import AppKit
import SSHAutoTunnelCore
import SwiftUI

struct MenuBarView: View {
    @EnvironmentObject private var appState: AppState
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Button {
                openWindow(id: "main")
                AppActivation.activate()
            } label: {
                Label(appState.systemPACMenuTitle, systemImage: appState.systemPACStatusSymbol)
            }
            .help(appState.systemPACStatusDetail)

            Divider()

            Button {
                appState.connectAll()
            } label: {
                Label("Connect All", systemImage: "play.fill")
            }
            .disabled(!appState.canConnectAll)
            .help(appState.connectAllHelp)

            Button {
                appState.disconnectAll()
            } label: {
                Label("Disconnect All", systemImage: "stop.fill")
            }
            .disabled(!appState.canDisconnectAll)

            Divider()

            Button {
                openWindow(id: "main")
                AppActivation.activate()
            } label: {
                Label("Open SSH AutoTunnel", systemImage: "macwindow")
            }

            Divider()

            if !appState.configuration.profiles.isEmpty {
                Menu {
                    Menu {
                        ForEach(appState.configuration.profiles) { profile in
                            ProfileConnectionButton(profile: profile, showsProfileName: true)
                        }
                    } label: {
                        Label("All Profiles", systemImage: "server.rack")
                    }
                } label: {
                    Label("Profiles", systemImage: "server.rack")
                }
            }

            if appState.configuration.profiles.contains(where: { appState.hasJumpHost($0) }) {
                Menu {
                    ForEach(appState.configuration.profiles) { profile in
                        ProfileConnectionButton(profile: profile, kind: .hop, showsProfileName: true)
                    }
                } label: {
                    Label("Hop Connections", systemImage: "point.3.connected.trianglepath.dotted")
                }
            }

            if !appState.configuration.profiles.isEmpty {
                Menu {
                    ForEach(appState.configuration.profiles) { profile in
                        Button {
                            appState.connectInteractiveSSH(profile)
                        } label: {
                            Label("\(profile.name.menuTruncated) → \(appState.interactiveHostLabel(for: profile))", systemImage: "terminal")
                        }
                    }
                } label: {
                    Label("Interactive SSH", systemImage: "terminal")
                }
                .disabled(!appState.networkPathIsStable)
            }

            Divider()

            Button {
                copy(appState.pacURL)
            } label: {
                Label("Copy PAC URL", systemImage: "doc.on.doc")
            }

            Button {
                appState.toggleSystemPAC()
            } label: {
                SystemPACToggleLabel()
            }
            .help(appState.systemPACToggleHelp)

            Divider()

            Button {
                AboutPanelPresenter.show()
            } label: {
                Label("About SSH AutoTunnel", systemImage: "info.circle")
            }

            Button {
                openWindow(id: "settings")
                AppActivation.activate()
            } label: {
                Label("Settings", systemImage: "gearshape")
            }

            Button {
                openWindow(id: "diagnostics")
                AppActivation.activate()
            } label: {
                Label("Diagnostics", systemImage: "stethoscope")
            }

            Menu {
                Button {
                    openConnectionTemplateSetup()
                } label: {
                    Label("From Template...", systemImage: "list.bullet.rectangle")
                }

                Button {
                    createBlankProfile()
                } label: {
                    Label("Blank Profile", systemImage: "plus")
                }
            } label: {
                Label("New Connection", systemImage: "plus.circle")
            }

            Divider()

            Text("SSH network: \(appState.sshNetworkPathState.displayName)")
                .font(.caption)
                .foregroundStyle(.secondary)

            Text(appState.lastProxyMessage)
                .font(.caption)
                .foregroundStyle(.secondary)
                .lineLimit(2)

            Button("Quit") {
                NSApp.terminate(nil)
            }
            .keyboardShortcut("q")
        }
    }

    private func copy(_ value: String) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(value, forType: .string)
    }

    private func openConnectionTemplateSetup() {
        openWindow(id: "connection-template-setup")
        AppActivation.activate()
    }

    private func createBlankProfile() {
        let profileID = appState.addGenericProfile()
        DashboardNavigationRequest.shared.selectProfile(profileID)
        openWindow(id: "main")
        AppActivation.activate()
    }
}
