//
//  DrawingView.swift
//  paylas
//
//  Pen, eraser and laser pointer on top of the mirrored section. Part of the
//  stream window, so viewers see the drawings.
//

import AppKit
import Observation
import SwiftUI

enum DrawingTool {
    case pen, eraser, laser
}

/// What the user picks in the toolbar and expects to find again after a restart.
struct PenSettings: Codable, Equatable {
    static let widthRange = 0.5...10.0

    /// Five presets and, last, the free color, each as "r,g,b,a".
    var colors = ["1,0.23,0.19,1", "1,0.8,0,1", "0.2,0.78,0.35,1", "0,0.48,1,1", "1,1,1,1", "0.69,0.32,0.87,1"]
    var colorIndex = 0
    /// In millimetres on the screen.
    var widths = [1.0, 2.0, 4.0]
    var widthIndex = 1
    var laserDrawsLine = false

    var color: Color { Color(rawValue: colors[colorIndex]) ?? .red }
    var width: Double { widths[widthIndex] }
}

@Observable
final class DrawingTools {
    var tool: DrawingTool?
    var pen = AppSettings.penSettings {
        didSet { AppSettings.penSettings = pen }
    }

    /// A click on the active tool switches it off, except for the laser, which alternates between dot and line.
    func select(_ tool: DrawingTool) {
        if self.tool != tool {
            self.tool = tool
        } else if tool == .laser {
            pen.laserDrawsLine.toggle()
        } else {
            self.tool = nil
        }
    }
}

final class DrawingView: NSView {
    /// Points and width are fractions of the view's width, so drawings scale with the window.
    struct Stroke {
        var points: [CGPoint]
        let width: CGFloat
        let layer = CAShapeLayer()

        /// Runs through the midpoints with the points as control points, which rounds off the corners.
        func path(scale: CGFloat) -> CGPath {
            let points = points.map { CGPoint(x: $0.x * scale, y: $0.y * scale) }
            let path = CGMutablePath()
            path.move(to: points[0])
            for (point, next) in zip(points.dropFirst(), points.dropFirst(2)) {
                path.addQuadCurve(to: CGPoint(x: (point.x + next.x) / 2, y: (point.y + next.y) / 2), control: point)
            }
            // The offset makes a single click a dot: an empty line would not be drawn.
            path.addLine(to: CGPoint(x: points[points.count - 1].x + 0.01, y: points[points.count - 1].y))
            return path
        }

        func updateLayer(scale: CGFloat) {
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            layer.path = path(scale: scale)
            layer.lineWidth = width * scale
            CATransaction.commit()
        }
    }

    private static let eraserRadius: CGFloat = 6
    /// In millimetres, like the pen.
    private static let laserLineWidth: CGFloat = 1.5
    private static let laserDotWidth: CGFloat = 4
    private static let laserFade: CFTimeInterval = 1

    let tools: DrawingTools
    /// Called with true when the mouse goes down to draw and with false when it is released.
    var onDrawing: ((Bool) -> Void)?

    private let strokesLayer = CALayer()
    private(set) var strokes: [Stroke] = [] {
        didSet {
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            strokesLayer.sublayers = strokes.map(\.layer)
            CATransaction.commit()
        }
    }
    /// The strokes before each step.
    private var history: [[Stroke]] = []

    /// The tool of the running drag. Kept separately, because Esc can switch the tool off meanwhile.
    private var dragTool: DrawingTool?
    private var dragPoint = CGPoint.zero
    private var hasErased = false
    private var laser: Stroke?

    init(tools: DrawingTools) {
        self.tools = tools
        super.init(frame: .zero)
        wantsLayer = true
        layerUsesCoreImageFilters = true
        layer?.addSublayer(strokesLayer)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    // MARK: Editing

    func undo() {
        guard dragTool == nil, let last = history.popLast() else { return }
        strokes = last
        // The window may have been resized since these were last shown.
        needsLayout = true
    }

    func deleteAll() {
        guard dragTool == nil, !strokes.isEmpty else { return }
        history.append(strokes)
        strokes = []
    }

    /// Starts over for a new section, without a way back.
    func reset() {
        strokes = []
        history = []
    }

    override func layout() {
        super.layout()
        for stroke in strokes { stroke.updateLayer(scale: bounds.width) }
    }

    // MARK: Mouse

    // Without a tool the view is only looked at, and dragging moves the window.
    override func hitTest(_ point: NSPoint) -> NSView? {
        tools.tool == nil ? nil : super.hitTest(point)
    }

    override var mouseDownCanMoveWindow: Bool { tools.tool == nil }
    override var acceptsFirstResponder: Bool { true }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func resetCursorRects() {
        if tools.tool != nil { addCursorRect(bounds, cursor: .crosshair) }
    }

    override func mouseDown(with event: NSEvent) {
        guard let tool = tools.tool else { return }
        dragTool = tool
        dragPoint = convert(event.locationInWindow, from: nil)
        hasErased = false
        onDrawing?(true)

        switch tool {
        case .pen:
            history.append(strokes)
            strokes.append(stroke(at: dragPoint, width: tools.pen.width, color: NSColor(tools.pen.color)))
        case .eraser:
            erase(to: dragPoint)
        case .laser:
            let stroke = stroke(at: dragPoint, width: tools.pen.laserDrawsLine ? Self.laserLineWidth : Self.laserDotWidth, color: .systemRed)
            stroke.layer.shadowColor = NSColor.systemRed.cgColor
            stroke.layer.shadowOpacity = 1
            stroke.layer.shadowRadius = 5
            stroke.layer.shadowOffset = .zero
            layer?.addSublayer(stroke.layer)
            laser = stroke
        }
    }

    override func mouseDragged(with event: NSEvent) {
        let point = convert(event.locationInWindow, from: nil)
        switch dragTool {
        case .pen:
            strokes[strokes.count - 1].points.append(normalized(point))
            strokes[strokes.count - 1].updateLayer(scale: bounds.width)
        case .eraser:
            erase(to: point)
        case .laser:
            if tools.pen.laserDrawsLine { laser?.points.append(normalized(point)) } else { laser?.points = [normalized(point)] }
            laser?.updateLayer(scale: bounds.width)
        case nil:
            break
        }
        dragPoint = point
    }

    override func mouseUp(with event: NSEvent) {
        guard dragTool != nil else { return }
        dragTool = nil
        if let layer = laser?.layer {
            if tools.pen.laserDrawsLine { fadeOut(layer) } else { layer.removeFromSuperlayer() }
        }
        laser = nil
        onDrawing?(false)
    }

    private func normalized(_ point: CGPoint) -> CGPoint {
        CGPoint(x: point.x / bounds.width, y: point.y / bounds.width)
    }

    private func stroke(at point: CGPoint, width: CGFloat, color: NSColor) -> Stroke {
        let pointsPerMillimeter = (window?.screen ?? .main)?.pointsPerMillimeter ?? NSScreen.defaultPointsPerMillimeter
        let stroke = Stroke(points: [normalized(point)], width: width * pointsPerMillimeter / bounds.width)
        stroke.layer.fillColor = nil
        stroke.layer.strokeColor = color.cgColor
        stroke.layer.lineCap = .round
        stroke.layer.lineJoin = .round
        stroke.layer.contentsScale = window?.backingScaleFactor ?? 2
        stroke.updateLayer(scale: bounds.width)
        return stroke
    }

    /// Removes every stroke between the last mouse position and this one. One drag is one step to undo.
    private func erase(to point: CGPoint) {
        let eraser = CGMutablePath()
        eraser.move(to: dragPoint)
        eraser.addLine(to: CGPoint(x: point.x + 0.01, y: point.y))
        let area = eraser.copy(strokingWithWidth: 2 * Self.eraserRadius, lineCap: .round, lineJoin: .round, miterLimit: 10)
        let remaining = strokes.filter { stroke in
            let width = stroke.width * bounds.width
            return !stroke.path(scale: bounds.width)
                .copy(strokingWithWidth: width, lineCap: .round, lineJoin: .round, miterLimit: 10)
                .intersects(area)
        }
        guard remaining.count < strokes.count else { return }
        if !hasErased { history.append(strokes) }
        hasErased = true
        strokes = remaining
    }

    private func fadeOut(_ layer: CALayer) {
        CATransaction.begin()
        CATransaction.setCompletionBlock { layer.removeFromSuperlayer() }
        let fade = CABasicAnimation(keyPath: "opacity")
        fade.fromValue = 1
        fade.toValue = 0
        fade.duration = Self.laserFade
        // Stays invisible until the completion block has removed it.
        fade.fillMode = .forwards
        fade.isRemovedOnCompletion = false
        layer.add(fade, forKey: "fade")
        CATransaction.commit()
    }

    // MARK: Keyboard

    override func keyDown(with event: NSEvent) {
        if event.keyCode == 53, tools.tool != nil { // Esc
            tools.tool = nil
        } else {
            super.keyDown(with: event)
        }
    }

    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        guard event.charactersIgnoringModifiers == "z",
              event.modifierFlags.intersection([.command, .shift, .option, .control]) == .command
        else { return super.performKeyEquivalent(with: event) }
        undo()
        return true
    }
}

extension NSScreen {
    /// A 27 inch 5K display, for screens that report no usable size.
    static let defaultPointsPerMillimeter: CGFloat = 4.3

    var pointsPerMillimeter: CGFloat {
        guard let displayID else { return Self.defaultPointsPerMillimeter }
        let ratio = frame.width / CGDisplayScreenSize(displayID).width
        return (1...20).contains(ratio) ? ratio : Self.defaultPointsPerMillimeter
    }
}
