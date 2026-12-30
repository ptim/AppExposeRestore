import AppKit
import ApplicationServices

/// Reads the Dock's own list: its height, and its minimized windows. App Exposé
/// shows minimized windows in the Dock's order and with the Dock's titles.
enum DockList {
    struct Entry: Equatable {
        let index: Int
        let title: String
    }

    /// From macOS 27.3, Accessibility can be allowed for chosen apps only, and
    /// macOS then always refuses the Dock.
    static var isReadable: Bool { list() != nil }

    /// Height of a Dock at the bottom of this screen, otherwise 0. App Exposé
    /// reveals an automatically hidden Dock, which `visibleFrame` ignores.
    /// While the Dock cannot be measured, this estimates from its settings.
    static func height(on screen: NSScreen) -> CGFloat {
        guard let list = list(),
              let origin = value(list, kAXPositionAttribute), CFGetTypeID(origin) == AXValueGetTypeID(),
              let extent = value(list, kAXSizeAttribute), CFGetTypeID(extent) == AXValueGetTypeID()
        else { return configuredHeight() }
        var position = CGPoint.zero
        var size = CGSize.zero
        guard AXValueGetValue(origin as! AXValue, .cgPoint, &position),
              AXValueGetValue(extent as! AXValue, .cgSize, &size),
              size.width > 0, size.height > 0 else { return configuredHeight() }
        return height(position: position, size: size, screenX: screen.frame.minX...screen.frame.maxX)
    }

    /// Only the size is used vertically: the Dock may still be sliding in.
    static func height(position: CGPoint, size: CGSize, screenX: ClosedRange<CGFloat>) -> CGFloat {
        guard size.width > size.height, screenX.contains(position.x + size.width / 2) else { return 0 }
        return size.height
    }

    private static func configuredHeight() -> CGFloat {
        let settings = UserDefaults(suiteName: "com.apple.dock")
        return estimatedHeight(orientation: settings?.string(forKey: "orientation"),
                               tileSize: settings?.object(forKey: "tilesize") as? Double)
    }

    /// The Dock is its icons plus a margin: 84 points at the default size of 64.
    static func estimatedHeight(orientation: String?, tileSize: Double?) -> CGFloat {
        guard orientation == nil || orientation == "bottom" else { return 0 }
        return CGFloat(tileSize ?? 64) + 20
    }

    /// Titles of every app's minimized windows. Empty if windows minimize into
    /// their app's icon.
    static func minimizedTitles() -> [String] {
        guard let list = list() else { return [] }
        return (value(list, kAXChildrenAttribute) as? [AXUIElement] ?? []).compactMap { item in
            guard value(item, kAXSubroleAttribute) as? String == kAXMinimizedWindowDockItemSubrole as String
            else { return nil }
            return value(item, kAXTitleAttribute) as? String
        }
    }

    /// Puts one app's windows in the Dock's order, using its shorter titles.
    /// Windows the Dock does not list keep their order and title, at the end.
    static func arrange(_ titles: [String], dockTitles: [String]) -> [Entry] {
        let names = titles.map(normalized)
        let dockNames = dockTitles.map(normalized)
        var windowFor: [Int: Int] = [:]
        // The best matches claim their windows first, whatever the Dock's order.
        for matches in [isSame, isShortened, isSimilar] {
            for (item, dockName) in dockNames.enumerated() where windowFor[item] == nil && !dockName.isEmpty {
                let taken = Set(windowFor.values)
                windowFor[item] = names.indices.first { !taken.contains($0) && matches(names[$0], dockName) }
            }
        }
        let entries = windowFor.sorted { $0.key < $1.key }.map { Entry(index: $0.value, title: dockTitles[$0.key]) }
        let taken = Set(windowFor.values)
        return entries + titles.indices.filter { !taken.contains($0) }.map { Entry(index: $0, title: titles[$0]) }
    }

    private static func isSame(_ title: String, _ dockTitle: String) -> Bool { title == dockTitle }

    /// Apps may append their name: "Page" is "Page - Browser" elsewhere.
    private static func isShortened(_ title: String, _ dockTitle: String) -> Bool {
        [" - ", " — ", " – "].contains { title.hasPrefix(dockTitle + $0) }
    }

    /// The Dock may hold a slightly different or older version of a long title.
    /// Short titles are too easily confused with another app's.
    private static func isSimilar(_ title: String, _ dockTitle: String) -> Bool {
        let shared = title.commonPrefix(with: dockTitle).count
        return shared >= 16 && shared * 2 >= dockTitle.count
    }

    /// Ignores invisible characters and differences in spacing.
    private static func normalized(_ title: String) -> String {
        let visible = title.unicodeScalars.filter { $0.properties.generalCategory != .format }
        return String(String.UnicodeScalarView(visible)).split(whereSeparator: \.isWhitespace).joined(separator: " ")
    }

    private static var refusedUntil: TimeInterval = 0

    private static func list() -> AXUIElement? {
        guard let dock = NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.dock").first
        else { return nil }
        // Asking takes macOS several milliseconds, so accept a refusal for a while.
        let now = ProcessInfo.processInfo.systemUptime
        guard now >= refusedUntil else { return nil }
        var children: CFTypeRef?
        let result = AXUIElementCopyAttributeValue(AXUIElementCreateApplication(dock.processIdentifier),
                                                   kAXChildrenAttribute as CFString, &children)
        if result == .apiDisabled { refusedUntil = now + 2 }
        // The Dock's own list has no subrole; the Command-Tab switcher's does.
        return (children as? [AXUIElement] ?? []).first {
            value($0, kAXRoleAttribute) as? String == kAXListRole as String &&
                value($0, kAXSubroleAttribute) as? String != kAXProcessSwitcherListSubrole as String
        }
    }

    private static func value(_ element: AXUIElement, _ attribute: String) -> CFTypeRef? {
        var raw: CFTypeRef?
        return AXUIElementCopyAttributeValue(element, attribute as CFString, &raw) == .success ? raw : nil
    }
}
