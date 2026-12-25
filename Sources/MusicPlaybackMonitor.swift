import AppKit
import Carbon

final class MusicPlaybackMonitor: PlaybackMonitor {
    private static let bundleIdentifier = "com.apple.Music"
    // Music's scripting dictionary defines 'pPlS' as player state and 'kPSP' as playing.
    private static let playerState: DescType = 0x70506C53
    private static let playing: OSType = 0x6B505350

    private let queryQueue = DispatchQueue(label: "local.pupu.keyboarddog.music", qos: .utility)
    private var timer: Timer?
    private var queryInProgress = false
    private(set) var isPlaying = false
    var onPlaybackChange: ((Bool) -> Void)?

    func start() {
        guard timer == nil else { return }
        let timer = Timer(timeInterval: 1, repeats: true) { [weak self] _ in self?.refresh() }
        timer.tolerance = 0.15
        self.timer = timer
        RunLoop.main.add(timer, forMode: .common)
        refresh()
    }

    func stop() {
        timer?.invalidate()
        timer = nil
    }

    private func refresh() {
        guard let app = NSRunningApplication.runningApplications(withBundleIdentifier: Self.bundleIdentifier)
            .first(where: { $0.isFinishedLaunching && !$0.isTerminated }) else {
            update(isPlaying: false)
            return
        }
        guard !queryInProgress else { return }
        queryInProgress = true
        let pid = app.processIdentifier
        queryQueue.async { [self] in
            let isPlaying = Self.readPlaybackState(processIdentifier: pid)
            DispatchQueue.main.async { [weak self] in
                guard let self else { return }
                self.queryInProgress = false
                guard self.timer != nil else { return }
                self.update(isPlaying: isPlaying && NSRunningApplication(processIdentifier: pid)?.isTerminated == false)
            }
        }
    }

    private func update(isPlaying: Bool) {
        guard self.isPlaying != isPlaying else { return }
        self.isPlaying = isPlaying
        onPlaybackChange?(isPlaying)
    }

    private static func readPlaybackState(processIdentifier: pid_t) -> Bool {
        // Address the running process directly so the query cannot launch Music.
        let target = NSAppleEventDescriptor(processIdentifier: processIdentifier)
        let property = NSAppleEventDescriptor.record()
        property.setDescriptor(NSAppleEventDescriptor(typeCode: DescType(cProperty)), forKeyword: AEKeyword(keyAEDesiredClass))
        property.setDescriptor(NSAppleEventDescriptor(enumCode: OSType(formPropertyID)), forKeyword: AEKeyword(keyAEKeyForm))
        property.setDescriptor(NSAppleEventDescriptor(typeCode: playerState), forKeyword: AEKeyword(keyAEKeyData))
        property.setDescriptor(.null(), forKeyword: AEKeyword(keyAEContainer))
        guard let specifier = property.coerce(toDescriptorType: DescType(typeObjectSpecifier)) else { return false }

        let event = NSAppleEventDescriptor(
            eventClass: AEEventClass(kAECoreSuite), eventID: AEEventID(kAEGetData),
            targetDescriptor: target, returnID: AEReturnID(kAutoGenerateReturnID),
            transactionID: AETransactionID(kAnyTransactionID)
        )
        event.setParam(specifier, forKeyword: AEKeyword(keyDirectObject))
        let reply = try? event.sendEvent(options: [.waitForReply, .canInteract], timeout: 2)
        return reply?.paramDescriptor(forKeyword: AEKeyword(keyDirectObject))?.enumCodeValue == playing
    }
}
