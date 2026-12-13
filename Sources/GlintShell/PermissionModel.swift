import Observation

/// What the permission window asks of the system, so demos and tests can stand in for it.
struct PermissionSystem {
    var isGranted: () -> Bool
    var request: () -> Void
    var openSettings: () -> Void
    /// macOS shows its own prompt once per app, ever, so this has to outlive the window.
    var hasRequested: () -> Bool = { false }
    var markRequested: () -> Void = {}
}

@Observable
final class PermissionModel {
    private(set) var isGranted: Bool
    @ObservationIgnored private let system: PermissionSystem

    init(system: PermissionSystem) {
        self.system = system
        isGranted = system.isGranted()
    }

    /// The first press shows macOS's prompt; after that only Settings can grant access.
    func allow() {
        if system.hasRequested() {
            system.openSettings()
        } else {
            system.markRequested()
            system.request()
        }
    }

    func refresh() {
        isGranted = system.isGranted()
    }
}
