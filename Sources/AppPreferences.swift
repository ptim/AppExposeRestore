import Foundation

final class AppPreferences {
    private enum Key {
        static let automatic = "automaticDisplay"
        static let automaticWhenNeeded = "automaticDisplayWhenNeeded"
        static let previews = "showWindowPreviews"
    }

    private let defaults: UserDefaults
    /// Separate, so that switching it off before macOS 27 does not outlast the upgrade.
    private let automaticKey: String

    /// Before macOS 27, App Exposé still shows minimized windows itself.
    static var systemNeedsStrip: Bool {
        ProcessInfo.processInfo.operatingSystemVersion.majorVersion >= 27
    }

    init(defaults: UserDefaults = .standard, automaticByDefault: Bool = AppPreferences.systemNeedsStrip) {
        self.defaults = defaults
        automaticKey = automaticByDefault ? Key.automaticWhenNeeded : Key.automatic
        defaults.register(defaults: [
            automaticKey: automaticByDefault,
            Key.previews: true
        ])
    }

    var automaticDisplay: Bool {
        get { defaults.bool(forKey: automaticKey) }
        set { defaults.set(newValue, forKey: automaticKey) }
    }

    var showPreviews: Bool {
        get { defaults.bool(forKey: Key.previews) }
        set { defaults.set(newValue, forKey: Key.previews) }
    }
}
