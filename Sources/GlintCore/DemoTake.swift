/// A scripted demo marks the end of its take, so a recording of it stops right after instead
/// of guessing how long the script runs on a busy Mac.
public enum DemoTake {
    public private(set) static var isFinished = false

    public static func finish() {
        isFinished = true
    }
}
