import Foundation

struct CheekHeat {
    private static let requiredPresses = 4
    private static let rateWindow: TimeInterval = 1
    private static let holdDuration: TimeInterval = 0.6
    private static let riseDuration: TimeInterval = 3
    private static let fadeDuration: TimeInterval = 2
    private static let clockTolerance: TimeInterval = 0.000_001

    private var recentPresses: [TimeInterval] = []
    private var lastUpdate: TimeInterval?
    private var timeAboveThreshold: TimeInterval = 0
    private(set) var level = 0.0

    private var thresholdExpires: TimeInterval? {
        guard recentPresses.count == Self.requiredPresses, let oldest = recentPresses.first else { return nil }
        return oldest + Self.rateWindow
    }

    var needsFrames: Bool {
        level > 0 || (thresholdExpires ?? -.infinity) > (lastUpdate ?? -.infinity)
    }

    mutating func strike(at now: TimeInterval, isRepeat: Bool) {
        advance(to: now)
        guard !isRepeat else { return }
        if recentPresses.count == Self.requiredPresses { recentPresses.removeFirst() }
        recentPresses.append(now)
    }

    mutating func advance(to now: TimeInterval) {
        guard let previous = lastUpdate else {
            lastUpdate = now
            return
        }
        guard now > previous else { return }
        lastUpdate = now

        // Within an event gap, the rolling count can cross the threshold only when a press expires.
        let elapsed = now - previous
        let above = max(0, min(now, thresholdExpires ?? previous) - previous)
        let waiting = min(above, max(0, Self.holdDuration - timeAboveThreshold))
        let below = max(0, elapsed - above)

        level = max(0, level - waiting / Self.fadeDuration)
        level = min(1, level + (above - waiting) / Self.riseDuration)
        level = max(0, level - below / Self.fadeDuration)
        // At exactly the threshold rate, a press and the oldest press's expiry coincide.
        timeAboveThreshold = below > Self.clockTolerance ? 0 : timeAboveThreshold + above
    }
}
