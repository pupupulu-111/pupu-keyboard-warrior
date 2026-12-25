import CoreGraphics
import Foundation

struct PawMotion {
    struct Pose {
        let tip: CGPoint
        let pressure: CGFloat
        let reach: CGFloat
    }

    private static let returnDelay: TimeInterval = 0.25
    private static let returnDuration: TimeInterval = 0.18

    let rest: CGPoint
    private var strike: Strike?

    private struct Strike {
        let at: TimeInterval
        let reachTime: TimeInterval
        let from: Pose
        let target: CGPoint
        let key: PetKeyboard.Key
    }

    init(rest: CGPoint) { self.rest = rest }

    var key: PetKeyboard.Key? { strike?.key }

    mutating func press(_ key: PetKeyboard.Key, with paw: PetPaw, at now: TimeInterval) {
        let from = pose(at: now)
        let target = key.contact(for: paw)
        let distance = hypot(target.x - from.tip.x, target.y - from.tip.y)
        let reachTime = 0.046 + 0.042 * min(1, distance / 310)
        strike = Strike(at: now, reachTime: reachTime, from: from, target: target, key: key)
    }

    func isMoving(at now: TimeInterval) -> Bool {
        guard let strike else { return false }
        return now - strike.at < Self.returnDelay + Self.returnDuration
    }

    func pose(at now: TimeInterval) -> Pose {
        guard let strike, isMoving(at: now) else { return Pose(tip: rest, pressure: 0, reach: 0) }
        let elapsed = max(0, now - strike.at)

        if elapsed < strike.reachTime {
            let progress = CGFloat(elapsed / strike.reachTime)
            let lift = min(24, 8 + abs(strike.target.x - strike.from.tip.x) * 0.055)
            let pressure = smooth((progress - 0.76) / 0.24)
            let reach = strike.from.reach + (1 - strike.from.reach) * smooth(progress)
            var tip = arc(from: strike.from.tip, to: strike.target, progress: progress, lift: lift)
            tip.y += pressure * PetKeyboard.keyTravel
            return Pose(tip: tip, pressure: pressure, reach: reach)
        }

        let release = smooth(CGFloat((elapsed - strike.reachTime - 0.018) / 0.066))
        var tip = strike.target
        tip.y += (1 - release) * PetKeyboard.keyTravel - 16 * release
        if elapsed >= Self.returnDelay {
            let progress = CGFloat((elapsed - Self.returnDelay) / Self.returnDuration)
            tip = arc(from: tip, to: rest, progress: progress, lift: 12)
            return Pose(tip: tip, pressure: 0, reach: 1 - smooth(progress))
        }
        return Pose(tip: tip, pressure: 1 - release, reach: 1)
    }

    mutating func reset() { strike = nil }

    private func arc(from: CGPoint, to: CGPoint, progress: CGFloat, lift: CGFloat) -> CGPoint {
        let t = smooth(progress)
        return CGPoint(x: from.x + (to.x - from.x) * t,
                       y: from.y + (to.y - from.y) * t - 4 * t * (1 - t) * lift)
    }

    private func smooth(_ value: CGFloat) -> CGFloat {
        let t = min(1, max(0, value))
        return t * t * (3 - 2 * t)
    }
}
