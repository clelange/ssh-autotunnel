import SSHAutoTunnelCore
import SwiftUI

struct InteractiveSSHControls: View {
    @EnvironmentObject private var appState: AppState
    let profile: TunnelProfile
    @State private var choosingHost = false

    var body: some View {
        let host = appState.interactiveHostLabel(for: profile)
        let usesDefault = appState.interactiveHostChoices[profile.id]?.selected == nil
        HStack(spacing: 6) {
            Button {
                appState.connectInteractiveSSH(profile)
            } label: {
                Label(appState.isDirectAccessActive(for: profile.id) ? "Interactive SSH (Direct)" : "Interactive SSH", systemImage: "terminal")
            }
            .disabled(!appState.networkPathIsStable)
            .help("Open a terminal session to \(host)")

            Button {
                choosingHost.toggle()
            } label: {
                HStack(spacing: 6) {
                    if usesDefault {
                        Text("Profile default").foregroundStyle(.secondary)
                    }
                    Text(host).lineLimit(1).truncationMode(.middle)
                    Image(systemName: "chevron.up.chevron.down")
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(.secondary)
                }
            }
            .accessibilityLabel("Choose interactive SSH host")
            .accessibilityValue(usesDefault ? "Profile default, \(host)" : host)
            .help("Choose the host for interactive SSH")
            .popover(isPresented: $choosingHost, arrowEdge: .bottom) {
                InteractiveSSHHostPicker(profile: profile, defaultHost: appState.defaultInteractiveHost(for: profile)) { choosingHost = false }
            }
        }
        .buttonStyle(.bordered)
    }
}

private struct InteractiveSSHHostPicker: View {
    @EnvironmentObject private var appState: AppState
    let profile: TunnelProfile
    let defaultHost: String
    let dismiss: () -> Void
    @State private var query = ""
    @State private var groups: [InteractiveSSHHostGroup] = []
    @State private var loading = true
    @FocusState private var searching: Bool

    private var choices: InteractiveSSHHostChoices {
        appState.interactiveHostChoices[profile.id] ?? InteractiveSSHHostChoices()
    }

    private var searchTerm: String { query.trimmingCharacters(in: .whitespacesAndNewlines) }

    private var newHost: InteractiveSSHHost? {
        guard let host = InteractiveSSHHost(rawValue: query),
              host.rawValue != defaultHost.lowercased(), !choices.saved.contains(host),
              !groups.contains(where: { $0.hosts.contains(host) }) else { return nil }
        return host
    }

    private func matches(_ host: InteractiveSSHHost) -> Bool {
        host.rawValue != defaultHost.lowercased() && (searchTerm.isEmpty || host.rawValue.localizedCaseInsensitiveContains(searchTerm))
    }

    private func select(_ host: InteractiveSSHHost?) {
        let selection = host?.rawValue == defaultHost.lowercased() ? nil : host
        appState.interactiveHostChoices[profile.id, default: InteractiveSSHHostChoices()].select(selection)
        dismiss()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Interactive SSH host").font(.headline)
            hostButton("Profile default", detail: defaultHost, isSelected: choices.selected == nil) {
                select(nil)
            }
            Divider()
            Text("Alternate hosts use the user and port from your SSH config.")
                .font(.callout)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            TextField("Search or enter a host", text: $query)
                .textFieldStyle(.roundedBorder)
                .focused($searching)
                .onSubmit {
                    if let host = InteractiveSSHHost(rawValue: query) { select(host) }
                }
            if let newHost {
                Button {
                    select(newHost)
                } label: {
                    Label("Add “\(newHost.rawValue)”", systemImage: "plus")
                        .lineLimit(1).truncationMode(.middle)
                }
            }
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 2) {
                    let saved = choices.saved.filter(matches)
                    if !saved.isEmpty {
                        sectionHeading("Saved for this profile")
                        ForEach(saved, id: \.self) { host in
                            HStack {
                                hostButton(host.rawValue, isSelected: choices.selected == host) { select(host) }
                                Button {
                                    appState.interactiveHostChoices[profile.id, default: InteractiveSSHHostChoices()].forget(host)
                                } label: {
                                    Image(systemName: "minus.circle")
                                }
                                .buttonStyle(.borderless)
                                .accessibilityLabel("Forget \(host.rawValue)")
                                .help("Remove from saved hosts")
                            }
                        }
                    }
                    ForEach(groups) { group in
                        let visible = group.hosts.filter { matches($0) && !choices.saved.contains($0) }
                        if !visible.isEmpty {
                            sectionHeading(group.source.lastPathComponent)
                                .help(group.source.path)
                            ForEach(visible, id: \.self) { host in
                                hostButton(host.rawValue, isSelected: false) { select(host) }
                            }
                        }
                    }
                    if loading {
                        ProgressView().controlSize(.small)
                    } else if newHost == nil && saved.isEmpty && searchTerm.lowercased() != defaultHost.lowercased() && !groups.contains(where: { $0.hosts.contains(where: matches) }) {
                        Text(searchTerm.isEmpty ? "Enter a hostname to add it to this profile." : "No matching hosts")
                            .foregroundStyle(.secondary)
                            .padding(.vertical, 4)
                    }
                }
            }
            .frame(height: 236)
        }
        .padding(14)
        .frame(width: 350)
        .task {
            searching = true
            let catalog = await Task.detached(priority: .userInitiated) {
                InteractiveSSHHostGroup.discover(near: profile)
            }.value
            guard !Task.isCancelled else { return }
            groups = catalog
            loading = false
        }
    }

    private func sectionHeading(_ title: String) -> some View {
        Text(title)
            .font(.caption.weight(.semibold))
            .foregroundStyle(.secondary)
            .padding(.top, 5)
    }

    private func hostButton(_ title: String, detail: String? = nil, isSelected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack {
                Text(title)
                if let detail { Text(detail).foregroundStyle(.secondary) }
                Spacer(minLength: 4)
                if isSelected { Image(systemName: "checkmark").foregroundStyle(Color.accentColor) }
            }
            .lineLimit(1)
            .truncationMode(.middle)
            .padding(.vertical, 3)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}
