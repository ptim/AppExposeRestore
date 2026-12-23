import CoreGraphics
import Foundation

/// Receives key presses only between `start` and `stop`, which is only while the
/// strip is on screen. No tap exists otherwise. Keys are never stored or logged.
final class KeyboardCapture {
    /// Return true to swallow the key. Runs on the main thread and must be quick,
    /// because the whole system waits for the answer.
    typealias Handler = (_ keyCode: Int64, _ flags: CGEventFlags, _ isRepeat: Bool) -> Bool

    private var tap: CFMachPort?
    private var source: CFRunLoopSource?
    private var handler: Handler?

    deinit { stop() }

    @discardableResult
    func start(_ handler: @escaping Handler) -> Bool {
        stop()
        let callback: CGEventTapCallBack = { _, type, event, context in
            guard let context else { return Unmanaged.passUnretained(event) }
            let capture = Unmanaged<KeyboardCapture>.fromOpaque(context).takeUnretainedValue()
            return capture.receive(type, event) ? nil : Unmanaged.passUnretained(event)
        }
        guard let tap = CGEvent.tapCreate(
            tap: .cgSessionEventTap, place: .headInsertEventTap, options: .defaultTap,
            eventsOfInterest: CGEventMask(1) << CGEventType.keyDown.rawValue,
            callback: callback, userInfo: Unmanaged.passUnretained(self).toOpaque()
        ) else {
            RestoreTrace.mark("keyboard capture unavailable")
            return false
        }
        let source = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, tap, 0)
        CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
        CGEvent.tapEnable(tap: tap, enable: true)
        self.tap = tap
        self.source = source
        self.handler = handler
        RestoreTrace.mark("keyboard capture started")
        return true
    }

    func stop() {
        handler = nil
        guard let tap else { return }
        CGEvent.tapEnable(tap: tap, enable: false)
        if let source { CFRunLoopRemoveSource(CFRunLoopGetMain(), source, .commonModes) }
        CFMachPortInvalidate(tap)
        self.tap = nil
        source = nil
        RestoreTrace.mark("keyboard capture stopped")
    }

    private func receive(_ type: CGEventType, _ event: CGEvent) -> Bool {
        if type == .tapDisabledByTimeout {
            if let tap { CGEvent.tapEnable(tap: tap, enable: true) }
            return false
        }
        guard type == .keyDown, let handler else { return false }
        return handler(event.getIntegerValueField(.keyboardEventKeycode), event.flags,
                       event.getIntegerValueField(.keyboardEventAutorepeat) != 0)
    }
}
