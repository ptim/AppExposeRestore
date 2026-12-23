import Foundation

final class AppPreferences {
    private enum Key {
        static let automatic = "automaticDisplay"
        static let menuBarIcon = "showMenuBarIcon"
        static let previews = "showWindowPreviews"
    }

    private let defaults: UserDefaults

    /// Before macOS 27, App Exposé still shows minimized windows itself.
    static var systemNeedsStrip: Bool {
        ProcessInfo.processInfo.operatingSystemVersion.majorVersion >= 27
    }

    init(defaults: UserDefaults = .standard, automaticByDefault: Bool = AppPreferences.systemNeedsStrip) {
        self.defaults = defaults
        defaults.register(defaults: [
            Key.automatic: automaticByDefault,
            Key.menuBarIcon: true,
            Key.previews: true
        ])
    }

    var automaticDisplay: Bool {
        get { defaults.bool(forKey: Key.automatic) }
        set { defaults.set(newValue, forKey: Key.automatic) }
    }

    var showMenuBarIcon: Bool {
        get { defaults.bool(forKey: Key.menuBarIcon) }
        set { defaults.set(newValue, forKey: Key.menuBarIcon) }
    }

    var showPreviews: Bool {
        get { defaults.bool(forKey: Key.previews) }
        set { defaults.set(newValue, forKey: Key.previews) }
    }
}
