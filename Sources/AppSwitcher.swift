import AppKit
import ApplicationServices

/// Reads which app is highlighted in the Command-Tab switcher. App Exposé opened
/// from the switcher shows that app, which need not be the frontmost one.
enum AppSwitcher {
    struct Entry: Equatable {
        let url: URL?
        let title: String?
    }

    struct Candidate {
        let processID: pid_t
        let url: URL?
        let name: String?
    }

    static func selectedApplication() -> NSRunningApplication? {
        guard let dock = NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.dock").first,
              let entry = selectedEntry(in: AXUIElementCreateApplication(dock.processIdentifier)) else { return nil }
        let apps = NSWorkspace.shared.runningApplications.filter { $0.activationPolicy == .regular }
        let candidates = apps.map {
            Candidate(processID: $0.processIdentifier, url: $0.bundleURL, name: $0.localizedName)
        }
        guard let pid = match(entry, to: candidates) else { return nil }
        return apps.first { $0.processIdentifier == pid }
    }

    /// Prefer the bundle location, then the name. Never guess between two apps.
    static func match(_ entry: Entry, to candidates: [Candidate]) -> pid_t? {
        if let path = entry.url?.standardizedFileURL.path {
            let byURL = candidates.filter { $0.url?.standardizedFileURL.path == path }
            if !byURL.isEmpty { return byURL.count == 1 ? byURL[0].processID : nil }
        }
        guard let title = entry.title, !title.isEmpty else { return nil }
        let byName = candidates.filter { $0.name == title }
        return byName.count == 1 ? byName[0].processID : nil
    }

    private static func selectedEntry(in dock: AXUIElement) -> Entry? {
        guard let switcher = elements(dock, kAXChildrenAttribute).first(where: {
            value($0, kAXSubroleAttribute) as? String == kAXProcessSwitcherListSubrole as String
        }), let item = elements(switcher, kAXSelectedChildrenAttribute).first else { return nil }
        return Entry(url: value(item, kAXURLAttribute) as? URL,
                     title: value(item, kAXTitleAttribute) as? String)
    }

    private static func value(_ element: AXUIElement, _ attribute: String) -> CFTypeRef? {
        var raw: CFTypeRef?
        return AXUIElementCopyAttributeValue(element, attribute as CFString, &raw) == .success ? raw : nil
    }

    private static func elements(_ element: AXUIElement, _ attribute: String) -> [AXUIElement] {
        value(element, attribute) as? [AXUIElement] ?? []
    }
}
