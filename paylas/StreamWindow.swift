//
//  StreamWindow.swift
//  paylas
//
//  The floating window that mirrors a captured screen section live, meant to
//  be dragged onto an ultrawide monitor.
//

import AppKit
import AVFoundation
import CoreImage.CIFilterBuiltins

final class StreamWindowController: NSWindowController, NSWindowDelegate {
    let displayLayer = AVSampleBufferDisplayLayer()
    let streamView: StreamContentView
    var onWindowClosed: (() -> Void)?
    /// The last size set by `fit` and the scale it stands for, to notice when the user has resized the window since.
    private var fitted: (size: CGSize, scale: CGFloat)?

    private let tools = DrawingTools()
    private lazy var toolbar = DrawingToolbarPanel(
        tools: tools,
        onUndo: { [unowned self] in self.streamView.drawingView.undo() },
        onDeleteAll: { [unowned self] in self.streamView.drawingView.deleteAll() }
    )

    /// Shows the toolbar and starts with the pen. The drawings stay when it is hidden again.
    var isDrawing = false {
        didSet {
            guard isDrawing != oldValue else { return }
            streamView.isDrawing = isDrawing
            tools.tool = isDrawing ? .pen : nil
            if isDrawing {
                // In front and key, so the cursor, Esc and ⌘Z work right away.
                NSApp.activate()
                window?.makeKeyAndOrderFront(nil)
                window?.makeFirstResponder(streamView.drawingView)
            }
            updateToolbar()
        }
    }

    init(contentSize: CGSize) {
        let window = NSWindow(
            contentRect: NSRect(origin: .zero, size: contentSize),
            styleMask: [.titled, .closable, .resizable, .miniaturizable, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )
        window.title = "paylas"
        window.isReleasedWhenClosed = false
        // Normal level on purpose: Discord/Chromium window pickers only list layer-0 windows.

        // Keep the native resize/move/close behavior of a titled window, but hide
        // every visible trace of the title bar so only the stream content shows.
        // The traffic-light buttons stay hidden; StreamContentView shows its own
        // close and blur buttons on hover instead.
        window.titlebarAppearsTransparent = true
        window.titleVisibility = .hidden
        window.isMovableByWindowBackground = true

        streamView = StreamContentView(displayLayer: displayLayer, tools: tools)
        super.init(window: window)

        window.contentView = streamView
        window.delegate = self
        for type: NSWindow.ButtonType in [.closeButton, .miniaturizeButton, .zoomButton] {
            window.standardWindowButton(type)?.isHidden = true
        }
        updateMovability()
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

    /// With a tool, dragging draws instead of moving the window, even in the invisible title bar.
    private func updateMovability() {
        withObservationTracking {
            window?.isMovable = tools.tool == nil
        } onChange: { [weak self] in
            // onChange comes before the change.
            Task { @MainActor in self?.updateMovability() }
        }
        window?.invalidateCursorRects(for: streamView.drawingView)
    }

    /// The toolbar floats, so it would otherwise stay behind when the stream window is covered or minimized.
    private func updateToolbar() {
        guard let window, isDrawing, window.occlusionState.contains(.visible) else {
            toolbar.orderOut(nil)
            return
        }
        toolbar.move(beside: window)
        toolbar.orderFrontRegardless()
    }

    func windowDidMove(_ notification: Notification) { if isDrawing { updateToolbar() } }
    func windowDidResize(_ notification: Notification) { if isDrawing { updateToolbar() } }
    func windowDidChangeOcclusionState(_ notification: Notification) { if isDrawing { updateToolbar() } }

    func windowWillClose(_ notification: Notification) {
        isDrawing = false
        onWindowClosed?()
    }
}

final class StreamContentView: NSView {
    private static let circleColor = NSColor.black.withAlphaComponent(0.6)

    private let videoView = NSView()
    private let buttons = NSStackView()
    private let blurButton = NSButton()
    private let drawButton = NSButton()
    let drawingView: DrawingView
    var onToggleBlur: (() -> Void)?
    var onToggleDrawing: (() -> Void)?

    var isDrawing = false {
        didSet {
            drawButton.image = Self.symbol(
                "pencil.circle.fill", isDrawing ? "Zeichnen beenden" : "Auf dem Stream zeichnen",
                circle: isDrawing ? .controlAccentColor : Self.circleColor
            )
        }
    }

    var isBlurred = false {
        didSet {
            let blur = CIFilter.gaussianBlur()
            blur.radius = 40
            for view in [videoView, drawingView] { view.layer?.filters = isBlurred ? [blur] : nil }
            blurButton.image = Self.symbol(
                isBlurred ? "eye.circle.fill" : "eye.slash.circle.fill",
                isBlurred ? "Stream scharf schalten" : "Stream unscharf schalten"
            )
        }
    }

    init(displayLayer: AVSampleBufferDisplayLayer, tools: DrawingTools) {
        drawingView = DrawingView(tools: tools)
        super.init(frame: .zero)
        wantsLayer = true
        layer?.backgroundColor = NSColor.black.cgColor
        displayLayer.videoGravity = .resizeAspect
        displayLayer.backgroundColor = NSColor.black.cgColor

        // Layer-hosting view (layer set before wantsLayer), a sibling of the
        // buttons, so the blur filter only hits the video.
        videoView.layer = displayLayer
        videoView.wantsLayer = true
        videoView.layerUsesCoreImageFilters = true
        videoView.autoresizingMask = [.width, .height]
        addSubview(videoView)
        drawingView.autoresizingMask = [.width, .height]
        // The buttons would be in the way, and viewers see them too.
        drawingView.onDrawing = { [unowned self] isDrawing in
            self.buttons.isHidden = isDrawing || !self.isMouseInside
        }
        addSubview(drawingView)

        let closeButton = NSButton()
        closeButton.image = Self.symbol("xmark.circle.fill", "Stream schließen")
        closeButton.target = self
        closeButton.action = #selector(closeWindow)
        blurButton.image = Self.symbol("eye.slash.circle.fill", "Stream unscharf schalten")
        blurButton.target = self
        blurButton.action = #selector(toggleBlur)
        drawButton.image = Self.symbol("pencil.circle.fill", "Auf dem Stream zeichnen")
        drawButton.target = self
        drawButton.action = #selector(toggleDrawing)
        for button in [closeButton, blurButton, drawButton] {
            button.isBordered = false
            buttons.addArrangedSubview(button)
        }

        buttons.spacing = 4
        buttons.isHidden = true
        buttons.translatesAutoresizingMaskIntoConstraints = false
        addSubview(buttons)
        NSLayoutConstraint.activate([
            buttons.topAnchor.constraint(equalTo: topAnchor, constant: 8),
            buttons.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 8)
        ])

        // .activeAlways: Paylas is a menu bar app, so the window is usually not key.
        addTrackingArea(NSTrackingArea(rect: .zero, options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect], owner: self))
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    private var isMouseInside: Bool {
        window.map { bounds.contains(convert($0.mouseLocationOutsideOfEventStream, from: nil)) } ?? false
    }

    override func mouseEntered(with event: NSEvent) {
        buttons.isHidden = false
    }

    override func mouseExited(with event: NSEvent) {
        buttons.isHidden = true
    }

    @objc private func closeWindow() {
        window?.close()
    }

    @objc private func toggleBlur() {
        onToggleBlur?()
    }

    @objc private func toggleDrawing() {
        onToggleDrawing?()
    }

    private static func symbol(_ name: String, _ description: String, circle: NSColor = circleColor) -> NSImage? {
        let config = NSImage.SymbolConfiguration(pointSize: 20, weight: .regular).applying(.init(paletteColors: [.white, circle]))
        return NSImage(systemSymbolName: name, accessibilityDescription: description)?.withSymbolConfiguration(config)
    }
}
