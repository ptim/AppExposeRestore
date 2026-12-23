import CoreGraphics

/// Pure keyboard state machine for the strip. It has no access to the event
/// system, so every rule about which keys are swallowed can be unit tested.
struct StripNavigator {
    enum Mode {
        /// Drawn over native App Exposé: Dock keeps every key we do not use.
        case overExpose
        /// Opened from the menu: any unrelated key closes the strip.
        case standalone
    }

    enum Outcome: Equatable {
        case pass            // deliver the key to the system untouched
        case swallow         // ours, but nothing changes
        case select(Int?)    // ours, highlight changed (nil = back to Exposé)
        case activate(Int)   // ours, restore this window
        case close           // ours, close the strip
        case closeAndPass    // not ours: close the strip and deliver the key
    }

    enum Key {
        static let returnKey: Int64 = 36
        static let tab: Int64 = 48
        static let escape: Int64 = 53
        static let enter: Int64 = 76
        static let left: Int64 = 123
        static let right: Int64 = 124
        static let down: Int64 = 125
        static let up: Int64 = 126
    }

    let count: Int
    let mode: Mode
    private(set) var selection: Int?

    init(count: Int, mode: Mode) {
        self.count = count
        self.mode = mode
        selection = mode == .standalone && count > 0 ? 0 : nil
    }

    mutating func handle(keyCode: Int64, flags: CGEventFlags, isRepeat: Bool) -> Outcome {
        guard count > 0 else { return .pass }
        // Command may still be held after Command-Tab. Any other modifier means
        // a different shortcut, such as Control-Down to leave App Exposé.
        guard flags.isDisjoint(with: [.maskControl, .maskAlternate, .maskShift]) else {
            return unrelated()
        }
        // Switching apps inside App Exposé makes the listed windows stale.
        if keyCode == Key.tab { return .closeAndPass }

        guard let current = selection else {
            // A repeat is still the key press that opened App Exposé.
            guard keyCode == Key.down, !isRepeat else { return .pass }
            selection = 0
            return .select(0)
        }
        switch keyCode {
        case Key.left, Key.right:
            let next = min(max(current + (keyCode == Key.right ? 1 : -1), 0), count - 1)
            guard next != current else { return .swallow }
            selection = next
            return .select(next)
        case Key.up:
            guard mode == .overExpose, !isRepeat else { return .swallow }
            selection = nil
            return .select(nil)
        case Key.down:
            return .swallow
        case Key.returnKey, Key.enter:
            return isRepeat ? .swallow : .activate(current)
        case Key.escape:
            return mode == .standalone ? .close : .pass
        default:
            return unrelated()
        }
    }

    private func unrelated() -> Outcome { mode == .standalone ? .closeAndPass : .pass }
}
