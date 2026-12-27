//
//  SectionSelectorOverlay.swift
//  kirp
//
//  A borderless, transparent full-screen overlay used to drag out a
//  rectangular section of the screen. The section stays editable — move,
//  resize, aspect lock, 90° rotation — until it is confirmed
//  with the check mark.
//

import AppKit
import Carbon.HIToolbox
import SwiftUI

final class SectionSelectorOverlay {
    private(set) var window: SectionSelectorWindow?

    /// Presents the overlay on the given screen, empty or with a section to start from. The completion handler receives
    /// the confirmed rect in that screen's local (bottom-left origin) coordinate
    /// space, or nil if the selection was cancelled.
    func present(on screen: NSScreen, section: CGRect? = nil, completion: @escaping (CGRect?) -> Void) {
        dismiss()

        let window = SectionSelectorWindow(screen: screen)
        let view = SectionSelectorView(frame: NSRect(origin: .zero, size: screen.frame.size))
        view.visibleArea = screen.visibleFrame.offsetBy(dx: -screen.frame.minX, dy: -screen.frame.minY)
        view.windowFrames = Self.windowFrames(on: screen)
        // The screen may have become smaller since the section was confirmed.
        view.selection = section?.shrunk(into: view.bounds)
        view.onFinish = { [weak self] rect in
            self?.dismiss()
            completion(rect)
        }
        window.contentView = view

        self.window = window
        window.makeKeyAndOrderFront(nil)
        window.makeFirstResponder(view)
        NSApp.activate(ignoringOtherApps: true)
    }

    /// Frames of the other apps' windows from front to back, in the screen's local coordinates.
    private static func windowFrames(on screen: NSScreen) -> [NSRect] {
        // Window server coordinates start at the top left of the primary screen.
        guard let primary = NSScreen.screens.first,
              let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[CFString: Any]]
        else { return [] }
        return list.compactMap { window in
            guard window[kCGWindowLayer] as? Int == 0,
                  window[kCGWindowAlpha] as? Double ?? 1 > 0,
                  window[kCGWindowOwnerPID] as? pid_t != ProcessInfo.processInfo.processIdentifier,
                  let bounds = window[kCGWindowBounds] as? NSDictionary,
                  let frame = CGRect(dictionaryRepresentation: bounds) else { return nil }
            return frame.flipped(inContainerHeight: primary.frame.height)
                .offsetBy(dx: -screen.frame.minX, dy: -screen.frame.minY)
        }
    }

    private func dismiss() {
        guard let window else { return }
        window.orderOut(nil)
        self.window = nil
        NSCursor.arrow.set()
    }
}

final class SectionSelectorWindow: NSWindow {
    init(screen: NSScreen) {
        super.init(contentRect: screen.frame, styleMask: [.borderless], backing: .buffered, defer: false)
        isOpaque = false
        backgroundColor = .clear
        hasShadow = false
        level = .screenSaver
        // The controls' white symbols would vanish on the glass of the light mode.
        appearance = NSAppearance(named: .darkAqua)
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
    }

    override var canBecomeKey: Bool { true }
}

final class SectionSelectorView: NSView {
    /// Receives the confirmed rect, or nil if the selection was cancelled.
    var onFinish: ((CGRect?) -> Void)?

    /// The screen without menu bar and Dock. Sections stay inside it unless Shift is held.
    lazy var visibleArea: NSRect = bounds

    /// From front to back. Their visible edges attract the section unless Shift is held.
    var windowFrames: [NSRect] = [] {
        didSet {
            verticalEdges = SnapEdge.visible(of: windowFrames)
            horizontalEdges = SnapEdge.visible(of: windowFrames.map(\.transposed))
        }
    }
    private var verticalEdges: [SnapEdge] = []
    private var horizontalEdges: [SnapEdge] = []

    /// Which edges a handle moves: -1 = min edge, 1 = max edge, 0 = fixed.
    struct Handle: Equatable { let x: Int, y: Int }

    private enum Drag {
        case creating(NSPoint)
        case moving(NSRect, from: NSPoint)
        case resizing(Handle, NSRect, from: NSPoint)
    }

    private static let handleSize: CGFloat = 10
    private static let minSize: CGFloat = 20
    private static let snapDistance: CGFloat = 12

    fileprivate(set) var selection: NSRect? { didSet { refresh() } }
    private var lockedRatio: CGFloat? { didSet { refresh() } }
    private struct ControlsState: Equatable { let hasSelection: Bool, lockedRatio: CGFloat? }

    /// Whether the running drag replaces an earlier section, so that a click only clears it.
    private var hadSelection = false
    private var drag: Drag? { didSet { refresh() } }
    private var controlsState: ControlsState?
    private var controls: NSHostingView<SelectionControls>?

    /// False until the mouse is released, so the buttons don't pop up for a stray click.
    private var hasPlacedSelection: Bool {
        if case .creating = drag { return false }
        return selection != nil
    }

    override var acceptsFirstResponder: Bool { true }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        guard controls == nil else { return }
        let host = NSHostingView(rootView: makeControls())
        // Fixed frame: if the host followed its content's size, it would resize and
        // re-centre in one jump while the glass inside is still animating.
        host.sizingOptions = []
        host.translatesAutoresizingMaskIntoConstraints = false
        addSubview(host)
        NSLayoutConstraint.activate([
            host.leadingAnchor.constraint(equalTo: leadingAnchor),
            host.trailingAnchor.constraint(equalTo: trailingAnchor),
            host.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -40),
            host.heightAnchor.constraint(equalToConstant: 120)
        ])
        controls = host
        addTrackingArea(NSTrackingArea(rect: bounds, options: [.mouseMoved, .activeAlways], owner: self))
        refresh()
    }

    private func refresh() {
        needsDisplay = true
        // Rebuilding the glass bar on every drag event interrupts its animations, so
        // it is only rebuilt when something it actually shows has changed.
        let state = ControlsState(hasSelection: hasPlacedSelection, lockedRatio: lockedRatio)
        guard state != controlsState else { return }
        controlsState = state
        controls?.rootView = makeControls()
    }

    /// `unowned`, because the view owns the controls: strong captures would leak both.
    private func makeControls() -> SelectionControls {
        SelectionControls(
            hasSelection: hasPlacedSelection,
            lockedRatio: lockedRatio,
            currentRatio: { [unowned self] in self.selection.map { $0.width / $0.height } },
            onRatio: { [unowned self] ratio in
                self.lockedRatio = ratio
                if let ratio { self.reshape { $0.fitted(toRatio: ratio) } }
            },
            onRotate: { [unowned self] in
                self.reshape { NSRect(x: 0, y: 0, width: $0.height, height: $0.width).centered(on: $0.center) }
                self.lockedRatio = self.lockedRatio.map { 1 / $0 }
            },
            onDelete: { [unowned self] in
                self.selection = nil
                self.releaseCustomRatio()
            },
            onConfirm: { [unowned self] in self.confirm() }
        )
    }

    /// Whole points, because the capture can only deliver whole pixels.
    private func confirm() {
        if let rect = selection { onFinish?(rect.roundedToPoints.moved(into: bounds)) }
    }

    /// Applies a new shape, shrunk and moved as needed to stay where the section is allowed to be.
    private func reshape(_ transform: (NSRect) -> NSRect) {
        guard let rect = selection else { return }
        // Half a point of tolerance: snapped edges carry rounding errors.
        let area = visibleArea.insetBy(dx: -0.5, dy: -0.5).contains(rect) ? visibleArea : bounds
        selection = transform(rect).shrunk(into: area)
    }

    /// A ratio locked via "Current" belongs to that one section; presets outlive it.
    private func releaseCustomRatio() {
        if let ratio = lockedRatio, !SelectionControls.isPreset(ratio) { lockedRatio = nil }
    }

    // MARK: - Mouse

    override func mouseDown(with event: NSEvent) {
        let point = convert(event.locationInWindow, from: nil)
        if let rect = selection, let handle = handle(at: point, in: rect) {
            drag = .resizing(handle, rect, from: point)
        } else if let rect = selection, rect.contains(point) {
            drag = .moving(rect, from: point)
            NSCursor.closedHand.set()
        } else {
            hadSelection = selection != nil
            drag = .creating(point)
            selection = NSRect(origin: point, size: .zero)
            releaseCustomRatio()
        }
    }

    override func mouseDragged(with event: NSEvent) {
        updateDrag(to: convert(event.locationInWindow, from: nil), freely: event.modifierFlags.contains(.shift))
    }

    /// Pressing or releasing Shift takes effect mid-drag, without waiting for the mouse to move.
    override func flagsChanged(with event: NSEvent) {
        super.flagsChanged(with: event)
        guard drag != nil, let window else { return }
        updateDrag(to: convert(window.mouseLocationOutsideOfEventStream, from: nil), freely: event.modifierFlags.contains(.shift))
    }

    /// - Parameter freely: Without any magnets, and also across the menu bar and Dock.
    private func updateDrag(to point: NSPoint, freely: Bool) {
        let area = freely ? bounds : visibleArea
        switch drag {
        case .creating(let start):
            selection = created(from: start, to: point, in: area, snapping: !freely)
        case .moving(let original, let start):
            selection = moved(original, by: NSSize(width: point.x - start.x, height: point.y - start.y), in: area, snapping: !freely)
        case .resizing(let handle, let original, let start):
            let delta = NSSize(width: point.x - start.x, height: point.y - start.y)
            selection = resized(original, handle: handle, by: delta, ratio: lockedRatio, in: area, snapping: !freely)
        case nil:
            break
        }
    }

    override func mouseUp(with event: NSEvent) {
        // A click takes the window below it, or clears the selection rather than leaving a dot behind.
        if case .creating(let point) = drag, let rect = selection, rect.width < Self.minSize || rect.height < Self.minSize {
            selection = hadSelection ? nil : windowSection(at: point)
        }
        drag = nil
        updateCursor(at: event.locationInWindow)
    }

    override func mouseMoved(with event: NSEvent) {
        updateCursor(at: event.locationInWindow)
    }

    private func updateCursor(at windowPoint: NSPoint) {
        let point = convert(windowPoint, from: nil)
        if hitTest(superview?.convert(windowPoint, from: nil) ?? point) !== self {
            NSCursor.arrow.set()
        } else if let rect = selection, let handle = handle(at: point, in: rect) {
            NSCursor.frameResize(position: handle.cursorPosition, directions: .all).set()
        } else if let rect = selection, rect.contains(point) {
            NSCursor.openHand.set()
        } else {
            NSCursor.crosshair.set()
        }
    }

    override func keyDown(with event: NSEvent) {
        switch Int(event.keyCode) {
        case kVK_Escape:
            onFinish?(nil)
        case kVK_Return, kVK_ANSI_KeypadEnter:
            if drag == nil { confirm() }
        default:
            super.keyDown(with: event)
        }
    }

    // MARK: - Geometry

    /// The whole border is grabbable, not just the dots: edges resize one axis, corners both.
    func handle(at point: NSPoint, in rect: NSRect) -> Handle? {
        let slop = Self.handleSize
        guard rect.insetBy(dx: -slop, dy: -slop).contains(point) else { return nil }
        // Reaches less far inwards on small sections, so their middle can still be dragged.
        func edge(_ value: CGFloat, _ low: CGFloat, _ high: CGFloat) -> Int {
            let inner = min(slop, (high - low) / 4)
            return value <= low + inner ? -1 : (value >= high - inner ? 1 : 0)
        }
        let handle = Handle(x: edge(point.x, rect.minX, rect.maxX), y: edge(point.y, rect.minY, rect.maxY))
        return handle == Handle(x: 0, y: 0) ? nil : handle
    }

    /// The visible part of the frontmost window at the point, cut down to a locked ratio.
    func windowSection(at point: NSPoint) -> NSRect? {
        guard let window = windowFrames.first(where: { $0.contains(point) })?.intersection(visibleArea),
              window.width >= Self.minSize, window.height >= Self.minSize else { return nil }
        return lockedRatio.map { window.fitted(toRatio: $0).shrunk(into: window) } ?? window
    }

    func moved(_ original: NSRect, by delta: NSSize, in area: NSRect, snapping: Bool = true) -> NSRect {
        let fits = original.width <= area.width && original.height <= area.height
        let area = fits ? area : bounds
        let rect = original.offsetBy(dx: delta.width, dy: delta.height).moved(into: area)
        guard snapping else { return rect }
        return rect.offsetBy(
            dx: SnapEdge.offset(from: [rect.minX, rect.maxX], along: rect.minY...rect.maxY,
                                to: verticalEdges, limits: [area.minX, area.maxX], within: Self.snapDistance),
            dy: SnapEdge.offset(from: [rect.minY, rect.maxY], along: rect.minX...rect.maxX,
                                to: horizontalEdges, limits: [area.minY, area.maxY], within: Self.snapDistance)
        ).moved(into: area)
    }

    private func created(from start: NSPoint, to point: NSPoint, in area: NSRect, snapping: Bool) -> NSRect {
        // The dragged corner snaps in `resized`.
        let anchor = moved(NSRect(origin: start, size: .zero), by: .zero, in: area, snapping: snapping).origin
        let end = NSRect(origin: point, size: .zero).moved(into: area).origin
        // Without a direction yet, grow towards the side with more room.
        func direction(_ from: CGFloat, _ to: CGFloat, _ middle: CGFloat) -> Int {
            from == to ? (from > middle ? -1 : 1) : (to < from ? -1 : 1)
        }
        let handle = Handle(x: direction(anchor.x, end.x, area.midX), y: direction(anchor.y, end.y, area.midY))
        let delta = NSSize(width: end.x - anchor.x, height: end.y - anchor.y)
        return resized(NSRect(origin: anchor, size: .zero), handle: handle, by: delta, ratio: lockedRatio, in: area, snapping: snapping, minSize: 0)
    }

    /// Only the dragged edges are held inside `area`; the others stay where they were put.
    func resized(
        _ original: NSRect, handle: Handle, by delta: NSSize, ratio: CGFloat?, in area: NSRect,
        snapping: Bool = true, minSize: CGFloat = minSize
    ) -> NSRect {
        let distance = snapping ? Self.snapDistance : 0
        var delta = delta
        if snapping {
            // Where the dragged edges would end up, to only snap to windows beside the section.
            let left = original.minX + (handle.x < 0 ? delta.width : 0), right = original.maxX + (handle.x > 0 ? delta.width : 0)
            let bottom = original.minY + (handle.y < 0 ? delta.height : 0), top = original.maxY + (handle.y > 0 ? delta.height : 0)
            if handle.x != 0 {
                delta.width += SnapEdge.offset(from: [handle.x < 0 ? left : right], along: min(bottom, top)...max(bottom, top),
                                               to: verticalEdges, within: distance)
            }
            if handle.y != 0 {
                delta.height += SnapEdge.offset(from: [handle.y < 0 ? bottom : top], along: min(left, right)...max(left, right),
                                                to: horizontalEdges, within: distance)
            }
        }
        let x = ResizeAxis(low: original.minX, high: original.maxX, direction: handle.x,
                           area: (area.minX, area.maxX), screen: (bounds.minX, bounds.maxX), minSize: minSize)
        let y = ResizeAxis(low: original.minY, high: original.maxY, direction: handle.y,
                           area: (area.minY, area.maxY), screen: (bounds.minY, bounds.maxY), minSize: minSize)
        var width = x.length(draggedBy: delta.width, snapping: distance)
        var height = y.length(draggedBy: delta.height, snapping: distance)
        if let ratio {
            if handle.y == 0 { height = width / ratio } else if handle.x != 0 { height = max(height, width / ratio) }
            height = min(max(height, minSize, minSize / ratio), y.maxLength, x.maxLength / ratio)
            width = height * ratio
        }
        return NSRect(x: x.origin(length: width), y: y.origin(length: height), width: width, height: height)
    }

    // MARK: - Drawing

    override func draw(_ dirtyRect: NSRect) {
        guard let context = NSGraphicsContext.current?.cgContext else { return }
        let tint = NSColor(AppSettings.currentBorderColor)

        NSColor.black.withAlphaComponent(0.45).setFill()
        bounds.fill()

        guard let rect = selection, rect.width > 0, rect.height > 0 else { return }

        context.saveGState()
        context.setBlendMode(.clear)
        context.fill(rect)
        context.restoreGState()

        tint.withAlphaComponent(0.15).setFill()
        rect.fill()

        tint.setStroke()
        let border = NSBezierPath(rect: rect)
        border.lineWidth = 2
        border.stroke()

        tint.setFill()
        for x in -1...1 {
            for y in -1...1 where !(x == 0 && y == 0) {
                let center = NSPoint(
                    x: x == 0 ? rect.midX : (x < 0 ? rect.minX : rect.maxX),
                    y: y == 0 ? rect.midY : (y < 0 ? rect.minY : rect.maxY)
                )
                NSBezierPath(ovalIn: NSRect(
                    x: center.x - Self.handleSize / 2, y: center.y - Self.handleSize / 2,
                    width: Self.handleSize, height: Self.handleSize
                )).fill()
            }
        }

        drawSizeLabel(for: rect)
    }

    private func drawSizeLabel(for rect: NSRect) {
        let text = "\(Int(rect.width.rounded())) × \(Int(rect.height.rounded()))"
        let attributes: [NSAttributedString.Key: Any] = [
            .font: NSFont.monospacedDigitSystemFont(ofSize: 12, weight: .medium),
            .foregroundColor: NSColor.white
        ]
        let textSize = text.size(withAttributes: attributes)
        let padding: CGFloat = 4
        var labelOrigin = NSPoint(x: rect.minX, y: rect.maxY + 6)
        if labelOrigin.y + textSize.height + padding * 2 > bounds.maxY {
            labelOrigin.y = rect.minY - textSize.height - padding * 2 - 6
        }
        let labelRect = NSRect(x: labelOrigin.x, y: labelOrigin.y, width: textSize.width + padding * 2, height: textSize.height + padding * 2)
        NSColor.black.withAlphaComponent(0.6).setFill()
        NSBezierPath(roundedRect: labelRect, xRadius: 4, yRadius: 4).fill()
        text.draw(at: NSPoint(x: labelRect.minX + padding, y: labelRect.minY + padding), withAttributes: attributes)
    }
}

extension SectionSelectorView.Handle {
    var cursorPosition: NSCursor.FrameResizePosition {
        switch (x, y) {
        case (-1, -1): .bottomLeft
        case (-1, 1): .topLeft
        case (-1, _): .left
        case (1, -1): .bottomRight
        case (1, 1): .topRight
        case (1, _): .right
        case (_, -1): .bottom
        default: .top
        }
    }
}

/// A visible piece of a vertical window edge. Horizontal ones are treated as vertical edges of transposed windows.
struct SnapEdge: Equatable {
    let position: CGFloat
    let span: ClosedRange<CGFloat>

    /// Shorter pieces peeking out between other windows are not worth snapping to.
    private static let minLength: CGFloat = 20

    /// The left and right edges of the windows, listed from front to back, without the covered parts.
    static func visible(of windows: [NSRect]) -> [SnapEdge] {
        windows.enumerated().flatMap { index, window in
            [window.minX, window.maxX].flatMap { x in
                var pieces = [(window.minY, window.maxY)]
                for cover in windows[..<index] where cover.minX < x && x < cover.maxX {
                    pieces = pieces.flatMap { [($0.0, min($0.1, cover.minY)), (max($0.0, cover.maxY), $0.1)] }
                        .filter { $0.0 < $0.1 }
                }
                return pieces.filter { $0.1 - $0.0 >= minLength }.map { SnapEdge(position: x, span: $0.0...$0.1) }
            }
        }
    }

    /// The shortest way from one of the positions to an edge beside the section or to one of the limits, 0 if none is close.
    static func offset(
        from positions: [CGFloat], along span: ClosedRange<CGFloat>, to edges: [SnapEdge], limits: [CGFloat] = [], within distance: CGFloat
    ) -> CGFloat {
        let targets = edges.filter { $0.span.overlaps(span) }.map(\.position) + limits
        return targets.flatMap { target in positions.map { target - $0 } }
            .filter { abs($0) < distance }
            .min { abs($0) < abs($1) } ?? 0
    }
}

/// One axis of a resize: how long the section may get and where it then starts.
private struct ResizeAxis {
    let low: CGFloat, high: CGFloat
    let direction: Int
    let limits: (low: CGFloat, high: CGFloat)
    let minSize: CGFloat

    init(
        low: CGFloat, high: CGFloat, direction: Int,
        area: (low: CGFloat, high: CGFloat), screen: (low: CGFloat, high: CGFloat), minSize: CGFloat
    ) {
        self.low = low
        self.high = high
        self.direction = direction
        self.minSize = minSize
        // A section placed with Shift can lie beyond the area; then only the screen limits it.
        let fits = switch direction {
        case -1: high - area.low >= minSize
        case 1: area.high - low >= minSize
        default: low >= area.low - 0.5 && high <= area.high + 0.5
        }
        limits = fits ? area : screen
    }

    var maxLength: CGFloat {
        switch direction {
        case -1: high - limits.low
        case 1: limits.high - low
        default: limits.high - limits.low
        }
    }

    func length(draggedBy delta: CGFloat, snapping distance: CGFloat) -> CGFloat {
        guard direction != 0 else { return high - low }
        let length = high - low + CGFloat(direction) * delta
        return max(length > maxLength - distance ? maxLength : length, minSize)
    }

    func origin(length: CGFloat) -> CGFloat {
        switch direction {
        case -1: high - length
        case 1: low
        default: max(limits.low, min((low + high - length) / 2, limits.high - length))
        }
    }
}

// MARK: - Controls

/// The control bar shown at the bottom of the overlay while a section is being set up.
/// One glass container, so the delete and confirm buttons separate from the bar like
/// droplets when a section appears and melt back into it when it is gone.
private struct SelectionControls: View {
    let hasSelection: Bool
    let lockedRatio: CGFloat?
    let currentRatio: () -> CGFloat?
    let onRatio: (CGFloat?) -> Void
    let onRotate: () -> Void
    let onDelete: () -> Void
    let onConfirm: () -> Void

    /// Inline rather than a menu or popover: menu windows sit below the overlay's window level.
    @State private var showsRatios = false

    private static let presets: [(String, CGFloat)] = [
        ("21:9", 21 / 9), ("16:9", 16 / 9), ("16:10", 16 / 10),
        ("3:2", 3 / 2), ("4:3", 4 / 3), ("1:1", 1)
    ]

    static func isPreset(_ ratio: CGFloat) -> Bool {
        presets.contains { matches($0.1, ratio) }
    }

    /// A rotated preset still counts as that preset.
    private static func matches(_ preset: CGFloat, _ ratio: CGFloat) -> Bool {
        abs(preset - ratio) < 0.001 || abs(preset - 1 / ratio) < 0.001
    }

    private static let gap: CGFloat = 14
    private static let barSize = CGSize(width: 84, height: 40)
    /// From the centre of the bar to the centre of a button beside it.
    private static let buttonOffset = barSize.width / 2 + gap + 20

    // Buttons and ratios are always there, tucked away inside the bar's own glass while
    // hidden. Inserting them instead would make the glass fade in or grow from a corner.
    var body: some View {
        // Below the gap, so the shapes only merge while animating, not at rest.
        GlassEffectContainer(spacing: 8) {
            ZStack(alignment: .bottom) {
                ratios
                ZStack {
                    action("xmark", label: "Delete", tint: .red, side: -1, action: onDelete)
                    action("checkmark", label: "Confirm", tint: .blue, side: 1, action: onConfirm)
                    bar
                }
            }
        }
        .padding(8)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
        // Swallows clicks between the buttons; falling through they would start a
        // zero-sized selection and wipe the existing one on mouse up.
        .background(alignment: .bottom) {
            Color.clear
                .frame(width: 2 * Self.buttonOffset + 56, height: Self.barSize.height + 16 + (showsRatios ? Self.barSize.height + Self.gap : 0))
                .contentShape(.rect)
                .onTapGesture {}
        }
        // Delete and confirm keep their sides in right-to-left languages.
        .environment(\.layoutDirection, .leftToRight)
        .animation(.bouncy(duration: 0.45), value: hasSelection)
        .animation(.bouncy(duration: 0.45), value: showsRatios)
    }

    private var bar: some View {
        HStack(spacing: 2) {
            tool("aspectratio", active: lockedRatio != nil) { showsRatios.toggle() }
            tool("rotate.right", enabled: hasSelection, action: onRotate)
        }
        .frame(width: Self.barSize.width, height: Self.barSize.height)
        .glassEffect(.regular.interactive(), in: .capsule)
    }

    private var ratios: some View {
        HStack(spacing: 4) {
            chip("Free", selected: lockedRatio == nil) { onRatio(nil) }
            ForEach(Self.presets, id: \.0) { title, ratio in
                let selected = lockedRatio.map { Self.matches($0, ratio) } ?? false
                chip(LocalizedStringKey(title), selected: selected) { onRatio(selected ? nil : ratio) }
            }
            let custom = lockedRatio.map { !Self.isPreset($0) } ?? false
            // Read on click: the bar isn't rebuilt while the section is being resized.
            chip("Current", selected: custom) { onRatio(custom ? nil : currentRatio()) }
                .disabled(!hasSelection)
                .opacity(hasSelection ? 1 : 0.35)
        }
        .padding(5)
        .fixedSize()
        .opacity(showsRatios ? 1 : 0)
        .frame(width: showsRatios ? nil : Self.barSize.width, height: Self.barSize.height)
        .clipShape(.capsule)
        .contentShape(.capsule)
        .onTapGesture {}
        .glassEffect(.regular, in: .capsule)
        .offset(y: showsRatios ? -(Self.barSize.height + Self.gap) : 0)
        .allowsHitTesting(showsRatios)
        .accessibilityHidden(!showsRatios)
    }

    /// Prominent coloured glass: the two decisions, delete and confirm.
    private func action(_ symbol: String, label: LocalizedStringKey, tint: Color, side: CGFloat, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 15, weight: .bold))
                .foregroundStyle(.white)
                .frame(width: 40, height: 40)
                .contentShape(.circle)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
        // Not `.tint` on the glass: animating tinted glass out of the container logs
        // "glassEffect() tried to update multiple times per frame".
        .background(tint.opacity(0.75), in: .circle)
        .opacity(hasSelection ? 1 : 0)
        .glassEffect(.regular.interactive(), in: .circle)
        .offset(x: hasSelection ? side * Self.buttonOffset : 0)
        .allowsHitTesting(hasSelection)
        .accessibilityHidden(!hasSelection)
    }

    private func tool(_ symbol: String, active: Bool = false, enabled: Bool = true, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 15, weight: .medium))
                .foregroundStyle(active ? AnyShapeStyle(.tint) : AnyShapeStyle(.white))
                .frame(width: 36, height: 30)
                .background(active ? .white.opacity(0.22) : .clear, in: Capsule())
                .contentShape(.capsule)
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
        .opacity(enabled ? 1 : 0.35)
    }

    private func chip(_ title: LocalizedStringKey, selected: Bool, action: @escaping () -> Void) -> some View {
        Button(title, action: action)
            .buttonStyle(.plain)
            .font(.system(size: 12, weight: .medium))
            .foregroundStyle(selected ? AnyShapeStyle(.tint) : AnyShapeStyle(.white))
            .padding(.horizontal, 11)
            .padding(.vertical, 6)
            .background(selected ? .white.opacity(0.22) : .clear, in: Capsule())
            .contentShape(.capsule)
    }
}

extension NSRect {
    var transposed: NSRect { NSRect(x: minY, y: minX, width: height, height: width) }
    var center: NSPoint { NSPoint(x: midX, y: midY) }

    func centered(on point: NSPoint) -> NSRect {
        NSRect(x: point.x - width / 2, y: point.y - height / 2, width: width, height: height)
    }

    /// Keeps the height and the center, and adapts the width to the given width/height ratio.
    func fitted(toRatio ratio: CGFloat) -> NSRect {
        NSRect(x: 0, y: 0, width: height * ratio, height: height).centered(on: center)
    }

    var roundedToPoints: NSRect {
        NSRect(x: minX.rounded(), y: minY.rounded(), width: width.rounded(), height: height.rounded())
    }

    /// Pushed back inside the area.
    func moved(into area: NSRect) -> NSRect {
        var rect = self
        if minX < area.minX { rect.origin.x = area.minX } else if maxX > area.maxX { rect.origin.x = area.maxX - width }
        if minY < area.minY { rect.origin.y = area.minY } else if maxY > area.maxY { rect.origin.y = area.maxY - height }
        return rect
    }

    /// Scaled down, if necessary, and moved to lie inside the area. Keeps the ratio.
    func shrunk(into area: NSRect) -> NSRect {
        let scale = min(1, area.width / width, area.height / height)
        return NSRect(x: 0, y: 0, width: width * scale, height: height * scale).centered(on: center).moved(into: area)
    }
}
