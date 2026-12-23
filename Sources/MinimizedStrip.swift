import AppKit

final class MinimizedStrip: NSObject {
    private var panel: NSPanel?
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
    private var outsideClickMonitor: Any?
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
        let bottom = max(screen.visibleFrame.minY, screen.frame.minY + DockList.height(on: screen))
        let frame = NSRect(x: screen.frame.minX, y: bottom + 16, width: width, height: StripAppearance.height)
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

        let scroll = NSScrollView(frame: NSRect(origin: .zero, size: frame.size))
        scroll.drawsBackground = false
        scroll.hasHorizontalScroller = false
        scroll.hasVerticalScroller = false
        let rowWidth = max(width, CGFloat(windows.count) * pitch)
        let row = NSView(frame: NSRect(x: 0, y: 0, width: rowWidth, height: frame.height))
        previewLeftInset = (rowWidth - CGFloat(windows.count) * pitch) / 2
        for (index, window) in windows.enumerated() {
            let midX = previewLeftInset + (CGFloat(index) + 0.5) * pitch
            let thumbnail = StripAppearance.thumbnailFrame(window: window.frame?.size, midX: midX)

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
            [preview, button, title].forEach(row.addSubview)
        }
        scroll.documentView = row
        scroll.setAccessibilityLabel(L10n.format("strip.heading", appName))
        // No backdrop: clicks between the cards fall through to App Exposé.
        let content = NSView(frame: NSRect(origin: .zero, size: frame.size))
        content.addSubview(scroll)
        newPanel.contentView = content

        panel = newPanel
        newPanel.orderFrontRegardless()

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

    func hide() {
        generation += 1
        if let outsideClickMonitor { NSEvent.removeMonitor(outsideClickMonitor) }
        outsideClickMonitor = nil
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
