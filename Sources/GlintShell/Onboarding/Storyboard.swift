import GlintCore
import SwiftUI

/// Plays a demo's keyframes on a loop. The keyframes end on a pause, so cycles breathe.
/// `settled` stops the loop on that frame, and SwiftUI animates the hand-off from wherever the
/// loop was. Under Reduce Motion only `still` is drawn.
struct Storyboard<Frame, Content: View>: View {
    let timeline: KeyframeTimeline<Frame>
    let still: Frame
    var settled: Frame?
    @ViewBuilder let content: (Frame) -> Content

    @State private var start = Date.now

    var body: some View {
        if Motion.reduceMotion {
            content(settled ?? still)
        } else {
            TimelineView(.animation(paused: settled != nil)) { context in
                let elapsed = context.date.timeIntervalSince(start).truncatingRemainder(dividingBy: timeline.duration)
                content(settled ?? timeline.value(time: elapsed))
            }
        }
    }
}
