// Prints the window number of the named app's frontmost on-screen window.
import CoreGraphics

let owner = CommandLine.arguments.dropFirst().first ?? "Glint"
let windows = CGWindowListCopyWindowInfo([.optionOnScreenOnly], kCGNullWindowID) as? [[String: Any]] ?? []
guard let match = windows.first(where: { $0[kCGWindowOwnerName as String] as? String == owner && ($0[kCGWindowLayer as String] as? Int) ?? 0 < 1000 }),
      let number = match[kCGWindowNumber as String] as? Int
else { fatalError("No on-screen window for \(owner)") }
print(number)
