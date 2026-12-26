//
//  PaylasTests.swift
//  paylasTests
//
//  Created by Enis Erdem Ciftci on 15.09.26.
//

import CoreGraphics
import SwiftUI
import Testing
@testable import paylas

struct PaylasTests {

    @Test func flipsRectBetweenBottomLeftAndTopLeftOrigin() {
        let rect = CGRect(x: 10, y: 100, width: 200, height: 50)
        #expect(rect.flipped(inContainerHeight: 1000) == CGRect(x: 10, y: 850, width: 200, height: 50))
        #expect(rect.flipped(inContainerHeight: 1000).flipped(inContainerHeight: 1000) == rect)
    }

    @Test func colorSurvivesRawValueRoundTrip() throws {
        let color = Color(.sRGB, red: 0.2, green: 0.4, blue: 0.6, opacity: 1)
        let restored = try #require(Color(rawValue: color.rawValue))
        // Float rounding drifts in the ~1e-8 range per round trip, which is invisible.
        let original = color.rawValue.split(separator: ",").compactMap { Double($0) }
        let roundTripped = restored.rawValue.split(separator: ",").compactMap { Double($0) }
        #expect(original.count == 4)
        #expect(zip(original, roundTripped).allSatisfy { abs($0 - $1) < 1e-4 })
        #expect(Color(rawValue: "kaputt") == nil)
    }

    @MainActor @Test func fitsRectToRatioByAdaptingItsWidth() {
        let fitted = CGRect(x: 100, y: 100, width: 400, height: 360).fitted(toRatio: 16 / 9)
        // The height is what the user dragged, so only the width moves.
        #expect(fitted.height == 360)
        #expect(fitted.width == 640)
        #expect(fitted.center == CGPoint(x: 300, y: 280))
    }

    /// 900x600 screen with a 30pt menu bar and a 70pt Dock.
    @MainActor private func selector() -> SectionSelectorView {
        let view = SectionSelectorView(frame: CGRect(x: 0, y: 0, width: 900, height: 600))
        view.visibleArea = CGRect(x: 0, y: 70, width: 900, height: 500)
        return view
    }

    @MainActor @Test func movingSnapsToTheAreaAndNeverLeavesIt() {
        let view = selector(), area = view.visibleArea
        let rect = CGRect(x: 300, y: 200, width: 100, height: 100)
        func moved(_ x: CGFloat, _ y: CGFloat, snapping: Bool = true) -> CGRect {
            view.moved(rect, by: CGSize(width: x, height: y), in: area, snapping: snapping)
        }
        #expect(moved(0, 0) == rect)
        #expect(moved(490, 0).maxX == 900)
        #expect(moved(490, 0, snapping: false).maxX == 890)
        #expect(moved(-999, -999).origin == CGPoint(x: 0, y: 70))
    }

    @MainActor @Test func snapsToVisibleWindowEdgesOnly() {
        let view = selector(), area = view.visibleArea
        // The front window covers the right edge of the other one from y 100 to 300.
        view.windowFrames = [CGRect(x: 350, y: 100, width: 300, height: 200), CGRect(x: 100, y: 100, width: 400, height: 400)]
        let rect = CGRect(x: 200, y: 320, width: 100, height: 100)
        func right(_ rect: CGRect, _ delta: CGFloat, snapping: Bool = true) -> CGFloat {
            view.resized(rect, handle: .init(x: 1, y: 0), by: CGSize(width: delta, height: 0), ratio: nil, in: area, snapping: snapping).maxX
        }
        #expect(right(rect, 192) == 500)
        #expect(right(rect, 180) == 480)
        #expect(right(rect, 192, snapping: false) == 492)
        #expect(right(rect.offsetBy(dx: 0, dy: -200), 192) == 492)
        // Moving: the left edge onto the window's, and the top onto the one of the front window.
        let small = CGRect(x: 400, y: 200, width: 50, height: 50)
        #expect(view.moved(small, by: CGSize(width: -45, height: 45), in: area) == CGRect(x: 350, y: 250, width: 50, height: 50))
    }

    @MainActor @Test func clickTakesTheFrontmostWindow() {
        let view = selector()
        view.windowFrames = [CGRect(x: 350, y: 100, width: 300, height: 200), CGRect(x: 100, y: 0, width: 400, height: 400)]
        #expect(view.windowSection(at: CGPoint(x: 400, y: 200)) == CGRect(x: 350, y: 100, width: 300, height: 200))
        // Without the part below the Dock.
        #expect(view.windowSection(at: CGPoint(x: 200, y: 200)) == CGRect(x: 100, y: 70, width: 400, height: 330))
        #expect(view.windowSection(at: CGPoint(x: 800, y: 200)) == nil)
    }

    @MainActor @Test func reshapedSectionShrinksIntoTheAreaKeepingItsRatio() {
        let area = selector().visibleArea
        let rect = CGRect(x: 600, y: 70, width: 200, height: 500).fitted(toRatio: 21 / 9).shrunk(into: area)
        #expect(rect.width == 900)
        #expect(abs(rect.width / rect.height - 21 / 9) < 0.001)
        #expect(area.contains(rect))
    }

    @MainActor @Test func resizingLimitsOnlyTheDraggedEdge() {
        let view = selector()
        // Reaches under the menu bar, as placed with Shift.
        let rect = CGRect(x: 100, y: 300, width: 200, height: 300)
        let bottom = view.resized(rect, handle: .init(x: 0, y: -1), by: CGSize(width: 0, height: -400), ratio: nil, in: view.visibleArea)
        #expect(bottom == CGRect(x: 100, y: 70, width: 200, height: 530))
        let top = view.resized(rect, handle: .init(x: 0, y: 1), by: CGSize(width: 0, height: 0), ratio: nil, in: view.visibleArea)
        #expect(top.maxY == 570)
    }

    @MainActor @Test func resizingKeepsTheLockedRatioAtTheEdges() {
        let view = selector()
        let rect = CGRect(x: 100, y: 200, width: 200, height: 100)
        for x in -1...1 {
            for y in -1...1 where !(x == 0 && y == 0) {
                let delta = CGSize(width: x * 2000, height: y * 2000)
                let result = view.resized(rect, handle: .init(x: x, y: y), by: delta, ratio: 2, in: view.visibleArea)
                #expect(abs(result.width / result.height - 2) < 0.001)
                #expect(view.visibleArea.insetBy(dx: -0.01, dy: -0.01).contains(result))
            }
        }
    }

    @MainActor @Test func theWholeBorderIsGrabbable() {
        let view = selector()
        let rect = CGRect(x: 100, y: 100, width: 400, height: 300)
        #expect(view.handle(at: CGPoint(x: 100, y: 180), in: rect) == .init(x: -1, y: 0))
        #expect(view.handle(at: CGPoint(x: 230, y: 400), in: rect) == .init(x: 0, y: 1))
        #expect(view.handle(at: CGPoint(x: 500, y: 100), in: rect) == .init(x: 1, y: -1))
        #expect(view.handle(at: CGPoint(x: 300, y: 250), in: rect) == nil)
        #expect(view.handle(at: CGPoint(x: 50, y: 250), in: rect) == nil)
    }

    @MainActor @Test func confirmedSectionHasWholePoints() {
        let rect = CGRect(x: 176.4, y: 140.5, width: 337.91, height: 290).roundedToPoints
        #expect(rect == CGRect(x: 176, y: 141, width: 338, height: 290))
    }

    @MainActor @Test func streamWindowKeepsTheRatioOfTheSection() throws {
        let screen = try #require(NSScreen.main)
        // A small section, one taller than the screen allows, and a tiny one.
        for section in [CGSize(width: 320, height: 180), CGSize(width: 1000, height: 9000), CGSize(width: 100, height: 20)] {
            let controller = StreamWindowController(contentSize: section)
            controller.fit(to: section, on: screen)
            controller.showWindow(nil)
            let window = try #require(controller.window), size = try #require(window.contentView).frame.size
            #expect(window.contentAspectRatio == section)
            #expect(abs(size.width - size.height * section.width / section.height) <= 1)
            #expect(size.height <= screen.visibleFrame.height)
            window.close()
        }
    }

    @MainActor @Test func reusedStreamWindowKeepsItsScaleAndTopLeftCorner() throws {
        let screen = try #require(NSScreen.main)
        let controller = StreamWindowController(contentSize: CGSize(width: 400, height: 200))
        let window = try #require(controller.window)
        func size() -> CGSize { window.contentRect(forFrameRect: window.frame).size }
        controller.fit(to: CGSize(width: 400, height: 200), on: screen)
        window.setContentSize(CGSize(width: 200, height: 100))
        let area = screen.visibleFrame
        window.setFrameTopLeftPoint(CGPoint(x: area.minX + 50, y: area.maxY - 50))

        controller.fit(to: CGSize(width: 600, height: 400), on: screen)
        #expect(size() == CGSize(width: 300, height: 200))
        #expect(CGPoint(x: window.frame.minX, y: window.frame.maxY) == CGPoint(x: area.minX + 50, y: area.maxY - 50))

        // Shrunk to fit the screen, not by the user, so the scale is unaffected.
        controller.fit(to: CGSize(width: 1000, height: 90000), on: screen)
        #expect(size().height <= area.height)
        controller.fit(to: CGSize(width: 600, height: 400), on: screen)
        #expect(size() == CGSize(width: 300, height: 200))
    }

    @MainActor @Test func selectorStartsWithTheGivenSectionInsideTheScreen() throws {
        let screen = try #require(NSScreen.main)
        #expect(screen.displayUUID != nil)
        let overlay = SectionSelectorOverlay()
        /// What confirming right away delivers, after a round trip through its stored form.
        func confirmed(_ section: CGRect) throws -> CGRect? {
            var result: CGRect?
            overlay.present(on: screen, section: NSRectFromString(NSStringFromRect(section))) { result = $0 }
            let view = try #require(overlay.window?.contentView as? SectionSelectorView)
            view.onFinish?(view.selection)
            return result
        }
        let section = CGRect(x: 50, y: 60, width: 320, height: 180)
        #expect(try confirmed(section) == section)
        // Left over from a larger screen.
        let tooLarge = try #require(try confirmed(CGRect(x: 5000, y: 5000, width: 16000, height: 9000)))
        #expect(CGRect(origin: .zero, size: screen.frame.size).insetBy(dx: -0.01, dy: -0.01).contains(tooLarge))
        #expect(abs(tooLarge.width / tooLarge.height - 16.0 / 9) < 0.001)

        overlay.present(on: screen) { _ in }
        let view = try #require(overlay.window?.contentView as? SectionSelectorView)
        #expect(view.selection == nil)
        view.onFinish?(nil)
    }

    /// Drags through the points (in window coordinates) with real events, as the window would get them.
    @MainActor private func drag(_ points: [CGPoint], in window: NSWindow) throws {
        func send(_ type: NSEvent.EventType, _ point: CGPoint) throws {
            window.sendEvent(try #require(NSEvent.mouseEvent(
                with: type, location: point, modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
                windowNumber: window.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: 1
            )))
        }
        try send(.leftMouseDown, points[0])
        for point in points.dropFirst() { try send(.leftMouseDragged, point) }
        try send(.leftMouseUp, points[points.count - 1])
    }

    @MainActor @Test func drawsErasesAndUndoes() throws {
        let screen = try #require(NSScreen.main)
        let controller = StreamController(), tools = controller.tools
        let streamView = StreamContentView(), copy = streamView.strokesViews[0]
        streamView.setFrameSize(CGSize(width: 200, height: 100))
        streamView.layoutSubtreeIfNeeded()
        let window = SectionOverlayWindow(
            rect: CGRect(x: 100, y: 100, width: 400, height: 200), screen: screen, controller: controller, streamView: streamView
        )
        window.orderFrontRegardless()
        defer { window.close() }
        let view = window.drawingView
        func inSection(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: 100 + x, y: 100 + y) }
        let center = CGPoint(x: 300, y: screen.frame.height - 200)
        window.update(mouse: center)
        #expect(window.ignoresMouseEvents && window.model.isMouseNear)

        controller.isDrawing = true
        #expect(tools.tool == .pen)
        window.update(mouse: center)
        #expect(!window.ignoresMouseEvents)
        window.update(mouse: .zero)
        #expect(window.ignoresMouseEvents)

        try drag([inSection(100, 100), inSection(200, 100), inSection(300, 100)], in: window)
        try drag([inSection(150, 150), inSection(300, 150)], in: window)
        #expect(view.strokes.map(\.points.count) == [3, 2])

        // The stream window shows the same, at its own size.
        #expect(copy.strokes == view.strokes)
        let shape = try #require(copy.shapes[view.strokes[0].id])
        #expect(try #require(shape.path).boundingBox.minX == 50)
        let width = shape.lineWidth
        copy.setFrameSize(CGSize(width: 400, height: 200))
        copy.layout()
        #expect(abs(shape.lineWidth - 2 * width) < 0.01)

        // Crosses only the first stroke, between two mouse positions.
        tools.select(.eraser)
        try drag([inSection(250, 60), inSection(250, 130)], in: window)
        #expect(view.strokes.map(\.points.count) == [2])
        view.deleteAll()
        #expect(view.strokes.isEmpty && copy.shapes.isEmpty)
        view.undo()
        #expect(view.strokes.map(\.points.count) == [2])
        let commandZ = try #require(NSEvent.keyEvent(
            with: .keyDown, location: .zero, modifierFlags: .command, timestamp: 0, windowNumber: window.windowNumber,
            context: nil, characters: "z", charactersIgnoringModifiers: "z", isARepeat: false, keyCode: 6
        ))
        #expect(window.performKeyEquivalent(with: commandZ))
        #expect(view.strokes.map(\.points.count) == [3, 2])

        tools.select(.laser)
        try drag([inSection(100, 100), inSection(200, 100)], in: window)
        #expect(view.strokes.count == 2 && copy.strokes.count == 2)

        // Drawings outlive the mode, but not the section.
        controller.isZooming = true
        controller.isZooming = false
        #expect(tools.tool == nil && copy.strokes.count == 2)
        _ = DrawingView(tools: tools, streamCopies: [copy])
        #expect(copy.strokes.isEmpty)
    }

    private static let area = CGRect(x: 0, y: 30, width: 900, height: 500)

    @MainActor @Test func barsDockAtTheClosestCornerAndEdge() {
        let section = CGRect(x: 100, y: 100, width: 600, height: 300)
        func dropped(_ x: CGFloat, _ y: CGFloat) -> BarPlacement { BarPlacement(droppedAt: CGPoint(x: x, y: y), in: section) }
        #expect(dropped(200, 110) == BarPlacement(corner: .topLeft))
        #expect(dropped(110, 200) == BarPlacement(corner: .topLeft, isVertical: true))
        #expect(dropped(690, 300) == BarPlacement(corner: .bottomRight, isVertical: true))
        #expect(dropped(200, 390).frame(length: 200, in: section, area: Self.area) == CGRect(x: 110, y: 350, width: 200, height: 40))
        #expect(dropped(690, 300).frame(length: 200, in: section, area: Self.area) == CGRect(x: 650, y: 190, width: 40, height: 200))
    }

    @MainActor @Test func barsThatDoNotFitDockOutsideButOnTheScreen() {
        let section = CGRect(x: 100, y: 100, width: 150, height: 100)
        func frame(_ corner: BarPlacement.Corner, _ isVertical: Bool = false) -> CGRect {
            BarPlacement(corner: corner, isVertical: isVertical).frame(length: 200, in: section, area: Self.area)
        }
        #expect(frame(.topLeft) == CGRect(x: 100, y: 50, width: 200, height: 40))
        #expect(frame(.bottomRight) == CGRect(x: 50, y: 210, width: 200, height: 40))
        #expect(frame(.topRight, true) == CGRect(x: 260, y: 100, width: 40, height: 200))
        let atTheEdge = BarPlacement(corner: .topLeft).frame(length: 200, in: section.offsetBy(dx: -100, dy: -70), area: Self.area)
        #expect(Self.area.contains(atTheEdge))
    }

    @MainActor @Test func barsGiveWayClockwise() {
        let section = CGRect(x: 100, y: 100, width: 700, height: 300)
        func avoiding(_ bar: BarPlacement, _ other: BarPlacement, in section: CGRect) -> BarPlacement {
            bar.avoiding(other, length: 136, otherLength: 493, in: section, area: Self.area)
        }
        let topLeft = BarPlacement(corner: .topLeft)
        #expect(avoiding(topLeft, topLeft, in: section) == BarPlacement(corner: .topRight))
        #expect(avoiding(topLeft, BarPlacement(corner: .topLeft, isVertical: true), in: section).corner == .topRight)
        // Both fit in the upper row of a wide section, but not of a narrow one.
        let narrow = CGRect(x: 100, y: 100, width: 520, height: 300)
        #expect(avoiding(BarPlacement(corner: .topRight), topLeft, in: narrow) == BarPlacement(corner: .bottomRight))
    }

    /// Runs until the smoothing has settled.
    @MainActor private func settle(_ zoom: StreamZoom, mouse: CGPoint?, isHeld: Bool = false, isOn: Bool = true) {
        for _ in 0..<120 { zoom.step(isOn: isOn, mouse: mouse, isHeld: isHeld) }
    }

    @MainActor @Test func zoomFollowsTheMouseOnlyNearTheEdge() {
        let zoom = StreamZoom(), saved = zoom.settings
        defer { zoom.settings = saved }
        zoom.settings = ZoomSettings()
        settle(zoom, mouse: CGPoint(x: 0.5, y: 0.5))
        let start = CGRect(x: 0.25, y: 0.25, width: 0.5, height: 0.5)
        #expect(zoom.visible == start)
        settle(zoom, mouse: CGPoint(x: 0.6, y: 0.5))
        #expect(zoom.visible == start)
        // The outer fifth is 0.1 wide.
        settle(zoom, mouse: CGPoint(x: 0.7, y: 0.5))
        #expect(abs(zoom.visible.maxX - 0.8) < 0.001 && zoom.visible.minY == 0.25)
        settle(zoom, mouse: CGPoint(x: 1, y: 1))
        #expect(zoom.visible == CGRect(x: 0.5, y: 0.5, width: 0.5, height: 0.5))
        settle(zoom, mouse: nil)
        #expect(zoom.visible.minX == 0.5)
        settle(zoom, mouse: nil, isOn: false)
        #expect(zoom.visible == CGRect(x: 0, y: 0, width: 1, height: 1))
    }

    @MainActor @Test func zoomMovesByHandOnlyWhileTheKeysAreHeld() {
        let zoom = StreamZoom(), saved = zoom.settings
        defer { zoom.settings = saved }
        zoom.settings = ZoomSettings(followsMouse: false)
        settle(zoom, mouse: CGPoint(x: 0.5, y: 0.5))
        settle(zoom, mouse: CGPoint(x: 0.9, y: 0.5))
        #expect(zoom.visible.minX == 0.25)
        settle(zoom, mouse: CGPoint(x: 0.8, y: 0.5), isHeld: true)
        #expect(abs(zoom.visible.minX - 0.15) < 0.001)
    }

    @MainActor @Test func zoomKeepsWhatIsBelowTheMouseAndItsLimits() {
        let zoom = StreamZoom(), mouse = CGPoint(x: 0.4, y: 0.6), saved = zoom.settings
        defer { zoom.settings = saved }
        zoom.settings = ZoomSettings(followsMouse: false)
        settle(zoom, mouse: CGPoint(x: 0.5, y: 0.5))
        func place() -> CGPoint { CGPoint(x: (mouse.x - zoom.visible.minX) / zoom.visible.width, y: (mouse.y - zoom.visible.minY) / zoom.visible.height) }
        let before = place()
        zoom.scale(by: 1.5, around: mouse)
        settle(zoom, mouse: mouse)
        #expect(abs(place().x - before.x) < 0.01 && abs(place().y - before.y) < 0.01)
        zoom.scale(by: 100, around: mouse)
        #expect(zoom.level == 5)
        zoom.scale(by: 0.001, around: mouse)
        settle(zoom, mouse: mouse)
        #expect(zoom.level == 1 && zoom.visible == CGRect(x: 0, y: 0, width: 1, height: 1))
        zoom.settings.mode = .lens
        zoom.step(isOn: true, mouse: mouse, isHeld: false)
        #expect(zoom.lens?.center == mouse)
        zoom.step(isOn: true, mouse: nil, isHeld: false)
        #expect(zoom.lens == nil)
    }

    @MainActor @Test func drawingAndZoomReplaceEachOther() {
        let controller = StreamController()
        controller.toggle(.drawing)
        #expect(controller.isDrawing && controller.tools.tool == .pen)
        controller.toggle(.zoom)
        #expect(controller.isZooming && !controller.isDrawing && controller.tools.tool == nil)
        controller.isDrawing = false
        #expect(controller.isZooming)
        controller.isDrawing = true
        #expect(controller.isDrawing && !controller.isZooming)
        controller.toggle(.drawing)
        #expect(controller.mode == nil)
    }

    @MainActor @Test func sizeSliderCoversItsRangeAndClosesWhenTheMouseLeaves() throws {
        func value(_ position: CGFloat) -> Double { BarSlider.value(at: position, length: 80, in: 100...600) }
        #expect([value(-5), value(40), value(200)] == [100, 350, 600])

        let screen = try #require(NSScreen.main), controller = StreamController()
        let window = SectionOverlayWindow(
            rect: CGRect(x: 100, y: 100, width: 800, height: 400), screen: screen, controller: controller, streamView: StreamContentView()
        )
        defer { window.close() }
        window.model.toolbarLength = 200
        window.model.isEditingSize = true
        window.update(mouse: window.model.frame(of: .toolbar).center)
        #expect(window.model.isEditingSize)
        window.update(mouse: .zero)
        #expect(!window.model.isEditingSize)
    }

    @MainActor @Test func scrollingZoomsOnlyWithTheKeysInTheSection() throws {
        let screen = try #require(NSScreen.screens.first)
        let controller = StreamController(), zoom = controller.zoom
        let window = SectionOverlayWindow(
            rect: CGRect(x: 100, y: 100, width: 800, height: 400), screen: screen, controller: controller, streamView: StreamContentView()
        )
        defer { window.close() }
        controller.isZooming = true
        // Coordinates of CGEvent start at the top left.
        let center = CGPoint(x: 500, y: screen.frame.height - 300)
        func scroll(_ lines: Int32, _ flags: CGEventFlags, at point: CGPoint) throws {
            let event = try #require(CGEvent(scrollWheelEvent2Source: nil, units: .line, wheelCount: 1, wheel1: lines, wheel2: 0, wheel3: 0))
            event.flags = flags
            event.location = point
            window.sendEvent(try #require(NSEvent(cgEvent: event)))
        }
        let keys: CGEventFlags = [.maskControl, .maskAlternate], start = zoom.level
        try scroll(3, [], at: center)
        try scroll(3, keys.union(.maskShift), at: center)
        try scroll(3, keys, at: .zero)
        #expect(zoom.level == start)
        try scroll(-3, keys, at: center)
        #expect(zoom.level > start)

        // The app below only loses the mouse while the keys are held.
        window.update(mouse: center, zoomKeysHeld: true)
        #expect(!window.ignoresMouseEvents)
        window.update(mouse: center, zoomKeysHeld: false)
        #expect(window.ignoresMouseEvents)
    }
}
