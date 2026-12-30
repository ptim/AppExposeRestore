import AppKit
import ApplicationServices
import CoreGraphics

final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private let detector = ExposeSurface()
    private let strip = MinimizedStrip()
    private let preferences = AppPreferences()
    private var statusItem: NSStatusItem?
    private var menu: NSMenu!
    private var showItem: NSMenuItem!
    private var permissionItem: NSMenuItem!
    private var previewPermissionItem: NSMenuItem!
    private var automaticItem: NSMenuItem!
    private var previewsItem: NSMenuItem!
    private var lastApplication: NSRunningApplication?
    private var wasExposing = false
    private var shownProcessID: pid_t?
    private var lookupAttempts = 0
    private var exposeTarget: ExposeTarget?
    private var exposeTargetKnown = false
    private var searchedWithoutWindows = false
    private var restingWindows: [ExposeTarget.Window] = []
    private var exposeOpenedAt: TimeInterval = 0
    private var switcherSelection: (app: NSRunningApplication, time: TimeInterval)?
    private var modifierMonitor: Any?
    private var fastPollingDeadline: TimeInterval = 0
    private var manualDisplay = false
    private var lastLookupAllowed: Bool?
    private var previewGrantPendingRestart = false
    private var timer: Timer?
    private var pollingInterval: TimeInterval = 0.25
    private var pendingRaise: MinimizedWindow?
    private var nextRaiseTime: TimeInterval = 0
    private var pendingRaiseDeadline: TimeInterval = 0

    func applicationDidFinishLaunching(_ notification: Notification) {
        AccessibilityWindows.limitQueryTime()
        strip.onRestore = { [weak self] succeeded in
            self?.manualDisplay = false
            if !succeeded { NSSound.beep() }
        }
        strip.onClose = { [weak self] in self?.manualDisplay = false }
        strip.onBeforeAutomaticRestore = { [weak self] in
            if self?.detector.isVisible() == true { ExposeDismissal.request() }
        }
        strip.onDeferredRaise = { [weak self] window in
            self?.pendingRaise = window
            self?.nextRaiseTime = ProcessInfo.processInfo.systemUptime + 0.15
            self?.pendingRaiseDeadline = ProcessInfo.processInfo.systemUptime + 2
            RestoreTrace.mark("raise queued for Exposé exit")
        }
        lastApplication = eligible(NSWorkspace.shared.frontmostApplication)
        NSWorkspace.shared.notificationCenter.addObserver(
            self, selector: #selector(applicationActivated(_:)),
            name: NSWorkspace.didActivateApplicationNotification, object: nil
        )
        configureMenu()
        showStatusItem()
        schedulePolling(every: 0.25)
        tick()
        if !AXIsProcessTrusted() { promptForAccessibility() }
    }

    func applicationWillTerminate(_ notification: Notification) {
        timer?.invalidate()
        if let modifierMonitor { NSEvent.removeMonitor(modifierMonitor) }
        NSWorkspace.shared.notificationCenter.removeObserver(self)
        strip.hide()
        pendingRaise = nil
    }

    private func configureMenu() {
        menu = NSMenu()
        // Otherwise AppKit enables every item that has an action.
        menu.autoenablesItems = false
        menu.delegate = self
        showItem = NSMenuItem(title: L10n.text("menu.showMinimized"), action: #selector(showManually), keyEquivalent: "")
        showItem.target = self
        menu.addItem(showItem)
        menu.addItem(.separator())
        automaticItem = NSMenuItem(title: L10n.text("menu.automatic"), action: #selector(toggleAutomatic), keyEquivalent: "")
        automaticItem.target = self
        automaticItem.state = preferences.automaticDisplay ? .on : .off
        if #available(macOS 14.4, *) { automaticItem.subtitle = L10n.text("automatic.help") }
        menu.addItem(automaticItem)
        previewsItem = NSMenuItem(title: L10n.text("menu.previews"), action: #selector(togglePreviews), keyEquivalent: "")
        previewsItem.target = self
        previewsItem.state = preferences.showPreviews ? .on : .off
        menu.addItem(previewsItem)
        menu.addItem(.separator())
        permissionItem = NSMenuItem(title: "", action: #selector(openAccessibilitySettings), keyEquivalent: "")
        permissionItem.target = self
        menu.addItem(permissionItem)
        previewPermissionItem = NSMenuItem(title: "", action: #selector(requestPreviewPermission), keyEquivalent: "")
        previewPermissionItem.target = self
        menu.addItem(previewPermissionItem)
        menu.addItem(.separator())
        let quitItem = NSMenuItem(title: L10n.text("menu.quit"), action: #selector(quit), keyEquivalent: "q")
        quitItem.target = self
        menu.addItem(quitItem)
        updatePermissionItem()
    }

    private func showStatusItem() {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        item.autosaveName = "AppExposeRestore.MainMenu"
        item.button?.image = AppArtwork.menuBarImage()
        item.button?.toolTip = "App Exposé Restore"
        item.menu = menu
        statusItem = item
    }

    private func eligible(_ app: NSRunningApplication?) -> NSRunningApplication? {
        guard let app, app.processIdentifier != ProcessInfo.processInfo.processIdentifier,
              app.bundleIdentifier != "com.apple.dock",
              app.bundleIdentifier != "com.apple.WindowManager" else { return nil }
        return app
    }

    @objc private func applicationActivated(_ notification: Notification) {
        if let app = eligible(notification.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication) {
            lastApplication = app
            if manualDisplay { strip.hide(); manualDisplay = false }
        }
    }

    @objc private func tick() {
        let surface = detector.snapshot()
        let exposing = surface.applicationExpose
        let now = ProcessInfo.processInfo.systemUptime
        installModifierMonitorIfPossible()
        let modifiers = CGEventSource.flagsState(.combinedSessionState)
        if !modifiers.isDisjoint(with: [.maskCommand, .maskControl]) { fastPollingDeadline = now + 1 }
        // App Exposé's opening animation decides when the row can appear.
        let opening = exposing && (!wasExposing || now - exposeOpenedAt < 1)
        schedulePolling(every: opening ? 0.016 : exposing ? 0.05 : now < fastPollingDeadline ? 0.03 : 0.25)
        // Until App Exposé is up, remember what Command-Tab is pointing at.
        if !wasExposing, modifiers.contains(.maskCommand),
           let selected = eligible(AppSwitcher.selectedApplication()) {
            switcherSelection = (selected, now)
        }
        if !exposing, let frontmost = eligible(NSWorkspace.shared.frontmostApplication) {
            lastApplication = frontmost
        }
        if exposing != wasExposing {
            wasExposing = exposing
            shownProcessID = nil
            lookupAttempts = 0
            exposeTarget = nil
            exposeTargetKnown = false
            searchedWithoutWindows = false
            exposeOpenedAt = now
            if exposing {
                if let selection = switcherSelection, now - selection.time < 0.6 { lastApplication = selection.app }
                // Command-Tab may have picked another app. Only the Dock can say so
                // at once; without it, wait to see whose windows are shown.
                exposeTarget = ExposeTarget(guess: lastApplication?.processIdentifier, isReliable: DockList.isReadable,
                                            resting: restingWindows, screens: Self.displayFrames())
            }
            switcherSelection = nil
            // However it was opened, a strip must not outlive App Exposé: it
            // would keep taking the Down Arrow from every other app.
            if !exposing {
                strip.hide()
                manualDisplay = false
            }
        }
        if exposing { followExpose(surface.windows, at: now) } else { restingWindows = surface.windows }
        strip.updatePosition()
        if !surface.overview { completePendingRaise() }
        if pendingRaise != nil, ProcessInfo.processInfo.systemUptime > pendingRaiseDeadline {
            pendingRaise = nil
            RestoreTrace.mark("deferred raise expired")
        }
    }

    private static func displayFrames() -> [CGRect] {
        var displays = [CGDirectDisplayID](repeating: 0, count: 16)
        var count: UInt32 = 0
        guard CGGetActiveDisplayList(16, &displays, &count) == .success else { return [] }
        return displays.prefix(Int(count)).map(CGDisplayBounds)
    }

    private func followExpose(_ windows: [ExposeTarget.Window], at now: TimeInterval) {
        switch exposeTarget?.update(windows, at: now) ?? .unknown {
        case .unknown: break
        case .app(let processID):
            if lastApplication?.processIdentifier != processID {
                guard let app = eligible(NSRunningApplication(processIdentifier: processID)) else { return }
                lastApplication = app
            }
            searchedWithoutWindows = false
            if !exposeTargetKnown { markExpose("app known") }
            exposeTargetKnown = true
            showAutomatically()
        case .none:
            guard !searchedWithoutWindows else { break }
            searchedWithoutWindows = true
            if !manualDisplay { strip.hide() }
            shownProcessID = nil
            let app = onlyApplicationWithoutOpenWindows()
            exposeTargetKnown = app != nil
            if let app {
                lastApplication = app
                showAutomatically()
            }
        }
    }

    private func markExpose(_ event: String) {
        let delay = Int((ProcessInfo.processInfo.systemUptime - exposeOpenedAt) * 1000)
        RestoreTrace.mark("\(event) \(delay) ms after App Exposé")
    }

    /// App Exposé shows no windows, so its app had none on screen before either.
    /// Never guess if several such apps have minimized windows.
    private func onlyApplicationWithoutOpenWindows() -> NSRunningApplication? {
        let visible = exposeTarget?.initialOwners ?? []
        let offscreen = ExposeSurface.ownersOfOffscreenWindows()
        let candidates = NSWorkspace.shared.runningApplications.filter {
            $0.activationPolicy == .regular && eligible($0) != nil && offscreen.contains($0.processIdentifier) &&
                !visible.contains($0.processIdentifier) && !AccessibilityWindows.minimizedWindows(of: $0).windows.isEmpty
        }
        RestoreTrace.mark("apps with only minimized windows: \(candidates.count)")
        return candidates.count == 1 ? candidates[0] : nil
    }

    /// Shows the strip once per app. App Exposé can move on to another app.
    private func showAutomatically() {
        guard preferences.automaticDisplay, let app = lastApplication,
              shownProcessID != app.processIdentifier else { return }
        strip.hide()
        manualDisplay = false
        lookupAttempts += 1
        if showForLastApplication() || lastLookupAllowed == true || lookupAttempts >= 3 {
            shownProcessID = app.processIdentifier
            lookupAttempts = 0
        }
    }

    /// Delivers modifier changes only, never typed keys. It makes the app notice
    /// App Exposé before a quick second press of the Down Arrow.
    private func installModifierMonitorIfPossible() {
        guard modifierMonitor == nil, AXIsProcessTrusted() else { return }
        modifierMonitor = NSEvent.addGlobalMonitorForEvents(matching: .flagsChanged) { [weak self] event in
            guard let self, !event.modifierFlags.isDisjoint(with: [.command, .control]) else { return }
            self.fastPollingDeadline = ProcessInfo.processInfo.systemUptime + 1
            self.schedulePolling(every: 0.05)
        }
    }

    private func schedulePolling(every interval: TimeInterval) {
        guard timer == nil || pollingInterval != interval else { return }
        timer?.invalidate()
        pollingInterval = interval
        let next = Timer(timeInterval: interval, repeats: true) { [weak self] _ in self?.tick() }
        next.tolerance = min(interval * 0.2, 0.02)
        RunLoop.main.add(next, forMode: .common)
        timer = next
    }

    func menuWillOpen(_ menu: NSMenu) {
        updatePermissionItem()
        updateShowItem()
    }

    private func completePendingRaise() {
        guard let window = pendingRaise,
              ProcessInfo.processInfo.systemUptime >= nextRaiseTime else { return }
        pendingRaise = nil
        guard !window.application.isTerminated else { return }

        RestoreTrace.mark("deferred activate started")
        AccessibilityWindows.activate(window.application)
        RestoreTrace.mark("deferred activate returned")
        _ = AccessibilityWindows.raise(window, timeout: 0.9)
    }

    private func lookUpLastApplication() -> WindowLookup? {
        guard let app = lastApplication, !app.isTerminated else { return nil }
        let lookup = AccessibilityWindows.minimizedWindows(of: app)
        lastLookupAllowed = lookup.error == nil
        return lookup
    }

    /// Says what the item will do, or why it cannot do anything.
    private func updateShowItem() {
        // Without permission every query fails; the item then asks for it.
        guard AXIsProcessTrusted() else {
            showItem.title = L10n.text("menu.showMinimized")
            showItem.isEnabled = true
            return
        }
        guard let lookup = lookUpLastApplication() else {
            showItem.title = L10n.text("menu.noActiveApp")
            showItem.isEnabled = false
            return
        }
        let name = lastApplication?.localizedName ?? L10n.text("generic.app")
        let count = lookup.windows.count
        if let error = lookup.error {
            showItem.title = L10n.format("menu.axError", name, String(error.rawValue))
        } else if count == 0 {
            showItem.title = L10n.format("menu.noWindows", name)
        } else {
            showItem.title = L10n.format(count == 1 ? "menu.showOne" : "menu.showMany", count, name)
        }
        showItem.isEnabled = count > 0
    }

    @discardableResult
    private func showForLastApplication() -> Bool {
        guard let lookup = lookUpLastApplication(), let app = lookup.windows.first?.application else { return false }
        let order = DockList.arrange(lookup.windows.map(\.title), dockTitles: DockList.minimizedTitles())
        let windows = order.map { entry in
            var window = lookup.windows[entry.index]
            window.displayTitle = entry.title
            return window
        }
        strip.show(windows, appName: app.localizedName ?? L10n.text("generic.app"), raiseOnRestore: !wasExposing,
                   showsPreviews: preferences.showPreviews)
        if wasExposing { markExpose("row shown") }
        return true
    }

    private func updatePermissionItem() {
        let trusted = AXIsProcessTrusted()
        permissionItem?.title = L10n.text(trusted ? "permission.accessibility.allowed" : "permission.accessibility.allow")
        permissionItem?.state = trusted ? .on : .off
        let previewAuthorized = WindowPreviewCapture.isAuthorized
        if previewAuthorized {
            previewPermissionItem?.title = L10n.text("permission.preview.active")
        } else if previewGrantPendingRestart {
            previewPermissionItem?.title = L10n.text("permission.preview.restart")
        } else {
            previewPermissionItem?.title = L10n.text("permission.preview.allow")
        }
        previewPermissionItem?.state = previewAuthorized ? .on : .off
        previewPermissionItem?.isEnabled = !previewGrantPendingRestart
    }

    @objc private func showManually() {
        guard AXIsProcessTrusted() else {
            promptForAccessibility()
            return
        }
        manualDisplay = showForLastApplication()
        if !manualDisplay { NSSound.beep() }
    }

    @objc private func toggleAutomatic() {
        preferences.automaticDisplay.toggle()
        automaticItem.state = preferences.automaticDisplay ? .on : .off
        if !preferences.automaticDisplay, !manualDisplay { strip.hide() }
        shownProcessID = nil
        if wasExposing, exposeTargetKnown { showAutomatically() }
    }

    @objc private func togglePreviews() {
        preferences.showPreviews.toggle()
        previewsItem.state = preferences.showPreviews ? .on : .off
        if preferences.showPreviews, !WindowPreviewCapture.isAuthorized { requestPreviewPermission() }
    }

    /// Opening the app again shows its menu at the pointer, because a full or
    /// managed menu bar can hide the icon.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        DispatchQueue.main.async { [weak self] in
            self?.menu.popUp(positioning: nil, at: NSEvent.mouseLocation, in: nil)
        }
        return false
    }

    /// Adds the app to the Accessibility list, so it need not be found by hand.
    private func promptForAccessibility() {
        let options = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary
        _ = AXIsProcessTrustedWithOptions(options)
    }

    @objc private func openAccessibilitySettings() {
        guard let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") else { return }
        NSWorkspace.shared.open(url)
    }

    @objc private func requestPreviewPermission() {
        if WindowPreviewCapture.isAuthorized {
            if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_ScreenCapture") {
                NSWorkspace.shared.open(url)
            }
            return
        }
        let granted = CGRequestScreenCaptureAccess()
        previewGrantPendingRestart = granted && !WindowPreviewCapture.isAuthorized
        updatePermissionItem()
    }

    @objc private func quit() { NSApp.terminate(nil) }
}
