import AppKit

@main
struct StripAppearanceTests {
    static func main() {
        _ = NSApplication.shared
        let wide = StripAppearance.thumbnailFrame(window: CGSize(width: 1600, height: 1000), midX: 500)
        precondition(wide.size == NSSize(width: 120, height: 75) && wide.midX == 500)
        let tall = StripAppearance.thumbnailFrame(window: CGSize(width: 500, height: 1000), midX: 500)
        precondition(tall.height == 75 && tall.width == 38 && tall.midY == wide.midY)
        precondition(StripAppearance.thumbnailFrame(window: nil, midX: 0).width == 120)

        let long = String(repeating: "Long title ", count: 20)
        precondition(StripAppearance.title(long, midX: 500).frame.width <= StripAppearance.titleWidth)
        for midX in [CGFloat(107), 893] {
            let pill = StripAppearance.selectedTitle(long, midX: midX, rowWidth: 1000).frame
            precondition(pill.minX >= 0 && pill.maxX <= 1000)
        }
        precondition(StripAppearance.selectedTitle("Short", midX: 500, rowWidth: 1000).frame.midX == 500)
        print("StripAppearanceTests passed")
    }
}
