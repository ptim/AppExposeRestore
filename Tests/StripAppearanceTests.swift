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

        let cards = [NSRect(x: 400, y: 3, width: 100, height: 29), NSRect(x: 520, y: 51, width: 132, height: 87)]
        let tray = StripAppearance.trayFrame(around: cards, width: 1000)
        precondition(tray.minX == 388 && tray.maxX == 664 && tray.height == StripAppearance.height + 6)
        let crowded = StripAppearance.trayFrame(around: [NSRect(x: 4, y: 0, width: 3000, height: 50)], width: 1000)
        precondition(crowded.minX == 8 && crowded.maxX == 992)
        precondition(StripAppearance.trayFrame(around: [], width: 1000) == .zero)
        print("StripAppearanceTests passed")
    }
}
