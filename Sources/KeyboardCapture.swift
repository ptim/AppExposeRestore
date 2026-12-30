import Carbon.HIToolbox
import Foundation

/// Claims a few keys as system-wide shortcuts while the strip is on screen.
/// macOS reports only those keys, so the app never sees anyone's typing. This
/// needs no permission, unlike an event tap, which macOS 27.3 also keeps from
/// seeing App Exposé's keys unless the app may control everything.
final class KeyboardCapture {
    typealias Key = StripNavigator.Key

    private static let signature: OSType = 0x4145_5250 // "AERP"
    private var eventHandler: EventHandlerRef?
    private var registered: [Key: [EventHotKeyRef]] = [:]
    private var waiting: Set<Key> = []
    private var releaseTimer: Timer?
    private var onKey: ((Key) -> Void)?

    deinit { stop() }

    @discardableResult
    func start(_ keys: Set<Key>, onKey: @escaping (Key) -> Void) -> Bool {
        stop()
        var pressed = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        let status = InstallEventHandler(GetApplicationEventTarget(), { _, event, context in
            guard let event, let context else { return OSStatus(eventNotHandledErr) }
            let capture = Unmanaged<KeyboardCapture>.fromOpaque(context).takeUnretainedValue()
            return capture.receive(event) ? noErr : OSStatus(eventNotHandledErr)
        }, 1, &pressed, Unmanaged.passUnretained(self).toOpaque(), &eventHandler)
        guard status == noErr else {
            RestoreTrace.mark("keyboard capture unavailable")
            return false
        }
        self.onKey = onKey
        update(keys)
        guard !registered.isEmpty || !waiting.isEmpty else {
            stop()
            RestoreTrace.mark("keyboard capture unavailable")
            return false
        }
        RestoreTrace.mark("keyboard capture started")
        return true
    }

    /// Claims exactly these keys and gives back the others.
    func update(_ keys: Set<Key>) {
        guard eventHandler != nil else { return }
        for key in Set(registered.keys).subtracting(keys) { release(key) }
        waiting.formIntersection(keys)
        for key in keys where registered[key] == nil {
            // Still held from opening App Exposé: that press is not for the strip.
            if CGEventSource.keyState(.combinedSessionState, key: CGKeyCode(key.code)) {
                waiting.insert(key)
            } else {
                register(key)
            }
        }
        scheduleReleaseCheck()
    }

    func stop() {
        releaseTimer?.invalidate()
        releaseTimer = nil
        waiting = []
        onKey = nil
        for key in Array(registered.keys) { release(key) }
        guard let eventHandler else { return }
        RemoveEventHandler(eventHandler)
        self.eventHandler = nil
        RestoreTrace.mark("keyboard capture stopped")
    }

    private func scheduleReleaseCheck() {
        guard !waiting.isEmpty else {
            releaseTimer?.invalidate()
            releaseTimer = nil
            return
        }
        guard releaseTimer == nil else { return }
        let timer = Timer(timeInterval: 0.02, repeats: true) { [weak self] _ in
            guard let self else { return }
            for key in self.waiting
            where !CGEventSource.keyState(.combinedSessionState, key: CGKeyCode(key.code)) {
                self.waiting.remove(key)
                self.register(key)
            }
            self.scheduleReleaseCheck()
        }
        RunLoop.main.add(timer, forMode: .common)
        releaseTimer = timer
    }

    private func register(_ key: Key) {
        // Command may still be held after Command-Tab.
        registered[key] = [0, cmdKey].compactMap { modifiers in
            var reference: EventHotKeyRef?
            let id = EventHotKeyID(signature: Self.signature, id: UInt32(key.rawValue))
            let status = RegisterEventHotKey(UInt32(key.code), UInt32(modifiers), id,
                                             GetApplicationEventTarget(), 0, &reference)
            return status == noErr ? reference : nil
        }
        if registered[key]?.isEmpty == true { registered[key] = nil }
    }

    private func release(_ key: Key) {
        registered.removeValue(forKey: key)?.forEach { UnregisterEventHotKey($0) }
    }

    private func receive(_ event: EventRef) -> Bool {
        var id = EventHotKeyID()
        guard GetEventParameter(event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID),
                                nil, MemoryLayout<EventHotKeyID>.size, nil, &id) == noErr,
              id.signature == Self.signature, let key = Key(rawValue: Int(id.id)) else { return false }
        onKey?(key)
        return true
    }
}
