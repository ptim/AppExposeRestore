import CoreGraphics

/// Tells whose windows App Exposé will show from the first moments of its opening
/// animation. Windows of every other app shrink in step toward the middle of the
/// screen, to a height of about 134 points; the chosen app's go to their places.
/// Measured on macOS 27.3. `ExposeTarget` still checks the answer when the other
/// windows have gone, so an unrecognized or changed animation only costs time.
enum ExposeMotion {
    enum Answer: Equatable {
        case unclear
        case app(pid_t)
        /// Every window is leaving.
        case none
    }

    private static let finalHeight: CGFloat = 134

    /// - Parameters:
    ///   - resting: the windows just before App Exposé opened.
    ///   - screens: the displays' frames, in the windows' coordinates.
    static func answer(resting: [ExposeTarget.Window], now windows: [ExposeTarget.Window], screens: [CGRect]) -> Answer {
        let before = Dictionary(resting.map { ($0.id, $0.frame) }, uniquingKeysWith: { first, _ in first })
        var moves: [(owner: pid_t, start: CGRect, now: CGRect, progress: CGFloat)] = []
        for window in windows {
            // A window as small as the leaving ones end up says nothing.
            guard let start = before[window.id], start.height > finalHeight * 1.5 else { continue }
            let progress = (1 - window.frame.height / start.height) / (1 - finalHeight / start.height)
            moves.append((window.processID, start, window.frame, progress))
        }
        // The leaving windows shrink the most, so they show how far along it is.
        guard Set(moves.map(\.owner)).count > 1, let progress = moves.map(\.progress).max(),
              progress > 0.3 else { return .unclear }

        var leaving: Set<pid_t> = []
        var staying: Set<pid_t> = []
        for move in moves {
            let start = CGPoint(x: move.start.midX, y: move.start.midY)
            guard let screen = screens.first(where: { $0.contains(start) }) else { return .unclear }
            let expected = CGPoint(x: start.x + (screen.midX - start.x) * progress,
                                   y: start.y + (screen.midY - start.y) * progress)
            let inStep = move.progress > progress * 0.93 &&
                abs(move.now.midX - expected.x) < 6 && abs(move.now.midY - expected.y) < 6
            if inStep { leaving.insert(move.owner) } else { staying.insert(move.owner) }
        }
        guard leaving.isDisjoint(with: staying), !leaving.isEmpty else { return .unclear }
        if staying.isEmpty { return .none }
        return staying.count == 1 ? .app(staying.first!) : .unclear
    }
}
