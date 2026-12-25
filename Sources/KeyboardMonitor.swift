import AppKit
import CoreGraphics

/// The tap reads physical key codes and the system's repeat flag for animation.
final class KeyboardMonitor {
    private var tap: CFMachPort?
    private var source: CFRunLoopSource?
    private let processID = Int64(ProcessInfo.processInfo.processIdentifier)
    var onPress: ((UInt16, Bool) -> Void)?

    var isActive: Bool {
        guard let tap, CFMachPortIsValid(tap) else { return false }
        return CGEvent.tapIsEnabled(tap: tap)
    }

    @discardableResult
    func refresh() -> Bool {
        guard CGPreflightListenEventAccess() else {
            stop()
            return false
        }
        if let tap, CFMachPortIsValid(tap) {
            if !isActive { CGEvent.tapEnable(tap: tap, enable: true) }
            return isActive
        }

        stop()
        let mask: CGEventMask = 1 << CGEventType.keyDown.rawValue
        guard let newTap = CGEvent.tapCreate(
            tap: .cgSessionEventTap,
            place: .tailAppendEventTap,
            options: .listenOnly,
            eventsOfInterest: mask,
            callback: { _, type, event, context in
                if type == .keyDown, let context,
                   let keyCode = UInt16(exactly: event.getIntegerValueField(.keyboardEventKeycode)) {
                    let monitor = Unmanaged<KeyboardMonitor>.fromOpaque(context).takeUnretainedValue()
                    let target = event.getIntegerValueField(.eventTargetUnixProcessID)
                    // AppKit handles events delivered to this app, regardless of tap status.
                    if target != monitor.processID,
                       target != 0 || !NSApp.isActive {
                        let isRepeat = event.getIntegerValueField(.keyboardEventAutorepeat) != 0
                        monitor.onPress?(keyCode, isRepeat)
                    }
                }
                return Unmanaged.passUnretained(event)
            },
            userInfo: Unmanaged.passUnretained(self).toOpaque()
        ), let newSource = CFMachPortCreateRunLoopSource(nil, newTap, 0) else { return false }

        tap = newTap
        source = newSource
        CFRunLoopAddSource(CFRunLoopGetMain(), newSource, .commonModes)
        CGEvent.tapEnable(tap: newTap, enable: true)
        return isActive
    }

    func stop() {
        if let source { CFRunLoopRemoveSource(CFRunLoopGetMain(), source, .commonModes) }
        if let tap { CFMachPortInvalidate(tap) }
        source = nil
        tap = nil
    }

    deinit { stop() }
}
