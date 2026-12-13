import Testing

@testable import GlintShell

struct PermissionModelTests {
    private final class System {
        var granted = false
        var requested = false
        var calls: [String] = []

        var interface: PermissionSystem {
            PermissionSystem(
                isGranted: { self.granted },
                request: { self.calls.append("request") },
                openSettings: { self.calls.append("settings") },
                hasRequested: { self.requested },
                markRequested: { self.requested = true }
            )
        }
    }

    @Test func promptsOnceThenSendsTheUserToSettings() {
        let system = System()
        let model = PermissionModel(system: system.interface)

        model.allow()
        model.allow()

        #expect(system.calls == ["request", "settings"])
    }

    @Test func aReopenedWindowGoesStraightToSettings() {
        let system = System()
        PermissionModel(system: system.interface).allow()
        PermissionModel(system: system.interface).allow()

        #expect(system.calls == ["request", "settings"])
    }

    @Test func noticesTheGrant() {
        let system = System()
        let model = PermissionModel(system: system.interface)

        system.granted = true
        model.refresh()

        #expect(model.isGranted)
    }
}
