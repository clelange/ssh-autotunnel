import Foundation

public enum ConnectAllProfileSelectionPolicy {
    public static func profilesToConnect(
        from profiles: [TunnelProfile],
        healthByProfileID: [UUID: TunnelHealth]
    ) -> [TunnelProfile] {
        profilesToConnect(from: profiles) { profile in
            ConnectionActionAvailability(health: healthByProfileID[profile.id] ?? .stopped, allowsLaunch: true)
        }
    }

    public static func profilesToConnect(
        from profiles: [TunnelProfile],
        availability: (TunnelProfile) -> ConnectionActionAvailability
    ) -> [TunnelProfile] {
        profiles.filter { $0.includeInConnectAll && availability($0).canConnect }
    }
}
