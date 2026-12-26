//
//  StreamWindow.swift
//  kirp
//
//  The floating window that mirrors a captured screen section live, meant to
//  be dragged onto an ultrawide monitor.
//

import AppKit
import AVFoundation
import CoreImage.CIFilterBuiltins

final class StreamWindowController: NSWindowController, NSWindowDelegate {
    let streamView = StreamContentView()
    var onWindowClosed: (() -> Void)?
    /// Keeps the window in front by raising it whenever another app covers it. A higher
    /// window level would do that by itself, but hides the window from the pickers (see below).
    var isPinned = false {
        didSet {
            pinTimer?.invalidate()
            pinTimer = nil
            guard isPinned else { return }
            raiseIfCovered()
            let timer = Timer(timeInterval: 0.05, repeats: true) { [weak self] _ in
                MainActor.assumeIsolated { self?.raiseIfCovered() }
            }
            RunLoop.main.add(timer, forMode: .common)
            pinTimer = timer
        }
    }
    private var pinTimer: Timer?
    /// The last size set by `fit` and the scale it stands for, to notice when the user has resized the window since.
    private var fitted: (size: CGSize, scale: CGFloat)?

    init(contentSize: CGSize) {
        let window = NSWindow(
            contentRect: NSRect(origin: .zero, size: contentSize),
            styleMask: [.titled, .closable, .resizable, .miniaturizable, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )
        window.title = "kirp"
        window.isReleasedWhenClosed = false
        // Normal level on purpose: Discord/Chromium window pickers only list layer-0 windows.

        // Keep the native resize/move/close behavior of a titled window, but hide
        // every visible trace of the title bar so only the stream content shows.
        // The traffic-light buttons stay hidden; the buttons beside the section replace them.
        window.titlebarAppearsTransparent = true
        window.titleVisibility = .hidden
        window.isMovableByWindowBackground = true

        super.init(window: window)

        window.contentView = streamView
        window.delegate = self
        for type: NSWindow.ButtonType in [.closeButton, .miniaturizeButton, .zoomButton] {
            window.standardWindowButton(type)?.isHidden = true
        }
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    /// Sizes the window to the section and locks its aspect ratio, so no black bars appear.
    /// A reused window keeps the scale the user gave it and its top left corner.
    func fit(to section: CGSize, on screen: NSScreen) {
        guard let window else { return }
        let current = window.contentRect(forFrameRect: window.frame)
        var scale = fitted?.scale ?? 1
        // A point of tolerance, because macOS rounds window sizes.
        if let fitted, max(abs(current.width - fitted.size.width), abs(current.height - fitted.size.height)) > 1 {
            scale = current.width / window.contentAspectRatio.width
        }
        // macOS would cut an oversized window to the screen height, breaking the ratio.
        let area = (window.screen ?? screen).visibleFrame
        let size = NSRect(origin: .zero, size: section).shrunk(into: area).size
        let minScale = min(1, max(120 / size.width, 80 / size.height))
        window.contentAspectRatio = section
        window.contentMinSize = NSSize(width: size.width * minScale, height: size.height * minScale)
        let scaled = max(section.width * scale, size.width * minScale) / section.width
        let content = NSRect(x: 0, y: 0, width: section.width * scaled, height: section.height * scaled).shrunk(into: area)
        var frame = window.frameRect(forContentRect: content)
        frame.origin = NSPoint(x: window.frame.minX, y: window.frame.maxY - frame.height)
        window.setFrame(frame.moved(into: area), display: true)
        fitted = (content.size, scale)
    }

    private func raiseIfCovered() {
        guard let window, window.isVisible, window.isOnActiveSpace,
              let list = CGWindowListCopyWindowInfo(.optionOnScreenAboveWindow, CGWindowID(window.windowNumber)) as? [[String: Any]]
        else { return }
        // Menus, the Dock and Kirp's own bars lie on higher levels and stay above.
        let above = list.filter { $0[kCGWindowLayer as String] as? Int == 0 }
        func isOwn(_ info: [String: Any]) -> Bool {
            info[kCGWindowOwnerPID as String] as? pid_t == ProcessInfo.processInfo.processIdentifier
        }
        // Window lists count from the top left of the first screen.
        let frame = window.frame.flipped(inContainerHeight: NSScreen.screens[0].frame.height)
        let isCovered = above.contains { info in
            guard !isOwn(info), let bounds = info[kCGWindowBounds as String] as? NSDictionary,
                  let rect = CGRect(dictionaryRepresentation: bounds) else { return false }
            return rect.intersects(frame)
        }
        guard isCovered else { return }
        window.orderFrontRegardless()
        // The settings stay above the stream. The list starts with the frontmost window.
        for info in above.reversed() where isOwn(info) {
            (info[kCGWindowNumber as String] as? Int).flatMap(NSApp.window(withWindowNumber:))?.orderFrontRegardless()
        }
    }

    func windowWillClose(_ notification: Notification) {
        onWindowClosed?()
    }
}

/// Nothing but what the viewers should see.
final class StreamContentView: NSView {
    private let content = StreamPictureView()
    /// The picture once more, because a layer can only be in one place.
    private let lensContent = StreamPictureView()
    private let lensView = NSView()

    var displayLayers: [AVSampleBufferDisplayLayer] { [content.displayLayer, lensContent.displayLayer] }
    var strokesViews: [StrokesView] { [content.strokesView, lensContent.strokesView] }

    var isBlurred = false {
        didSet {
            let blur = CIFilter.gaussianBlur()
            blur.radius = 40
            for view in [content, lensView] { view.layer?.filters = isBlurred ? [blur] : nil }
        }
    }

    init() {
        super.init(frame: .zero)
        wantsLayer = true
        layer?.backgroundColor = NSColor.black.cgColor
        layer?.masksToBounds = true

        content.autoresizingMask = [.width, .height]
        addSubview(content)

        lensView.wantsLayer = true
        lensView.layerUsesCoreImageFilters = true
        lensView.layer?.masksToBounds = true
        lensView.layer?.borderColor = NSColor.white.cgColor
        lensView.layer?.borderWidth = 2
        lensView.isHidden = true
        lensView.addSubview(lensContent)
        addSubview(lensView)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    /// - Parameters:
    ///   - visible: The part of the picture that fills the view, as fractions of it.
    ///   - sectionWidth: In points on the screen, like the diameter of the lens.
    func show(visible: CGRect, lens: StreamZoom.Lens?, sectionWidth: CGFloat) {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        defer { CATransaction.commit() }

        let size = bounds.size, scale = 1 / visible.width
        content.magnify(by: scale, offset: CGPoint(x: -visible.minX * size.width * scale, y: -visible.minY * size.height * scale))

        lensView.isHidden = lens == nil
        guard let lens else { return }
        let diameter = lens.diameter / sectionWidth * size.width
        let center = CGPoint(x: lens.center.x * size.width, y: lens.center.y * size.height)
        lensView.frame = NSRect(x: 0, y: 0, width: diameter, height: diameter).centered(on: center)
        lensView.layer?.cornerRadius = diameter / 2
        if lensContent.frame.size != size { lensContent.frame = CGRect(origin: .zero, size: size) }
        lensContent.magnify(by: lens.level, offset: CGPoint(x: diameter / 2 - center.x * lens.level, y: diameter / 2 - center.y * lens.level))
    }
}

/// The mirrored section with the drawings.
private final class StreamPictureView: NSView {
    let displayLayer = AVSampleBufferDisplayLayer()
    let strokesView = StrokesView()

    init() {
        super.init(frame: .zero)
        wantsLayer = true
        layerUsesCoreImageFilters = true
        displayLayer.videoGravity = .resizeAspect
        displayLayer.backgroundColor = NSColor.black.cgColor

        // Layer-hosting view (layer set before wantsLayer).
        let videoView = NSView()
        videoView.layer = displayLayer
        videoView.wantsLayer = true
        for view in [videoView, strokesView] {
            view.autoresizingMask = [.width, .height]
            addSubview(view)
        }
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    /// Transforms only the layers, which is cheap enough for every frame.
    func magnify(by scale: CGFloat, offset: CGPoint) {
        guard let layer else { return }
        // Layers are transformed around their anchor point instead of their origin.
        let anchor = CGPoint(x: layer.anchorPoint.x * bounds.width, y: layer.anchorPoint.y * bounds.height)
        let transform = CGAffineTransform(
            a: scale, b: 0, c: 0, d: scale, tx: offset.x + anchor.x * (scale - 1), ty: offset.y + anchor.y * (scale - 1)
        )
        layer.sublayerTransform = CATransform3DMakeAffineTransform(transform)
    }
}
