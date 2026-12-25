import CoreFoundation

struct MusicMotion {
    struct Note {
        let variant: Int
        let start: CFTimeInterval
    }

    static let noteLifetime: CFTimeInterval = 1.55
    private static let noteInterval: CFTimeInterval = 0.72
    private static let headphonesFadeDuration: CFTimeInterval = 0.24

    private var nextNoteAt: CFTimeInterval?
    private var fadeHeadphonesAt: CFTimeInterval?
    private var nextVariant = 0
    private(set) var notes: [Note] = []

    var needsFrames: Bool { nextNoteAt != nil || fadeHeadphonesAt != nil }

    mutating func setPlaying(_ isPlaying: Bool, at now: CFTimeInterval) {
        guard isPlaying != (nextNoteAt != nil) else { return }
        if isPlaying {
            nextNoteAt = now
            fadeHeadphonesAt = nil
        } else {
            nextNoteAt = nil
            fadeHeadphonesAt = notes.last.map { max(now, $0.start + Self.noteLifetime) } ?? now
        }
        advance(to: now)
    }

    mutating func advance(to now: CFTimeInterval) {
        notes.removeAll { now - $0.start >= Self.noteLifetime }
        if let nextNoteAt, now >= nextNoteAt {
            notes.append(Note(variant: nextVariant, start: now))
            nextVariant = 1 - nextVariant
            self.nextNoteAt = now + Self.noteInterval
        }
        if let fadeHeadphonesAt, now >= fadeHeadphonesAt + Self.headphonesFadeDuration {
            self.fadeHeadphonesAt = nil
        }
    }

    func headphonesOpacity(at now: CFTimeInterval) -> Double {
        if nextNoteAt != nil { return 1 }
        guard let fadeHeadphonesAt else { return 0 }
        return min(1, max(0, 1 - (now - fadeHeadphonesAt) / Self.headphonesFadeDuration))
    }
}
