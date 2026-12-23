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
        print("DockListTests passed")
    }
}
