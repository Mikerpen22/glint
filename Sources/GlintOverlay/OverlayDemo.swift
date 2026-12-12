import AppKit
import GlintCore

/// Demo states for `Glint --demo overlay:<state>`, used to screenshot this module's UI
/// against `DemoScene`. Returns false for an unknown state.
///
/// `area`, `window` and `recording` follow the real pointer. `loupe` and `hover` pin it over
/// the Editor demo window, so their screenshots don't depend on where the mouse is.
/// `adjust` and `text` open with the front demo window's frame already selected.
public enum OverlayDemo {
    public static func present(_ state: String, preferences: Preferences) -> Bool {
        let scene = DemoScene.make()
        let front = scene.windows[0].frame
        let editor = scene.windows[1].frame
        let pointer = NSEvent.mouseLocation
        switch state {
        case "area": run(.area, scene: scene, pointer: pointer)
        case "window": run(.window, scene: scene, pointer: pointer)
        case "recording": run(.recording, scene: scene, pointer: pointer)
        case "adjust": run(.area, scene: scene, initialArea: front, pointer: pointer)
        case "text": run(.text, scene: scene, initialArea: front, pointer: pointer)
        case "loupe": run(.area, scene: scene, pointer: CGPoint(x: editor.minX + 72, y: editor.maxY - 22), pinned: true)
        case "hover": run(.window, scene: scene, pointer: CGPoint(x: editor.midX, y: editor.maxY - 60), pinned: true)
        default: return false
        }
        return true
    }

    private static func run(
        _ mode: SelectionMode, scene: DemoScene.Scene, initialArea: CGRect? = nil, pointer: CGPoint, pinned: Bool = false
    ) {
        Task {
            _ = await OverlaySession.run(
                mode: mode, displays: [scene.display], windows: scene.windows, initialArea: initialArea, pointer: pointer,
                followsPointer: !pinned
            )
            NSApp.terminate(nil)
        }
    }
}
