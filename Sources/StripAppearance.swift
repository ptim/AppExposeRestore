import AppKit

/// Measurements taken from macOS 26's own minimized-window row.
enum StripAppearance {
    static let pitch: CGFloat = 214
    static let height: CGFloat = 146
    static let titleWidth: CGFloat = 192
    static let selectedTitleWidth: CGFloat = 400
    static let titleFont = NSFont.systemFont(ofSize: 13)
    private static let largestThumbnail = NSSize(width: 120, height: 75)
    private static let thumbnailMidY: CGFloat = 94.5
    /// Without spare width, AppKit truncates even text that should fit.
    private static let labelSlack: CGFloat = 8
    private static let titleMidY: CGFloat = 20
    private static let selectedTitleMidY: CGFloat = 17.5

    /// From macOS 27, App Exposé leaves no room for the row, so its windows and
    /// their titles lie underneath.
    static var needsTray: Bool { ProcessInfo.processInfo.operatingSystemVersion.majorVersion >= 27 }
    static let trayInset: CGFloat = 6

    /// Just wide enough for the row's contents, and never wider than the screen.
    static func trayFrame(around contents: [NSRect], width: CGFloat) -> NSRect {
        let bounds = contents.reduce(NSRect.null) { $0.union($1) }
        guard !bounds.isNull else { return .zero }
        let minX = max(8, bounds.minX - 12)
        let maxX = min(width - 8, bounds.maxX + 12)
        return NSRect(x: minX, y: 0, width: max(0, maxX - minX), height: height + trayInset)
    }

    /// Hides what is underneath enough to keep the row readable.
    static func tray(frame: NSRect) -> NSView {
        let view = NSVisualEffectView(frame: frame)
        view.appearance = NSAppearance(named: .vibrantDark)
        view.material = .hudWindow
        view.blendingMode = .behindWindow
        view.state = .active
        view.wantsLayer = true
        view.layer?.cornerRadius = 22
        view.layer?.cornerCurve = .continuous
        view.layer?.masksToBounds = true
        let tint = NSView(frame: view.bounds)
        tint.wantsLayer = true
        tint.layer?.backgroundColor = NSColor(white: 0.08, alpha: 0.6).cgColor
        view.addSubview(tint)
        return view
    }

    /// Fits a window of this size into the row, centered on `midX`.
    static func thumbnailFrame(window: CGSize?, midX: CGFloat) -> NSRect {
        var size = largestThumbnail
        if let window, window.width > 0, window.height > 0 {
            let scale = min(size.width / window.width, size.height / window.height)
            size = NSSize(width: max(24, (window.width * scale).rounded()),
                          height: max(24, (window.height * scale).rounded()))
        }
        return NSRect(x: midX - size.width / 2, y: thumbnailMidY - size.height / 2,
                      width: size.width, height: size.height)
    }

    /// Placed behind the thumbnail, so that it never takes its clicks.
    static func highlight(around thumbnail: NSRect) -> NSView {
        let view = NSView(frame: thumbnail.insetBy(dx: -6, dy: -6))
        view.wantsLayer = true
        view.layer?.cornerRadius = 8
        // App Exposé uses blue whatever the accent color is.
        view.layer?.backgroundColor = NSColor.systemBlue.cgColor
        return view
    }

    static func title(_ text: String, midX: CGFloat) -> NSView {
        let label = label(text, color: .white)
        label.lineBreakMode = .byTruncatingTail
        let shadow = NSShadow()
        shadow.shadowColor = NSColor.black.withAlphaComponent(0.7)
        shadow.shadowBlurRadius = 3
        shadow.shadowOffset = NSSize(width: 0, height: -1)
        label.wantsLayer = true
        label.shadow = shadow
        let size = label.intrinsicContentSize
        let width = min(ceil(size.width) + labelSlack, titleWidth)
        label.frame = NSRect(x: midX - width / 2, y: titleMidY - size.height / 2, width: width, height: size.height)
        return label
    }

    /// The selected window's fuller title, kept inside the row's width.
    static func selectedTitle(_ text: String, midX: CGFloat, rowWidth: CGFloat) -> NSView {
        let label = label(text, color: .black)
        let size = label.intrinsicContentSize
        let textWidth = min(ceil(size.width) + labelSlack, selectedTitleWidth)
        let width = textWidth + 28
        let x = max(4, min(midX - width / 2, rowWidth - width - 4))
        let pill = NSView(frame: NSRect(x: x, y: selectedTitleMidY - 14.5, width: width, height: 29))
        pill.wantsLayer = true
        pill.layer?.cornerRadius = 10
        pill.layer?.backgroundColor = NSColor(white: 0.97, alpha: 1).cgColor
        label.frame = NSRect(x: 14, y: (29 - size.height) / 2, width: textWidth, height: size.height)
        pill.addSubview(label)
        return pill
    }

    private static func label(_ text: String, color: NSColor) -> NSTextField {
        let label = NSTextField(labelWithString: text)
        label.font = titleFont
        label.textColor = color
        label.alignment = .center
        label.lineBreakMode = .byTruncatingMiddle
        return label
    }
}
