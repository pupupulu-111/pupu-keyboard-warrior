import AudioToolbox
import CoreAudio
import Foundation
import os

protocol PlaybackMonitor: AnyObject {
    var isPlaying: Bool { get }
    var onPlaybackChange: ((Bool) -> Void)? { get set }
    func start()
    func stop()
}

@available(macOS 14.2, *)
final class SystemAudioPlaybackMonitor: PlaybackMonitor {
    private static let system = AudioObjectID(kAudioObjectSystemObject)
    private static let outputSelectors = [kAudioHardwarePropertyDefaultOutputDevice, kAudioHardwarePropertyDefaultSystemOutputDevice]
    private static let quietDelay: DispatchTimeInterval = .milliseconds(600)

    private let queue = DispatchQueue(label: "local.pupu.keyboarddog.audio", qos: .utility)
    private let logger = Logger(subsystem: "local.pupu.keyboarddog", category: "SystemAudio")
    private var activity: DispatchSourceUserDataAdd?
    private var quietTimer: DispatchSourceTimer?
    private var quietDeadline: DispatchTime?
    private var routeListener: AudioObjectPropertyListenerBlock?
    private var subscribedOutputs: [AudioObjectPropertySelector] = []
    private var restartWork: DispatchWorkItem?
    private var tap: OutputTap?
    private var started = false
    private(set) var isPlaying = false
    var onPlaybackChange: ((Bool) -> Void)?

    func start() {
        guard !started else { return }
        started = true
        queue.async { [self] in beginListening() }
    }

    func stop() {
        guard started else { return }
        started = false
        isPlaying = false
        queue.async { [self] in endListening() }
    }

    private func beginListening() {
        let activity = DispatchSource.makeUserDataAddSource(queue: queue)
        activity.setEventHandler { [weak self] in self?.heardAudio() }
        activity.resume()
        self.activity = activity

        let timer = DispatchSource.makeTimerSource(queue: queue)
        timer.schedule(deadline: .distantFuture)
        timer.setEventHandler { [weak self] in self?.checkForSilence() }
        timer.resume()
        quietTimer = timer

        let listener: AudioObjectPropertyListenerBlock = { [weak self] _, _ in self?.outputChanged() }
        routeListener = listener
        for selector in Self.outputSelectors {
            var address = Self.property(selector)
            if AudioObjectAddPropertyListenerBlock(Self.system, &address, queue, listener) == noErr {
                subscribedOutputs.append(selector)
            }
        }
        openTap()
    }

    private func endListening() {
        restartWork?.cancel()
        restartWork = nil
        if let routeListener {
            for selector in subscribedOutputs {
                var address = Self.property(selector)
                AudioObjectRemovePropertyListenerBlock(Self.system, &address, queue, routeListener)
            }
        }
        routeListener = nil
        subscribedOutputs.removeAll()
        tap = nil
        activity?.cancel()
        activity = nil
        quietTimer?.cancel()
        quietTimer = nil
        quietDeadline = nil
    }

    private func outputChanged() {
        restartWork?.cancel()
        let work = DispatchWorkItem { [weak self] in self?.openTap() }
        restartWork = work
        queue.asyncAfter(deadline: .now() + .milliseconds(250), execute: work)
    }

    private func openTap() {
        guard let activity else { return }
        tap = nil
        let newTap = OutputTap()
        do {
            try newTap.start(activity: activity)
            tap = newTap
            logger.info("System output tap started")
        } catch {
            logger.error("System output tap failed: \(String(describing: error), privacy: .public)")
        }
    }

    private func heardAudio() {
        let wasQuiet = quietDeadline == nil
        let deadline = DispatchTime.now() + Self.quietDelay
        quietDeadline = deadline
        quietTimer?.schedule(deadline: deadline, leeway: .milliseconds(50))
        if wasQuiet { publish(isPlaying: true) }
    }

    private func checkForSilence() {
        guard let quietDeadline, DispatchTime.now() >= quietDeadline else { return }
        self.quietDeadline = nil
        publish(isPlaying: false)
    }

    private func publish(isPlaying: Bool) {
        DispatchQueue.main.async { [weak self] in
            guard let self, self.started, self.isPlaying != isPlaying else { return }
            self.isPlaying = isPlaying
            self.onPlaybackChange?(isPlaying)
        }
    }

    fileprivate static func property(_ selector: AudioObjectPropertySelector) -> AudioObjectPropertyAddress {
        AudioObjectPropertyAddress(mSelector: selector, mScope: kAudioObjectPropertyScopeGlobal, mElement: kAudioObjectPropertyElementMain)
    }
}

@available(macOS 14.2, *)
private final class OutputTap {
    private struct SetupError: Error {
        let operation: String
        let status: OSStatus
    }

    private var tapID = AudioObjectID(kAudioObjectUnknown)
    private var deviceID = AudioObjectID(kAudioObjectUnknown)
    private var ioProc: AudioDeviceIOProcID?
    private var running = false

    func start(activity: DispatchSourceUserDataAdd) throws {
        let description = CATapDescription(stereoGlobalTapButExcludeProcesses: [])
        description.name = "pupu键盘侠"
        description.isPrivate = true
        description.muteBehavior = .unmuted
        try check(AudioHardwareCreateProcessTap(description, &tapID), operation: "create output tap")

        var uid: Unmanaged<CFString>?
        var uidSize = UInt32(MemoryLayout.size(ofValue: uid))
        var address = SystemAudioPlaybackMonitor.property(kAudioTapPropertyUID)
        try check(AudioObjectGetPropertyData(tapID, &address, 0, nil, &uidSize, &uid), operation: "read tap identifier")
        guard let tapUID = uid?.takeRetainedValue() else {
            throw SetupError(operation: "missing tap identifier", status: kAudioHardwareBadObjectError)
        }
        var format = AudioStreamBasicDescription()
        var formatSize = UInt32(MemoryLayout.size(ofValue: format))
        address = SystemAudioPlaybackMonitor.property(kAudioTapPropertyFormat)
        try check(AudioObjectGetPropertyData(tapID, &address, 0, nil, &formatSize, &format), operation: "read tap format")
        guard format.mFormatID == kAudioFormatLinearPCM,
              format.mFormatFlags & kAudioFormatFlagIsFloat != 0,
              format.mBitsPerChannel == 32 else {
            throw SetupError(operation: "unsupported tap format", status: kAudioHardwareUnsupportedOperationError)
        }

        let configuration: [String: Any] = [
            kAudioAggregateDeviceNameKey: "pupu键盘侠 System Audio",
            kAudioAggregateDeviceUIDKey: UUID().uuidString,
            kAudioAggregateDeviceIsPrivateKey: 1,
            kAudioAggregateDeviceTapListKey: [[
                kAudioSubTapUIDKey: tapUID,
                kAudioSubTapDriftCompensationKey: 1
            ]]
        ]
        try check(AudioHardwareCreateAggregateDevice(configuration as CFDictionary, &deviceID), operation: "create private aggregate")

        // Core Audio serializes this IO block. Only the activity flag leaves the callback.
        var lastReport: UInt64 = 0
        try check(AudioDeviceCreateIOProcIDWithBlock(&ioProc, deviceID, nil) { _, input, _, _, _ in
            let now = DispatchTime.now().uptimeNanoseconds
            guard now - lastReport >= 80_000_000, Self.containsSound(input) else { return }
            lastReport = now
            activity.add(data: 1)
        }, operation: "register audio callback")
        try check(AudioDeviceStart(deviceID, ioProc), operation: "start audio callback")
        running = true
    }

    private static func containsSound(_ input: UnsafePointer<AudioBufferList>) -> Bool {
        for buffer in UnsafeMutableAudioBufferListPointer(UnsafeMutablePointer(mutating: input)) {
            guard let samples = buffer.mData?.assumingMemoryBound(to: Float.self) else { continue }
            let count = Int(buffer.mDataByteSize) / MemoryLayout<Float>.stride
            for index in 0..<count where abs(samples[index]) >= 0.0001 { return true }
        }
        return false
    }

    private func check(_ status: OSStatus, operation: String) throws {
        guard status == noErr else { throw SetupError(operation: operation, status: status) }
    }

    deinit {
        if let ioProc {
            if running { AudioDeviceStop(deviceID, ioProc) }
            AudioDeviceDestroyIOProcID(deviceID, ioProc)
        }
        if deviceID != kAudioObjectUnknown { AudioHardwareDestroyAggregateDevice(deviceID) }
        if tapID != kAudioObjectUnknown { AudioHardwareDestroyProcessTap(tapID) }
    }
}
