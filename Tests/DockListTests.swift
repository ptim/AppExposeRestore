import CoreGraphics

@main
struct DockListTests {
    static func main() {
        let screen: ClosedRange<CGFloat> = 0...1512
        let bottom = CGSize(width: 1300, height: 84)
        precondition(DockList.height(position: CGPoint(x: 100, y: 890), size: bottom, screenX: screen) == 84)
        // Still sliding in from below the screen.
        precondition(DockList.height(position: CGPoint(x: 100, y: 990), size: bottom, screenX: screen) == 84)
        // On another display, or at the side of this one.
        precondition(DockList.height(position: CGPoint(x: 1700, y: 890), size: bottom, screenX: screen) == 0)
        precondition(DockList.height(position: CGPoint(x: 0, y: 100),
                                     size: CGSize(width: 84, height: 800), screenX: screen) == 0)

        func arrange(_ titles: [String], _ dock: [String]) -> [String] {
            DockList.arrange(titles, dockTitles: dock).map { "\($0.index):\($0.title)" }
        }
        let tabs = ["New tab - Brave – P", "New tab - Brave – P", "Restore - Brave – P", "New tab - Brave – P"]
        precondition(arrange(tabs, ["Vault", "New tab", "Restore", "New tab", "New tab"]) ==
                     ["0:New tab", "2:Restore", "1:New tab", "3:New tab"])
        // An exact title wins over one that only starts the same way.
        precondition(arrange(["Notes - Old", "Notes"], ["Notes"]) == ["1:Notes", "0:Notes - Old"])
        precondition(arrange(["Newton"], ["New", ""]) == ["0:Newton"])
        precondition(arrange(["A", "B"], []) == ["0:A", "1:B"])
        // Invisible characters, odd spacing, and a title that changed at the end.
        precondition(arrange(["A\u{200B} B\u{00A0} C - App"], ["A B C"]) == ["0:A B C"])
        precondition(arrange(["Other - App", "A long enough page title, part 2 - App"],
                             ["A long enough page title, part 1"]) ==
                     ["1:A long enough page title, part 1", "0:Other - App"])
        // A similar title must not take a window from its exact match.
        precondition(arrange(["A long enough page title, part 2"],
                             ["A long enough page title, part 1", "A long enough page title, part 2"]) ==
                     ["0:A long enough page title, part 2"])
        precondition(DockList.estimatedHeight(orientation: nil, tileSize: nil) == 84)
        precondition(DockList.estimatedHeight(orientation: "bottom", tileSize: 40) == 60)
        precondition(DockList.estimatedHeight(orientation: "left", tileSize: 40) == 0)
        print("DockListTests passed")
    }
}
