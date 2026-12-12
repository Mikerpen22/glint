import Observation

/// What the permission window asks of the system, so demos and tests can stand in for it.
struct PermissionSystem {
    var isGranted: () -> Bool
    var request: () -> Void
    var openSettings: () -> Void
}

@Observable
final class PermissionModel {
    private(set) var isGranted: Bool
    /// macOS only shows its own prompt once; after that the button has to open Settings.
    @ObservationIgnored private var hasRequested = false
    @ObservationIgnored private let system: PermissionSystem

    init(system: PermissionSystem) {
        self.system = system
        isGranted = system.isGranted()
    }

    func allow() {
        if hasRequested {
            system.openSettings()
        } else {
            hasRequested = true
            system.request()
        }
    }

    func refresh() {
        isGranted = system.isGranted()
    }
}
