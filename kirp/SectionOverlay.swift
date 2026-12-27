//
//  SectionOverlay.swift
//  kirp
//
//  Lies over the streamed section: the drawings, and the bars with the buttons
//  and tools. Like all windows of Kirp it is never captured, so viewers only
//  see the copy of the drawings in the stream window.
//

import AppKit
import SwiftUI

/// The bars' places and what they depend on. Coordinates start at the top left of the screen.
@Observable
final class BarsModel {
    enum Bar { case island, toolbar }

    let section: CGRect
    /// The screen without menu bar and Dock.
    let area: CGRect

    var isMouseNear = false
    var isStroking = false
    /// Whether the open toolbar shows the slider for a size. Until the mouse leaves the bar.
    var isEditingSize = false
    /// Nil while no toolbar is open.
    var toolbarLength: CGFloat?
    private(set) var drag: (bar: Bar, offset: CGSize)?

    private var island = AppSettings.islandPlacement { didSet { AppSettings.islandPlacement = island } }
    private var toolbar = AppSettings.toolbarPlacement { didSet { AppSettings.toolbarPlacement = toolbar } }
    /// The bar that stays when both want the same place.
    private var lastMoved = Bar.island

    init(section: CGRect, area: CGRect) {
        self.section = section
        self.area = area
    }

    private func length(of bar: Bar) -> CGFloat { bar == .island ? IslandButtons.length : toolbarLength ?? 0 }

    /// Where the bar is shown, which can differ from where the user has put it if the other one is in the way.
    func placement(of bar: Bar) -> BarPlacement {
        let own = bar == .island ? island : toolbar
        guard toolbarLength != nil, bar != lastMoved else { return own }
        let other = bar == .island ? Bar.toolbar : .island
        return own.avoiding(bar == .island ? toolbar : island, length: length(of: bar), otherLength: length(of: other), in: section, area: area)
    }

    func frame(of bar: Bar) -> CGRect {
        let frame = placement(of: bar).frame(length: length(of: bar), in: section, area: area)
        guard let drag, drag.bar == bar else { return frame }
        return frame.offsetBy(dx: drag.offset.width, dy: drag.offset.height)
    }

    func isVisible(_ bar: Bar) -> Bool {
        if drag?.bar == bar { return true }
        return !isStroking && (bar == .island ? isMouseNear : toolbarLength != nil)
    }

    func isBar(at point: CGPoint) -> Bool {
        [Bar.island, .toolbar].contains { isVisible($0) && frame(of: $0).contains(point) }
    }

    func isNear(_ point: CGPoint) -> Bool {
        // Including the way to a bar that lies outside.
        section.contains(point) || frame(of: .island).insetBy(dx: -BarPlacement.margin, dy: -BarPlacement.margin).contains(point)
    }

    func drag(_ bar: Bar, by offset: CGSize) {
        drag = (bar, offset)
    }

    /// - Parameter freely: Leaves the bar where it is instead of moving it to the closest corner.
    func drop(_ bar: Bar, at point: CGPoint, freely: Bool) {
        let center = frame(of: bar).center
        let placement = BarPlacement(droppedAt: point, center: freely ? center : nil, in: section, keeping: self.placement(of: bar))
        drag = nil
        lastMoved = bar
        let other = bar == .island ? toolbar : island
        var displaced = other
        if other.center == nil, placement.center == nil, other.corner == placement.corner { displaced.corner = other.corner.next }
        island = bar == .island ? placement : displaced
        toolbar = bar == .island ? displaced : placement
    }
}

final class SectionOverlayWindow: NSPanel {
    let model: BarsModel
    let drawingView: DrawingView
    private let zoomOutline = ZoomOutlineView()
    private let streamView: StreamContentView
    private let controller: StreamController
    private let colorPicker: PenColorPicker
    private var mouseTimer: Timer?
    private var lastTool: DrawingTool?

    /// - Parameter rect: The captured section in the screen's local (bottom-left origin) coordinates.
    init(rect: CGRect, screen: NSScreen, controller: StreamController, streamView: StreamContentView) {
        self.controller = controller
        self.streamView = streamView
        let height = screen.frame.height
        model = BarsModel(
            section: rect.flipped(inContainerHeight: height),
            area: screen.visibleFrame.offsetBy(dx: -screen.frame.minX, dy: -screen.frame.minY).flipped(inContainerHeight: height)
        )
        drawingView = DrawingView(tools: controller.tools, streamCopies: streamView.strokesViews)
        colorPicker = PenColorPicker(tools: controller.tools)
        super.init(contentRect: screen.frame, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        isOpaque = false
        backgroundColor = .clear
        hasShadow = false
        isMovable = false
        ignoresMouseEvents = true
        level = .floating
        // The bars' white symbols would vanish on the glass of the light mode.
        appearance = NSAppearance(named: .darkAqua)
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        isReleasedWhenClosed = false
        hidesOnDeactivate = false

        let content = NSView(frame: NSRect(origin: .zero, size: screen.frame.size))
        drawingView.frame = rect
        drawingView.onDrawing = { [unowned self] isDrawing in withAnimation(BarsView.fade) { self.model.isStroking = isDrawing } }
        content.addSubview(drawingView)
        zoomOutline.frame = rect
        content.addSubview(zoomOutline)
        let bars = BarsHostingView(rootView: BarsView(
            controller: controller, model: model,
            onEditColor: { [unowned self] in self.colorPicker.open() },
            onUndo: { [unowned self] in self.drawingView.undo() },
            onDeleteAll: { [unowned self] in self.drawingView.deleteAll() }
        ))
        bars.model = model
        bars.sizingOptions = []
        bars.frame = content.bounds
        content.addSubview(bars)
        contentView = content

        // Mouse events only arrive while the window takes them, which depends on where the mouse is.
        // Global event monitors would leave out our own windows.
        let timer = Timer(timeInterval: 1 / 60, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.followMouse() }
        }
        RunLoop.main.add(timer, forMode: .common)
        mouseTimer = timer
        followMouse()
    }

    /// Only while drawing, for Esc and ⌘Z. Clicks on the buttons leave the keyboard to the current app.
    override var canBecomeKey: Bool { controller.tools.tool != nil }

    override func close() {
        mouseTimer?.invalidate()
        colorPicker.close()
        super.close()
    }

    /// Exactly these, because the global shortcuts contain them too.
    private static var areZoomKeysHeld: Bool {
        NSEvent.modifierFlags.intersection([.control, .option, .shift, .command]) == [.control, .option]
    }

    private func followMouse() {
        guard isVisible else { return }
        if controller.tools.tool != lastTool { toolChanged() }
        let mouse = CGPoint(x: NSEvent.mouseLocation.x - frame.minX, y: frame.maxY - NSEvent.mouseLocation.y)
        updateZoom(mouse: mouse, isHeld: Self.areZoomKeysHeld)
        // A drag belongs to the window it started in.
        if NSEvent.pressedMouseButtons == 0 { update(mouse: mouse, zoomKeysHeld: Self.areZoomKeysHeld) }
    }

    /// - Parameter mouse: Relative to the top left of the screen.
    func update(mouse: CGPoint, zoomKeysHeld: Bool = false) {
        let isNear = model.isNear(mouse)
        if model.isMouseNear != isNear { withAnimation(BarsView.fade) { model.isMouseNear = isNear } }
        if model.isEditingSize, !model.isBar(at: mouse) { withAnimation(BarsView.fade) { model.isEditingSize = false } }
        let usesSection = controller.tools.tool != nil || (controller.isZooming && zoomKeysHeld)
        let ignoresMouse = !(usesSection && model.section.contains(mouse)) && !model.isBar(at: mouse)
        if ignoresMouseEvents != ignoresMouse { ignoresMouseEvents = ignoresMouse }
    }

    func updateZoom(mouse: CGPoint, isHeld: Bool) {
        let zoom = controller.zoom
        zoom.step(isOn: controller.isZooming, mouse: model.section.contains(mouse) ? fraction(mouse) : nil, isHeld: isHeld)
        streamView.show(visible: zoom.visible, lens: zoom.lens, sectionWidth: model.section.width)
        zoomOutline.show(visible: zoom.visible, lens: zoom.lens)
    }

    /// Of the section, from its bottom left.
    private func fraction(_ point: CGPoint) -> CGPoint {
        CGPoint(x: (point.x - model.section.minX) / model.section.width, y: (model.section.maxY - point.y) / model.section.height)
    }

    /// While the zoom keys are held, the app below gets neither clicks nor scrolling.
    override func sendEvent(_ event: NSEvent) {
        let mouse = CGPoint(x: event.locationInWindow.x, y: frame.height - event.locationInWindow.y)
        guard controller.isZooming, model.section.contains(mouse), !model.isBar(at: mouse) else { return super.sendEvent(event) }
        switch event.type {
        case .magnify:
            // A trackpad, or a mouse tool like LinearMouse that turns scrolling with ⌃ into this and drops the keys.
            controller.zoom.scale(by: 1 + event.magnification, around: fraction(mouse))
        case .scrollWheel:
            guard event.modifierFlags.intersection([.control, .option, .shift, .command]) == [.control, .option] else { return }
            // Stops with the fingers instead of rolling out.
            guard event.momentumPhase.isEmpty else { return }
            controller.zoom.scale(by: exp(event.scrollingDeltaY * (event.hasPreciseScrollingDeltas ? 0.005 : 0.1)), around: fraction(mouse))
        case .leftMouseDown, .rightMouseDown, .otherMouseDown:
            break
        default:
            super.sendEvent(event)
        }
    }

    private func toolChanged() {
        let starts = lastTool == nil
        lastTool = controller.tools.tool
        invalidateCursorRects(for: drawingView)
        guard starts else { return }
        // Active and key, so the cursor, Esc and ⌘Z work right away.
        NSApp.activate()
        makeKeyAndOrderFront(nil)
        makeFirstResponder(drawingView)
    }
}

/// Shows what the viewers see: a frame around the visible part, or the circle of the lens
/// and in it the smaller one around what it magnifies.
private final class ZoomOutlineView: NSView {
    private let outline = CAShapeLayer()

    init() {
        super.init(frame: .zero)
        wantsLayer = true
        outline.fillColor = nil
        outline.lineWidth = 2
        layer?.addSublayer(outline)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    func show(visible: CGRect, lens: StreamZoom.Lens?) {
        let path: CGPath?
        if let lens {
            let center = CGPoint(x: lens.center.x * bounds.width, y: lens.center.y * bounds.height)
            let circles = CGMutablePath()
            for diameter in lens.level > 1 ? [lens.diameter, lens.diameter / lens.level] : [lens.diameter] {
                circles.addEllipse(in: CGRect(x: 0, y: 0, width: diameter, height: diameter).centered(on: center))
            }
            path = circles
        } else if visible.width < 1 {
            path = CGPath(rect: CGRect(
                x: visible.minX * bounds.width, y: visible.minY * bounds.height,
                width: visible.width * bounds.width, height: visible.height * bounds.height
            ).insetBy(dx: 1, dy: 1), transform: nil)
        } else {
            path = nil
        }
        guard path != outline.path else { return }
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        outline.strokeColor = NSColor(AppSettings.currentBorderColor).cgColor
        outline.path = path
        CATransaction.commit()
    }
}

private final class BarsHostingView: NSHostingView<BarsView> {
    weak var model: BarsModel?

    /// Everything beside the bars is for the drawing view below.
    override func hitTest(_ point: NSPoint) -> NSView? {
        let local = superview.map { convert(point, from: $0) } ?? point
        let fromTop = isFlipped ? local : CGPoint(x: local.x, y: bounds.height - local.y)
        return model?.isBar(at: fromTop) == true ? super.hitTest(point) : nil
    }

    // The panel is usually not key, so every click is a "first" one.
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}

struct BarsView: View {
    static let space = "bars"

    let controller: StreamController
    @Bindable var model: BarsModel
    let onEditColor: () -> Void
    let onUndo: () -> Void
    let onDeleteAll: () -> Void

    var body: some View {
        // Bars side by side stay apart.
        GlassEffectContainer(spacing: 4) {
            ZStack(alignment: .topLeading) {
                Color.clear
                // Removed instead of transparent: glass ignores the opacity.
                if model.isVisible(.island) {
                    bar(.island) { IslandButtons(controller: controller, isVertical: $0) }
                        .transition(.opacity)
                }
                if let mode = controller.mode, model.isVisible(.toolbar) {
                    bar(.toolbar) { isVertical in
                        switch mode {
                        case .drawing:
                            DrawingToolbar(tools: controller.tools, isEditingSize: $model.isEditingSize, isVertical: isVertical, onEditColor: onEditColor, onUndo: onUndo, onDeleteAll: onDeleteAll)
                        case .zoom:
                            ZoomToolbar(zoom: controller.zoom, isEditingSize: $model.isEditingSize, isVertical: isVertical)
                        }
                    }
                    .transition(.opacity)
                }
            }
        }
        // Bars are placed and dragged in screen coordinates, also in right-to-left languages.
        .environment(\.layoutDirection, .leftToRight)
        .coordinateSpace(.named(Self.space))
        .ignoresSafeArea()
        .onChange(of: controller.mode) { model.isEditingSize = false }
        .onChange(of: toolbarLength, initial: true) {
            withAnimation(Self.spring) { model.toolbarLength = toolbarLength }
        }
    }

    private var toolbarLength: CGFloat? {
        switch controller.mode {
        case .drawing: DrawingToolbar.length
        case .zoom: ZoomToolbar.length(for: controller.zoom.settings)
        case nil: nil
        }
    }

    /// For `withAnimation`: glass ignores the animation modifier.
    static let fade = Animation.smooth(duration: 0.25)
    private static let spring = Animation.bouncy(duration: 0.45, extraBounce: 0.05)

    private func bar(_ bar: BarsModel.Bar, @ViewBuilder content: (Bool) -> some View) -> some View {
        let isVertical = model.placement(of: bar).isVertical, frame = model.frame(of: bar)
        return Bar(isVertical: isVertical) { value in
            model.drag(bar, by: value.translation)
        } onDrop: { value in
            withAnimation(Self.spring) {
                model.drop(bar, at: value.location, freely: NSEvent.modifierFlags.contains(.shift))
            }
        } content: {
            content(isVertical)
        }
        .frame(width: frame.width, height: frame.height)
        .position(frame.center)
    }
}

/// The actions for the stream.
struct IslandButtons: View {
    static let length = BarMetrics.length(buttons: 5)

    let controller: StreamController
    let isVertical: Bool

    var body: some View {
        BarButton("xmark", label: "Stop Stream", isVertical: isVertical) { controller.stopStream() }
        BarButton(
            controller.isBlurred ? "eye.slash.fill" : "eye.slash",
            label: controller.isBlurred ? "Unblur Stream" : "Blur Stream",
            isVertical: isVertical, active: controller.isBlurred, tint: .orange
        ) { controller.isBlurred.toggle() }
        BarButton(
            controller.isPinned ? "pin.fill" : "pin",
            label: controller.isPinned ? "Unpin Stream Window" : "Pin Stream Window",
            isVertical: isVertical, active: controller.isPinned
        ) { controller.isPinned.toggle() }
        BarButton(
            "pencil.tip.crop.circle", label: controller.isDrawing ? "Stop Drawing" : "Draw",
            isVertical: isVertical, active: controller.isDrawing
        ) { controller.toggle(.drawing) }
        BarButton(
            "plus.magnifyingglass", label: controller.isZooming ? "Stop Magnifying" : "Magnify",
            isVertical: isVertical, active: controller.isZooming
        ) { controller.toggle(.zoom) }
    }
}
