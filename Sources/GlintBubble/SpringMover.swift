import AppKit
import GlintCore
import QuartzCore

/// A point moving under a damped spring, the same response and damping as `Motion.spring`.
/// Unlike a SwiftUI animation it starts from any velocity, so a flick carries into the dock.
struct SpringState: Equatable {
    var position: CGPoint
    var velocity: CGVector

    static let response: Double = 0.32
    static let dampingFraction: Double = 0.86

    func stepped(toward target: CGPoint, by duration: TimeInterval, response: Double = Self.response) -> SpringState {
        let omega = 2 * Double.pi / response
        let stiffness = omega * omega
        let damping = 2 * Self.dampingFraction * omega
        let substeps = max(1, Int((duration * 240).rounded(.up)))
        let dt = duration / Double(substeps)
        var next = self
        for _ in 0 ..< substeps {
            let ax = stiffness * (target.x - next.position.x) - damping * next.velocity.dx
            let ay = stiffness * (target.y - next.position.y) - damping * next.velocity.dy
            next.velocity = CGVector(dx: next.velocity.dx + ax * dt, dy: next.velocity.dy + ay * dt)
            next.position = CGPoint(x: next.position.x + next.velocity.dx * dt, y: next.position.y + next.velocity.dy * dt)
        }
        return next
    }

    func isSettled(at target: CGPoint) -> Bool {
        position.distance(to: target) < 0.3 && hypot(velocity.dx, velocity.dy) < 8
    }
}

/// Drives the bubble panel's position frame by frame. Retargeting mid-flight keeps the
/// current velocity, so every move stays interruptible. Under Reduce Motion it eases.
final class SpringMover: NSObject {
    private(set) var state: SpringState
    private(set) var target: CGPoint
    private var link: CADisplayLink?
    private var lastTimestamp: CFTimeInterval?
    private var ease: (from: CGPoint, elapsed: TimeInterval)?
    private var response = SpringState.response
    private let onChange: (CGPoint) -> Void
    var onSettle: (() -> Void)?

    init(at position: CGPoint, onChange: @escaping (CGPoint) -> Void) {
        state = SpringState(position: position, velocity: .zero)
        target = position
        self.onChange = onChange
    }

    var isAnimating: Bool { link != nil }

    func jump(to position: CGPoint) {
        stop()
        state = SpringState(position: position, velocity: .zero)
        target = position
        onChange(position)
    }

    /// A shorter `response` chases a moving target more tightly, as when the bubble pulls
    /// free of the dismiss target and catches back up with the pointer.
    func animate(to position: CGPoint, velocity: CGVector? = nil, response: Double = SpringState.response, in view: NSView) {
        target = position
        self.response = response
        if let velocity { state.velocity = velocity }
        ease = Motion.reduceMotion ? (state.position, 0) : nil
        guard link == nil else { return }
        let link = view.displayLink(target: self, selector: #selector(tick(_:)))
        link.add(to: .main, forMode: .common)
        self.link = link
        lastTimestamp = nil
    }

    func stop() {
        link?.invalidate()
        link = nil
        ease = nil
    }

    @objc private func tick(_ link: CADisplayLink) {
        let duration = min(lastTimestamp.map { link.targetTimestamp - $0 } ?? link.duration, 1.0 / 30)
        lastTimestamp = link.targetTimestamp
        if let ease {
            let elapsed = ease.elapsed + duration
            let progress = min(1, elapsed / 0.15)
            let eased = 1 - pow(1 - progress, 3)
            let position = CGPoint(
                x: ease.from.x + (target.x - ease.from.x) * eased,
                y: ease.from.y + (target.y - ease.from.y) * eased
            )
            state = SpringState(position: position, velocity: .zero)
            self.ease = (ease.from, elapsed)
        } else {
            state = state.stepped(toward: target, by: duration, response: response)
        }
        if state.isSettled(at: target) || (ease?.elapsed ?? 0) >= 0.15 {
            state = SpringState(position: target, velocity: .zero)
            onChange(target)
            stop()
            onSettle?()
        } else {
            onChange(state.position)
        }
    }
}
