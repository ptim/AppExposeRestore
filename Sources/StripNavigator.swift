import Carbon.HIToolbox

/// Pure keyboard state machine for the strip. It has no access to the event
/// system, so every rule about which keys are claimed can be unit tested.
struct StripNavigator {
    enum Mode {
        /// Drawn over native App Exposé, which keeps every key we do not claim.
        case overExpose
        /// Opened from the menu.
        case standalone
    }

    enum Outcome: Equatable {
        case ignore          // nothing changes
        case select(Int?)    // highlight changed (nil = back to Exposé)
        case activate(Int)   // restore this window
        case close
    }

    enum Key: Int, CaseIterable {
        case down, up, left, right, returnKey, enter, escape

        var code: Int {
            switch self {
            case .down: return kVK_DownArrow
            case .up: return kVK_UpArrow
            case .left: return kVK_LeftArrow
            case .right: return kVK_RightArrow
            case .returnKey: return kVK_Return
            case .enter: return kVK_ANSI_KeypadEnter
            case .escape: return kVK_Escape
            }
        }
    }

    let count: Int
    let mode: Mode
    private(set) var selection: Int?

    init(count: Int, mode: Mode) {
        self.count = count
        self.mode = mode
        selection = mode == .standalone && count > 0 ? 0 : nil
    }

    /// Claimed keys never reach App Exposé or another app, so claim only those
    /// that do something now. App Exposé handles Escape itself.
    var claimedKeys: Set<Key> {
        guard count > 0 else { return [] }
        guard selection != nil else { return [.down] }
        let keys: Set<Key> = [.down, .up, .left, .right, .returnKey, .enter]
        return mode == .standalone ? keys.union([.escape]) : keys
    }

    mutating func handle(_ key: Key) -> Outcome {
        guard claimedKeys.contains(key) else { return .ignore }
        guard let current = selection else {
            selection = 0
            return .select(0)
        }
        switch key {
        case .left, .right:
            let next = min(max(current + (key == .right ? 1 : -1), 0), count - 1)
            guard next != current else { return .ignore }
            selection = next
            return .select(next)
        case .up:
            guard mode == .overExpose else { return .ignore }
            selection = nil
            return .select(nil)
        case .down: return .ignore
        case .returnKey, .enter: return .activate(current)
        case .escape: return .close
        }
    }
}
