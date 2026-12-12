// Prints the window number of a process's frontmost on-screen window: `swift window-id.swift <pid>`.
import CoreGraphics

let pid = Int(CommandLine.arguments.dropFirst().first ?? "") ?? -1
let windows = CGWindowListCopyWindowInfo([.optionOnScreenOnly], kCGNullWindowID) as? [[String: Any]] ?? []
guard let match = windows.first(where: { $0[kCGWindowOwnerPID as String] as? Int == pid }),
      let number = match[kCGWindowNumber as String] as? Int
else { fatalError("No on-screen window for pid \(pid)") }
print(number)
