import CoreGraphics
import Foundation

/// Works out whose windows App Exposé is showing. About 0.3 seconds after it
/// opens, every other app's windows leave the screen. This needs no permission
/// and also notices when App Exposé moves on to another app. `ExposeMotion`
/// usually knows sooner.
struct ExposeTarget {
    struct Window: Equatable {
        let id: Int
        let processID: pid_t
        let frame: CGRect
    }

    enum Answer: Equatable {
        case unknown
        case app(pid_t)
        /// App Exposé shows no windows, and whose they would be is not known.
        case none
    }

    private let guess: pid_t?
    private let guessIsReliable: Bool
    /// Apps that had windows on screen when App Exposé opened.
    private(set) var initialOwners: Set<pid_t>?
    private var openedAt: TimeInterval = 0
    private var lastWindows: [Window]?
    private var steadySince: TimeInterval = 0
    private var confirmed: pid_t?
    private var motion: ExposeMotion.Answer = .unclear
    private var motionChecks = 0
    private let resting: [Window]
    private let screens: [CGRect]

    /// - Parameter guess: the app that was active or picked in Command-Tab. It is
    ///   reliable if Command-Tab could be read.
    init(guess: pid_t?, isReliable: Bool, resting: [Window] = [], screens: [CGRect] = []) {
        self.guess = guess
        self.resting = resting
        self.screens = screens
        guessIsReliable = isReliable
    }

    mutating func update(_ windows: [Window], at now: TimeInterval) -> Answer {
        let owners = Set(windows.map(\.processID))
        if initialOwners == nil {
            initialOwners = owners
            openedAt = now
        }
        if windows != lastWindows { steadySince = now }
        lastWindows = windows
        // The others have gone, so there is no need to wait for the animation.
        if owners.count == 1, let initialOwners, initialOwners.count > 1 {
            confirmed = owners.first
            return answer(confirmed)
        }
        followMotion(windows)
        let early = earlyAnswer
        // Otherwise the last windows may still be about to go.
        guard now - steadySince >= 0.1 else { return early }

        if owners.count == 1 {
            confirmed = owners.first
        } else if owners.isEmpty {
            if confirmed != nil { return .none }
            if guessIsReliable { return answer(guess) }
            if hasClearMotion, motion == .none { return .none }
            // The guess had windows, which would be showing if it were right.
            return guess.map { initialOwners?.contains($0) == true } == true ? .none : answer(guess)
        }
        if confirmed != nil { return answer(confirmed) }
        return now - openedAt >= 1 ? answer(guess) : early
    }

    /// The same answer twice in a row counts, and is then kept until App Exposé
    /// has settled.
    private var hasClearMotion: Bool { motionChecks >= 2 && motion != .unclear }

    private mutating func followMotion(_ windows: [Window]) {
        guard !hasClearMotion, confirmed == nil, !guessIsReliable else { return }
        let next = ExposeMotion.answer(resting: resting, now: windows, screens: screens)
        motionChecks = next == motion ? motionChecks + 1 : 1
        motion = next
    }

    private var earlyAnswer: Answer {
        if confirmed != nil { return answer(confirmed) }
        if guessIsReliable { return answer(guess) }
        guard hasClearMotion else { return .unknown }
        switch motion {
        case .app(let processID): return .app(processID)
        case .none: return .none
        case .unclear: return .unknown
        }
    }

    private func answer(_ processID: pid_t?) -> Answer { processID.map(Answer.app) ?? .unknown }
}
