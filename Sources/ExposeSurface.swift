import AppKit
import CoreGraphics

/// Classifies Dock's overview surfaces. These layers are undocumented and
/// must be kept separate from the rest of the app.
final class ExposeSurface {
    struct Snapshot {
        let applicationExpose: Bool
        let overview: Bool
        var windows: [ExposeTarget.Window] = []
    }

    private var dock: NSRunningApplication?
    private var windowManager: NSRunningApplication?

    init() { refreshProcesses() }

    func isVisible() -> Bool { snapshot().applicationExpose }

    func snapshot() -> Snapshot {
        let windows = currentWindows()
        var snapshot = Self.classify(windows, dockPID: dock?.processIdentifier,
                                     windowManagerPID: windowManager?.processIdentifier)
        let system = [dock?.processIdentifier, windowManager?.processIdentifier,
                      ProcessInfo.processInfo.processIdentifier].compactMap { $0 }
        snapshot.windows = Self.applicationWindows(in: windows, excluding: Set(system))
        return snapshot
    }

    private func currentWindows() -> [[String: Any]] {
        // Dock and WindowManager get new process IDs whenever they restart.
        if dock?.isTerminated != false || windowManager?.isTerminated != false { refreshProcesses() }
        return (CGWindowListCopyWindowInfo([.optionOnScreenOnly], kCGNullWindowID) as? [[String: Any]]) ?? []
    }

    static func isApplicationExpose(in windows: [[String: Any]], dockPID: pid_t?, windowManagerPID: pid_t?) -> Bool {
        classify(windows, dockPID: dockPID, windowManagerPID: windowManagerPID).applicationExpose
    }

    static func containsSurface(in windows: [[String: Any]], dockPID: pid_t?, windowManagerPID: pid_t?) -> Bool {
        classify(windows, dockPID: dockPID, windowManagerPID: windowManagerPID).overview
    }

    /// Apps with ordinary windows that are not on screen, such as minimized ones.
    static func ownersOfOffscreenWindows() -> Set<pid_t> {
        let all = CGWindowListCopyWindowInfo([.optionAll], kCGNullWindowID) as? [[String: Any]] ?? []
        let offscreen = all.filter { $0[kCGWindowIsOnscreen as String] as? Bool != true }
        return Set(applicationWindows(in: offscreen, excluding: []).map(\.processID))
    }

    /// Ordinary visible windows, without the empty ones some apps keep around.
    static func applicationWindows(in windows: [[String: Any]], excluding system: Set<pid_t>) -> [ExposeTarget.Window] {
        windows.compactMap { info in
            guard info[kCGWindowLayer as String] as? Int == 0,
                  let owner = info[kCGWindowOwnerPID as String] as? Int, !system.contains(pid_t(owner)),
                  info[kCGWindowAlpha as String] as? Double ?? 1 > 0,
                  let bounds = info[kCGWindowBounds as String] as? [String: Any],
                  let frame = CGRect(dictionaryRepresentation: bounds as CFDictionary),
                  frame.width > 1, frame.height > 1 else { return nil }
            return ExposeTarget.Window(id: info[kCGWindowNumber as String] as? Int ?? 0, processID: pid_t(owner), frame: frame)
        }
    }

    private static func classify(_ windows: [[String: Any]], dockPID: pid_t?, windowManagerPID: pid_t?) -> Snapshot {
        var layer18 = 0
        var layer20 = 0
        var managerLayer14 = false
        var managerLayer19 = false
        for info in windows {
            guard let owner = info[kCGWindowOwnerPID as String] as? Int,
                  let layer = info[kCGWindowLayer as String] as? Int else { continue }
            if let windowManagerPID, owner == Int(windowManagerPID) {
                if layer == 14 { managerLayer14 = true }
                if layer == 19 { managerLayer19 = true }
            }
            if let dockPID, owner == Int(dockPID) {
                if layer == 18 { layer18 += 1 }
                if layer == 20 { layer20 += 1 }
            }
        }
        let overview = managerLayer14 || managerLayer19 || layer18 > 0
        // Measured on macOS 27: both modes have WindowManager layer 19 and
        // Dock layer 20, while only Mission Control adds layer 14.
        if managerLayer14 { return Snapshot(applicationExpose: false, overview: overview) }
        if managerLayer19 { return Snapshot(applicationExpose: layer20 > 0, overview: overview) }
        // Older systems expose Dock layer 18 instead of WindowManager 19.
        return Snapshot(applicationExpose: layer18 > 0 && layer20 > 0 && layer20 <= layer18,
                        overview: overview)
    }

    private func refreshProcesses() {
        dock = NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.dock").first
        windowManager = NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.WindowManager").first
    }
}
