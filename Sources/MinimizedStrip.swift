import AppKit

final class MinimizedStrip: NSObject {
    private struct Card {
        let highlight: NSView
        let title: NSView
        var selectedTitle: NSView?
    }

    private var panel: NSPanel?
    private var panelScreen: NSScreen?
    private var positionDeadline: TimeInterval = 0
    private var windows: [MinimizedWindow] = []
    private var raiseOnRestore = true
    private var previewTask: Task<Void, Never>?
    private var previewViews: [Int: NSImageView] = [:]
    private var previewRequests: [Int: WindowPreviewRequest] = [:]
    private var previewQueue: [WindowPreviewRequest] = []
    private var requestedPreviews: Set<Int> = []
    private var scrollObserver: NSObjectProtocol?
    private weak var previewScroll: NSScrollView?
    private var previewLeftInset: CGFloat = 0
    private var generation = 0
    private let keyboard = KeyboardCapture()
    private var outsideClickMonitor: Any?
    private var navigator = StripNavigator(count: 0, mode: .overExpose)
    private var cards: [Card] = []
    var onRestore: ((Bool) -> Void)?
    var onClose: (() -> Void)?
    var onBeforeAutomaticRestore: (() -> Void)?
    var onDeferredRaise: ((MinimizedWindow) -> Void)?

    func show(_ windows: [MinimizedWindow], appName: String, raiseOnRestore: Bool,
              showsPreviews: Bool) {
        guard !windows.isEmpty else { hide(); return }
        hide()
        self.windows = windows
        self.raiseOnRestore = raiseOnRestore
        let mouse = NSEvent.mouseLocation
        let screen = NSScreen.screens.first { $0.frame.contains(mouse) } ?? NSScreen.main
        guard let screen else { return }

        let pitch = StripAppearance.pitch
        let width = screen.frame.width
        let inset = StripAppearance.needsTray ? StripAppearance.trayInset : 0
        let frame = NSRect(x: screen.frame.minX, y: Self.bottom(on: screen), width: width,
                           height: StripAppearance.height + inset)
        let newPanel = NSPanel(contentRect: frame,
                               styleMask: [.borderless, .nonactivatingPanel],
                               backing: .buffered,
                               defer: false)
        newPanel.level = .screenSaver
        newPanel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary]
        newPanel.isOpaque = false
        newPanel.backgroundColor = .clear
        newPanel.hasShadow = false
        newPanel.hidesOnDeactivate = false
        // The default fade would only add to the wait.
        newPanel.animationBehavior = .none

        let scroll = NSScrollView(frame: NSRect(x: 0, y: inset, width: width, height: StripAppearance.height))
        scroll.drawsBackground = false
        scroll.hasHorizontalScroller = false
        scroll.hasVerticalScroller = false
        let rowWidth = max(width, CGFloat(windows.count) * pitch)
        let row = NSView(frame: NSRect(x: 0, y: 0, width: rowWidth, height: StripAppearance.height))
        previewLeftInset = (rowWidth - CGFloat(windows.count) * pitch) / 2
        for (index, window) in windows.enumerated() {
            let midX = previewLeftInset + (CGFloat(index) + 0.5) * pitch
            let thumbnail = StripAppearance.thumbnailFrame(window: window.frame?.size, midX: midX)
            let highlight = StripAppearance.highlight(around: thumbnail)

            let preview = NSImageView(frame: thumbnail)
            preview.image = window.application.icon
            preview.imageScaling = .scaleProportionallyDown
            preview.wantsLayer = true
            preview.layer?.backgroundColor = NSColor(white: 0.15, alpha: 0.85).cgColor
            preview.layer?.cornerRadius = 3
            preview.layer?.masksToBounds = true
            previewViews[index] = preview

            let button = NSButton(frame: thumbnail)
            button.title = ""
            button.isBordered = false
            button.isTransparent = true
            button.tag = index
            button.target = self
            button.action = #selector(windowClicked(_:))
            _ = button.sendAction(on: .leftMouseDown)
            button.toolTip = window.displayTitle
            button.setAccessibilityLabel(L10n.format("strip.restore", window.displayTitle))

            let title = StripAppearance.title(window.displayTitle, midX: midX)
            [highlight, preview, button, title].forEach(row.addSubview)
            cards.append(Card(highlight: highlight, title: title))
        }
        // Above every card, because it is wider than one.
        for (index, window) in windows.enumerated() {
            let midX = previewLeftInset + (CGFloat(index) + 0.5) * pitch
            let selectedTitle = StripAppearance.selectedTitle(window.displayTitle, midX: midX, rowWidth: rowWidth)
            row.addSubview(selectedTitle)
            cards[index].selectedTitle = selectedTitle
        }
        highlight(nil)
        scroll.documentView = row
        scroll.setAccessibilityLabel(L10n.format("strip.heading", appName))
        // Clicks beside the cards, or beside the tray, fall through to App Exposé.
        let content = NSView(frame: NSRect(origin: .zero, size: frame.size))
        if StripAppearance.needsTray {
            let contents = cards.flatMap { [$0.highlight.frame, $0.title.frame] }
            content.addSubview(StripAppearance.tray(
                frame: StripAppearance.trayFrame(around: contents, width: width)))
        }
        content.addSubview(scroll)
        newPanel.contentView = content

        panel = newPanel
        panelScreen = screen
        positionDeadline = ProcessInfo.processInfo.systemUptime + 1
        newPanel.orderFrontRegardless()

        navigator = StripNavigator(count: windows.count, mode: raiseOnRestore ? .standalone : .overExpose)
        // Without Accessibility there is no tap; do not suggest that keys work.
        if keyboard.start({ [weak self] code, flags, isRepeat in
            self?.handleKey(code, flags: flags, isRepeat: isRepeat) ?? false
        }) { highlight(navigator.selection) }

        // App Exposé closes itself on a backdrop click. Opened from the menu, the
        // row has to notice clicks elsewhere. This sees other apps' clicks only.
        if raiseOnRestore {
            outsideClickMonitor = NSEvent.addGlobalMonitorForEvents(
                matching: [.leftMouseDown, .rightMouseDown]
            ) { [weak self] _ in self?.close() }
        }

        if showsPreviews && WindowPreviewCapture.isAuthorized {
            previewRequests = Dictionary(uniqueKeysWithValues: windows.enumerated().compactMap { index, window in
                guard let frame = window.frame else { return nil }
                return (index, WindowPreviewRequest(index: index,
                                                    processID: window.application.processIdentifier,
                                                    frame: frame, title: window.title,
                                                    windowID: ExposeWindowID(window.element)))
            })
            previewScroll = scroll
            scroll.contentView.postsBoundsChangedNotifications = true
            scrollObserver = NotificationCenter.default.addObserver(
                forName: NSView.boundsDidChangeNotification, object: scroll.contentView, queue: .main
            ) { [weak self] _ in self?.queueVisiblePreviews() }
            queueVisiblePreviews()
        }
    }

    private static func bottom(on screen: NSScreen) -> CGFloat {
        let dock = max(screen.visibleFrame.minY, screen.frame.minY + DockList.height(on: screen))
        return dock + 16 - (StripAppearance.needsTray ? StripAppearance.trayInset : 0)
    }

    /// The Dock may not report its height until App Exposé has settled, so the
    /// row is checked for a short while after it appears.
    func updatePosition() {
        guard let panel, let panelScreen, ProcessInfo.processInfo.systemUptime < positionDeadline else { return }
        let bottom = Self.bottom(on: panelScreen)
        if panel.frame.minY != bottom {
            panel.setFrameOrigin(NSPoint(x: panel.frame.minX, y: bottom))
        }
    }

    private func queueVisiblePreviews() {
        guard let scroll = previewScroll, !previewRequests.isEmpty else { return }
        let indices = PreviewViewport.indices(total: windows.count, pitch: StripAppearance.pitch,
                                              leftInset: previewLeftInset,
                                              visible: scroll.contentView.bounds)
        for index in indices where !requestedPreviews.contains(index) {
            guard let request = previewRequests[index] else { continue }
            requestedPreviews.insert(index)
            previewQueue.append(request)
        }
        if previewQueue.count > 12 {
            for discarded in previewQueue.dropLast(12) { requestedPreviews.remove(discarded.index) }
            previewQueue = Array(previewQueue.suffix(12))
        }
        startNextPreviewBatch()
    }

    private func startNextPreviewBatch() {
        guard previewTask == nil, !previewQueue.isEmpty else { return }
        let batch = Array(previewQueue.prefix(8))
        previewQueue.removeFirst(batch.count)
        let currentGeneration = generation
        previewTask = WindowPreviewCapture.start(requests: batch, onImage: { [weak self] index, image in
            guard let self, self.generation == currentGeneration else { return }
            self.previewViews[index]?.image = NSImage(cgImage: image,
                                                       size: NSSize(width: image.width, height: image.height))
            self.previewViews[index]?.imageScaling = .scaleAxesIndependently
            self.previewViews[index]?.layer?.backgroundColor = nil
        }, onFinished: { [weak self] in
            guard let self, self.generation == currentGeneration else { return }
            self.previewTask = nil
            self.startNextPreviewBatch()
        })
    }

    private func handleKey(_ code: Int64, flags: CGEventFlags, isRepeat: Bool) -> Bool {
        let outcome = navigator.handle(keyCode: code, flags: flags, isRepeat: isRepeat)
        switch outcome {
        case .pass: return false
        case .swallow: return true
        case .select(let index):
            highlight(index)
            return true
        // The tap is torn down by these, so leave its callback first.
        case .activate(let index):
            let current = generation
            DispatchQueue.main.async { [weak self] in
                guard let self, self.generation == current else { return }
                self.restore(at: index)
            }
            return true
        case .close, .closeAndPass:
            let current = generation
            DispatchQueue.main.async { [weak self] in
                guard let self, self.generation == current else { return }
                self.close()
            }
            return outcome == .close
        }
    }

    private func highlight(_ index: Int?) {
        for (position, card) in cards.enumerated() {
            let selected = position == index
            card.highlight.isHidden = !selected
            card.selectedTitle?.isHidden = !selected
            card.title.isHidden = selected
        }
        if let index, cards.indices.contains(index) {
            let view = cards[index].highlight
            view.scrollToVisible(view.bounds.insetBy(dx: (view.bounds.width - StripAppearance.pitch) / 2, dy: 0))
        }
    }

    func hide() {
        generation += 1
        keyboard.stop()
        if let outsideClickMonitor { NSEvent.removeMonitor(outsideClickMonitor) }
        outsideClickMonitor = nil
        cards = []
        if let scrollObserver { NotificationCenter.default.removeObserver(scrollObserver) }
        scrollObserver = nil
        previewScroll = nil
        previewTask?.cancel()
        previewTask = nil
        previewRequests = [:]
        previewQueue = []
        requestedPreviews = []
        panel?.close()
        panel = nil
        panelScreen = nil
        windows = []
        previewViews = [:]
    }

    private func close() { hide(); onClose?() }

    @objc private func windowClicked(_ sender: NSButton) { restore(at: sender.tag) }

    private func restore(at index: Int) {
        guard windows.indices.contains(index) else { return }
        RestoreTrace.mark("card action")
        let selected = windows[index]
        let shouldRaise = raiseOnRestore
        hide()
        RestoreTrace.mark("panel closed")
        if !shouldRaise { onBeforeAutomaticRestore?() }
        // Let AppKit flush the panel dismissal before the system's window-raise
        // animation blocks this event handler.
        DispatchQueue.main.async { [weak self] in
            RestoreTrace.mark("restore started")
            let restored = AccessibilityWindows.restore(selected, raise: shouldRaise)
            RestoreTrace.mark("restore returned")
            if restored && !shouldRaise { self?.onDeferredRaise?(selected) }
            self?.onRestore?(restored)
        }
    }
}
