import AppKit
import OSLog
import SSHAutoTunnelCore
import SwiftUI

@main
struct SSHAutoTunnelApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @StateObject private var appState = AppState()
    @StateObject private var updater = AppUpdater()

    var body: some Scene {
        Window("SSH AutoTunnel", id: "main") {
            DashboardView()
                .textFieldStyle(.roundedBorder)
                .environmentObject(appState)
                .onAppear {
                    appDelegate.appState = appState
                    updater.start()
                }
                .frame(minWidth: 1_200, minHeight: 620)
        }
        .windowResizability(.contentMinSize)
        .defaultSize(width: 1_200, height: 760)
        .defaultLaunchBehavior(.presented)
        .commands {
            CommandGroup(replacing: .appInfo) {
                Button("About SSH AutoTunnel") {
                    AboutPanelPresenter.show()
                }
            }
            CommandGroup(after: .appInfo) {
                Button("Check for Updates…", action: updater.checkForUpdates)
                    .disabled(!updater.canCheckForUpdates)
            }
        }

        MenuBarExtra {
            MenuBarView()
                .environmentObject(appState)
                .onAppear {
                    appDelegate.appState = appState
                    updater.start()
                }
        } label: {
            MenuBarExtraStatusLabel()
                .environmentObject(appState)
        }
        .menuBarExtraStyle(.menu)

        Window("New Connection", id: "connection-template-setup") {
            ConnectionTemplateSetupView()
                .textFieldStyle(.roundedBorder)
                .environmentObject(appState)
                .onAppear {
                    appDelegate.appState = appState
                    updater.start()
                }
        }

        Window("SSH AutoTunnel Settings", id: "settings") {
            SettingsView()
                .textFieldStyle(.roundedBorder)
                .environmentObject(appState)
                .environmentObject(updater)
                .onAppear {
                    appDelegate.appState = appState
                    updater.start()
                }
                .frame(minWidth: 820, minHeight: 560)
        }
        .windowResizability(.contentMinSize)
        .defaultSize(width: 860, height: 640)

        Window("SSH AutoTunnel Diagnostics", id: "diagnostics") {
            DiagnosticsView()
                .environmentObject(appState)
                .onAppear {
                    appDelegate.appState = appState
                    updater.start()
                }
                .frame(minWidth: 760, minHeight: 520)
        }
    }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private let logger = Logger(subsystem: AppPaths.appIdentifier, category: "lifecycle")
    private let appIconAppearanceController = AppIconAppearanceController()
    weak var appState: AppState?

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.regular)
        appIconAppearanceController.start()
        AppActivation.activate()
    }

    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        let activeConnections = appState?.activeQuitConnectionWarnings() ?? []
        guard !activeConnections.isEmpty else {
            appState?.prepareForTermination()
            return .terminateNow
        }

        let alert = NSAlert()
        alert.alertStyle = .warning
        alert.messageText = "Quit SSH AutoTunnel?"
        alert.informativeText = quitWarningText(for: activeConnections)
        alert.addButton(withTitle: "Quit and Stop App-Owned Connections")
        alert.addButton(withTitle: "Cancel")

        if alert.runModal() == .alertFirstButtonReturn {
            appState?.prepareForTermination()
            return .terminateNow
        }
        return .terminateCancel
    }

    func applicationWillTerminate(_ notification: Notification) {
        appIconAppearanceController.stop()
        appState?.prepareForTermination()
        do {
            try SystemProxyManager().restoreIfNeeded()
            logger.info("Checked system PAC restore state during app termination")
        } catch {
            logger.error("System PAC restore failed during app termination: \(error.localizedDescription, privacy: .public)")
        }
    }

    private func quitWarningText(for connections: [QuitConnectionWarning]) -> String {
        let shownConnections = connections.prefix(5).map(\.displayLine)
        var text = "Quitting will stop these SSH AutoTunnel connections.\n\n"
        text += shownConnections.joined(separator: "\n")
        if connections.count > shownConnections.count {
            text += "\n...and \(connections.count - shownConnections.count) more"
        }
        if connections.contains(where: { $0.hopEndpoint != nil }) {
            text += "\n\nTerminal sessions using these hops may disconnect."
        }
        return text
    }
}
