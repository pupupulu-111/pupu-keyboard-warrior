import Foundation

struct EarMotion {
    struct Pose {
        let swing: Double
        let flex: Double
    }

    private struct Spring {
        let frequency: Double
        let damping: Double
        var position = 0.0
        var velocity = 0.0

        var isMoving: Bool {
            abs(position) > 0.003 || abs(velocity) > frequency * 0.003
        }

        var pose: Pose {
            let swing = tanh(position)
            return Pose(swing: swing, flex: swing * tanh(velocity / frequency))
        }

        mutating func advance(by elapsed: TimeInterval) {
            let phase = frequency * elapsed
            let decay = exp(-damping * elapsed)
            let sine = sin(phase)
            let cosine = cos(phase)
            let start = position
            let tangent = (velocity + damping * start) / frequency
            position = decay * (start * cosine + tangent * sine)
            velocity = decay * frequency * (tangent * cosine - start * sine) - damping * position
        }
    }

    private static let rateWindow: TimeInterval = 0.31
    private var left = Spring(frequency: 17.4, damping: 7.3)
    private var right = Spring(frequency: 15.7, damping: 6.8)
    private var lastUpdate: TimeInterval?
    private var typingRate = 0.0

    var leftPose: Pose { left.pose }
    var rightPose: Pose { right.pose }
    var isMoving: Bool { left.isMoving || right.isMoving }

    mutating func advance(to now: TimeInterval) {
        defer { lastUpdate = now }
        guard let lastUpdate, now > lastUpdate else { return }
        let elapsed = now - lastUpdate
        typingRate *= exp(-elapsed / Self.rateWindow)
        left.advance(by: elapsed)
        right.advance(by: elapsed)
    }

    mutating func strike(at now: TimeInterval, leftLeads: Bool) {
        advance(to: now)
        // An exponentially weighted press rate needs no key codes or list of keystrokes.
        typingRate += 1 / Self.rateWindow
        let activity = min(1, max(0, (typingRate - 3.25) / 10.0))
        let impulse = 10 + 20 * activity
        left.velocity += impulse * (leftLeads ? 1.0 : 0.53)
        right.velocity += impulse * (leftLeads ? 0.56 : 1.04)
    }
}
