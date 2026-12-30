@main
struct StripNavigatorTests {
    static func main() {
        var nav = StripNavigator(count: 3, mode: .overExpose)
        // Native Exposé keeps its keys until Down enters the row.
        precondition(nav.claimedKeys == [.down])
        for key in StripNavigator.Key.allCases where key != .down { precondition(nav.handle(key) == .ignore) }
        precondition(nav.selection == nil)

        precondition(nav.handle(.down) == .select(0))
        precondition(nav.claimedKeys == [.down, .up, .left, .right, .returnKey, .enter])
        precondition(nav.handle(.left) == .ignore)
        precondition(nav.handle(.right) == .select(1))
        precondition(nav.handle(.right) == .select(2))
        precondition(nav.handle(.right) == .ignore)
        precondition(nav.handle(.down) == .ignore)
        precondition(nav.handle(.returnKey) == .activate(2))
        precondition(nav.handle(.enter) == .activate(2))
        precondition(nav.handle(.escape) == .ignore)
        precondition(nav.handle(.up) == .select(nil))
        precondition(nav.claimedKeys == [.down])
        precondition(nav.handle(.returnKey) == .ignore)

        var alone = StripNavigator(count: 2, mode: .standalone)
        precondition(alone.selection == 0 && alone.claimedKeys.contains(.escape))
        precondition(alone.handle(.right) == .select(1))
        precondition(alone.handle(.up) == .ignore)
        precondition(alone.handle(.escape) == .close)

        var empty = StripNavigator(count: 0, mode: .overExpose)
        precondition(empty.claimedKeys.isEmpty && empty.handle(.down) == .ignore)
        precondition(Set(StripNavigator.Key.allCases.map(\.code)).count == StripNavigator.Key.allCases.count)
        print("StripNavigatorTests passed")
    }
}
