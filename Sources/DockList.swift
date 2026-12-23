import AppKit
import ApplicationServices

/// Reads the Dock's own list.
enum DockList {
    /// Height of a Dock at the bottom of this screen, otherwise 0. App Exposé
    /// reveals an automatically hidden Dock, which `visibleFrame` ignores.
    static func height(on screen: NSScreen) -> CGFloat {
        guard let list = list(),
              let origin = value(list, kAXPositionAttribute), CFGetTypeID(origin) == AXValueGetTypeID(),
              let extent = value(list, kAXSizeAttribute), CFGetTypeID(extent) == AXValueGetTypeID()
        else { return 0 }
        var position = CGPoint.zero
        var size = CGSize.zero
        guard AXValueGetValue(origin as! AXValue, .cgPoint, &position),
              AXValueGetValue(extent as! AXValue, .cgSize, &size) else { return 0 }
        return height(position: position, size: size, screenX: screen.frame.minX...screen.frame.maxX)
    }

    /// Only the size is used vertically: the Dock may still be sliding in.
    static func height(position: CGPoint, size: CGSize, screenX: ClosedRange<CGFloat>) -> CGFloat {
        guard size.width > size.height, screenX.contains(position.x + size.width / 2) else { return 0 }
        return size.height
    }

    private static func list() -> AXUIElement? {
        guard let dock = NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.dock").first
        else { return nil }
        let children = value(AXUIElementCreateApplication(dock.processIdentifier), kAXChildrenAttribute)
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
