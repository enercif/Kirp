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
        let area = selector().visibleArea
        let rect = CGRect(x: 300, y: 200, width: 100, height: 100)
        #expect(rect.moved(into: area, snapping: 12) == rect)
        #expect(rect.offsetBy(dx: 490, dy: 0).moved(into: area, snapping: 12).maxX == 900)
        #expect(rect.offsetBy(dx: -999, dy: -999).moved(into: area, snapping: 12).origin == CGPoint(x: 0, y: 70))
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
}
