import CoreGraphics

@main
struct StripNavigatorTests {
    static func main() {
        typealias Key = StripNavigator.Key
        func press(_ nav: inout StripNavigator, _ key: Int64, _ flags: CGEventFlags = [],
                   isRepeat: Bool = false) -> StripNavigator.Outcome {
            nav.handle(keyCode: key, flags: flags, isRepeat: isRepeat)
        }
        // Real arrow keys always carry these two flags.
        let arrow: CGEventFlags = [.maskNumericPad, .maskSecondaryFn]

        var nav = StripNavigator(count: 3, mode: .overExpose)
        // Native Exposé keeps its keys until Down enters the row.
        for key in [Key.left, Key.right, Key.up, Key.returnKey, Key.escape, 0] {
            precondition(press(&nav, key) == .pass)
        }
        precondition(press(&nav, Key.down, arrow, isRepeat: true) == .pass)
        precondition(press(&nav, Key.down, arrow.union(.maskControl)) == .pass)
        precondition(nav.selection == nil)

        // Command may still be held from Command-Tab.
        precondition(press(&nav, Key.down, arrow.union(.maskCommand)) == .select(0))
        precondition(press(&nav, Key.left, arrow) == .swallow)
        precondition(press(&nav, Key.right, arrow) == .select(1))
        precondition(press(&nav, Key.right, arrow, isRepeat: true) == .select(2))
        precondition(press(&nav, Key.right, arrow) == .swallow)
        precondition(press(&nav, Key.down, arrow) == .swallow)
        precondition(press(&nav, Key.returnKey, isRepeat: true) == .swallow)
        precondition(press(&nav, Key.returnKey) == .activate(2))
        precondition(press(&nav, Key.enter) == .activate(2))
        precondition(press(&nav, Key.escape) == .pass)
        precondition(press(&nav, Key.down, arrow.union(.maskControl)) == .pass)
        precondition(press(&nav, 0) == .pass)
        precondition(press(&nav, Key.up, arrow) == .select(nil))
        precondition(press(&nav, Key.returnKey) == .pass)
        precondition(press(&nav, Key.tab) == .closeAndPass)

        // Opened from the menu: never hold on to someone's typing.
        var alone = StripNavigator(count: 2, mode: .standalone)
        precondition(alone.selection == 0)
        precondition(press(&alone, Key.right, arrow) == .select(1))
        precondition(press(&alone, 0) == .closeAndPass)
        precondition(press(&alone, Key.returnKey, .maskShift) == .closeAndPass)
        precondition(press(&alone, Key.escape) == .close)

        var empty = StripNavigator(count: 0, mode: .overExpose)
        precondition(press(&empty, Key.down, arrow) == .pass)
        print("StripNavigatorTests passed")
    }
}
