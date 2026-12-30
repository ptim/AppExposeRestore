import CoreGraphics
import Foundation

@main
struct ExposeTargetTests {
    static func main() {
        func windows(_ owners: pid_t..., x: CGFloat = 0) -> [ExposeTarget.Window] {
            owners.map { ExposeTarget.Window(id: Int($0), processID: $0, frame: CGRect(x: x, y: 0, width: 800, height: 600)) }
        }
        var now: TimeInterval = 100
        func step(_ target: inout ExposeTarget, _ list: [ExposeTarget.Window], after delay: TimeInterval = 0.016)
            -> ExposeTarget.Answer {
            now += delay
            return target.update(list, at: now)
        }
        func settle(_ target: inout ExposeTarget, _ list: [ExposeTarget.Window]) -> ExposeTarget.Answer {
            _ = step(&target, list)
            return step(&target, list, after: 0.11)
        }
        // App 1 was active and Command-Tab picked app 2, but the Dock is unreadable.
        var target = ExposeTarget(guess: 1, isReliable: false)
        for x in 0..<18 { precondition(step(&target, windows(1, 2, 3, x: CGFloat(x))) == .unknown) }
        precondition(target.initialOwners == [1, 2, 3])
        // Known as soon as the others go, although its windows still move.
        precondition(step(&target, windows(2, x: 50)) == .app(2))
        // Tab moves on to app 3, then to one without open windows.
        precondition(step(&target, windows(2, 3)) == .app(2))
        precondition(step(&target, windows(3)) == .app(3))
        precondition(step(&target, []) == .app(3))
        precondition(settle(&target, []) == .none)

        // Nothing shown: app 1 had windows, so this cannot be app 1.
        var other = ExposeTarget(guess: 1, isReliable: false)
        _ = step(&other, windows(1, 3))
        precondition(step(&other, []) == .unknown)
        precondition(settle(&other, []) == .none)
        // Only app 1 had windows: they may still be on their way out.
        var lone = ExposeTarget(guess: 1, isReliable: false)
        for x in 0..<18 { precondition(step(&lone, windows(1, x: CGFloat(x))) == .unknown) }
        precondition(settle(&lone, []) == .none)
        var stays = ExposeTarget(guess: 1, isReliable: false)
        precondition(settle(&stays, windows(1)) == .app(1))
        // App 1 had only minimized windows, so it can be.
        var same = ExposeTarget(guess: 1, isReliable: false)
        _ = step(&same, windows(3))
        precondition(settle(&same, []) == .app(1))

        // A readable Dock answers at once, and what is shown still corrects it.
        var reliable = ExposeTarget(guess: 1, isReliable: true)
        precondition(step(&reliable, windows(1, 2)) == .app(1))
        precondition(settle(&reliable, []) == .app(1))
        precondition(settle(&reliable, windows(2)) == .app(2))

        // Several apps stay on screen: use the guess after a second.
        var stuck = ExposeTarget(guess: 1, isReliable: false)
        precondition(settle(&stuck, windows(1, 2)) == .unknown)
        precondition(step(&stuck, windows(1, 2), after: 1) == .app(1))
        print("ExposeTargetTests passed")
    }
}
