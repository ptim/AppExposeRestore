import AppKit

@main
struct ExposeSurfaceTests {
    static func main() {
        let pidKey = kCGWindowOwnerPID as String
        let layerKey = kCGWindowLayer as String
        let dock: pid_t = 100
        let manager: pid_t = 200
        let normal = [[pidKey: 200, layerKey: -2147483624]]
        let macOS27 = [[pidKey: 200, layerKey: 19]]
        let older = [[pidKey: 100, layerKey: 18]]
        let unrelated = [[pidKey: 300, layerKey: 19], [pidKey: 200, layerKey: 18]]
        let appExpose = [[pidKey: 100, layerKey: 20],
                         [pidKey: 200, layerKey: 19]]
        let earlyDockSurface = [[pidKey: 100, layerKey: 20]]
        let missionControl = [[pidKey: 100, layerKey: 20], [pidKey: 200, layerKey: 19],
                              [pidKey: 200, layerKey: 14]]
        let olderAppExpose = [[pidKey: 100, layerKey: 18], [pidKey: 100, layerKey: 20]]
        precondition(!ExposeSurface.containsSurface(in: normal, dockPID: dock, windowManagerPID: manager))
        precondition(ExposeSurface.containsSurface(in: macOS27, dockPID: dock, windowManagerPID: manager))
        precondition(ExposeSurface.containsSurface(in: older, dockPID: dock, windowManagerPID: manager))
        precondition(!ExposeSurface.containsSurface(in: unrelated, dockPID: dock, windowManagerPID: manager))
        precondition(!ExposeSurface.containsSurface(in: macOS27, dockPID: dock, windowManagerPID: nil))
        precondition(ExposeSurface.isApplicationExpose(in: appExpose, dockPID: dock, windowManagerPID: manager))
        precondition(!ExposeSurface.isApplicationExpose(in: earlyDockSurface, dockPID: dock, windowManagerPID: manager))
        precondition(!ExposeSurface.isApplicationExpose(in: missionControl, dockPID: dock, windowManagerPID: manager))
        precondition(ExposeSurface.isApplicationExpose(in: olderAppExpose, dockPID: dock, windowManagerPID: manager))
        precondition(!ExposeSurface.isApplicationExpose(in: macOS27, dockPID: dock, windowManagerPID: manager))
        precondition(!ExposeSurface.isApplicationExpose(in: appExpose, dockPID: nil, windowManagerPID: manager))

        func window(_ owner: Int, layer: Int = 0, width: Int = 800, alpha: Double = 1) -> [String: Any] {
            [pidKey: owner, layerKey: layer, kCGWindowAlpha as String: alpha,
             kCGWindowBounds as String: ["X": 0, "Y": 0, "Width": width, "Height": 600]]
        }
        let listed = ExposeSurface.applicationWindows(
            in: [window(300), window(200), window(400, layer: 24), window(500, width: 0), window(600, alpha: 0)],
            excluding: [100, 200])
        precondition(listed == [ExposeTarget.Window(id: 0, processID: 300, frame: CGRect(x: 0, y: 0, width: 800, height: 600))])
        print("ExposeSurfaceTests passed")
    }
}
