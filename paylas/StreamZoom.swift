//
//  StreamZoom.swift
//  paylas
//
//  Magnifies the stream, either as a whole or in a round lens at the mouse. Your own
//  screen stays as it is. All positions are fractions of the section from its bottom left.
//

import CoreGraphics
import Observation

struct ZoomSettings: Codable, Equatable {
    enum Mode: Codable { case screen, lens }
    static let lensRange = 100.0...600.0

    var mode = Mode.screen
    /// Whether the visible part follows the mouse on its own, or only while the keys are held.
    var followsMouse = true
    /// Diameters in points on the screen.
    var lensSizes = [160.0, 260.0, 400.0]
    var lensIndex = 1

    var lensSize: Double { lensSizes[lensIndex] }
}

@Observable
final class StreamZoom {
    struct Lens: Equatable {
        let center: CGPoint
        /// In points on the screen.
        let diameter: CGFloat
        let level: CGFloat
    }

    static let levels: ClosedRange<CGFloat> = 1...5
    private static let startLevel: CGFloat = 2
    /// The mouse pushes the visible part along when it comes closer to its edge than this fraction of it.
    private static let pushZone: CGFloat = 0.2
    /// How much of the remaining way is covered in each step, 60 times a second.
    private static let smoothing: CGFloat = 0.18
    private static let everything = CGRect(x: 0, y: 0, width: 1, height: 1)

    var settings = AppSettings.zoomSettings {
        didSet { AppSettings.zoomSettings = settings }
    }
    private(set) var level = startLevel

    /// What the viewers see right now, on its way to `target`.
    @ObservationIgnored private(set) var visible = everything
    @ObservationIgnored private(set) var lens: Lens?
    @ObservationIgnored private var center = CGPoint(x: 0.5, y: 0.5)
    @ObservationIgnored private var lastMouse: CGPoint?
    @ObservationIgnored private var isOn = false

    func reset() {
        level = Self.startLevel
        visible = Self.everything
        lens = nil
        lastMouse = nil
        isOn = false
    }

    private var target: CGRect {
        guard isOn, settings.mode == .screen else { return Self.everything }
        return CGRect(x: 0, y: 0, width: 1 / level, height: 1 / level).centered(on: center).moved(into: Self.everything)
    }

    /// Called for every frame.
    /// - Parameters:
    ///   - mouse: Nil while it is outside the section.
    ///   - isHeld: Whether the keys for zooming and moving are held.
    func step(isOn: Bool, mouse: CGPoint?, isHeld: Bool) {
        if isOn, !self.isOn {
            level = Self.startLevel
            center = mouse ?? CGPoint(x: 0.5, y: 0.5)
        }
        self.isOn = isOn
        if isOn, let mouse, settings.mode == .screen {
            // From where it really is: it may have been pushed off the edge.
            center = target.center
            if settings.followsMouse {
                push(to: mouse)
            } else if isHeld, let lastMouse {
                center.x += mouse.x - lastMouse.x
                center.y += mouse.y - lastMouse.y
            }
        }
        lastMouse = mouse
        lens = isOn && settings.mode == .lens ? mouse.map { Lens(center: $0, diameter: settings.lensSize, level: level) } : nil
        visible = visible.approaching(target, by: Self.smoothing)
    }

    private func push(to mouse: CGPoint) {
        let inner = target.insetBy(dx: target.width * Self.pushZone, dy: target.height * Self.pushZone)
        center.x += mouse.x - min(max(mouse.x, inner.minX), inner.maxX)
        center.y += mouse.y - min(max(mouse.y, inner.minY), inner.maxY)
    }

    /// Zooms around the mouse, so that what is below it stays in place.
    func scale(by factor: CGFloat, around mouse: CGPoint) {
        let old = level
        level = min(max(level * factor, Self.levels.lowerBound), Self.levels.upperBound)
        center.x = mouse.x + (center.x - mouse.x) * old / level
        center.y = mouse.y + (center.y - mouse.y) * old / level
    }

    func resetLevel() { level = 1 }
}

private extension CGRect {
    func approaching(_ target: CGRect, by fraction: CGFloat) -> CGRect {
        func value(_ from: CGFloat, _ to: CGFloat) -> CGFloat {
            abs(to - from) < 0.0005 ? to : from + (to - from) * fraction
        }
        return CGRect(x: value(minX, target.minX), y: value(minY, target.minY),
                      width: value(width, target.width), height: value(height, target.height))
    }
}
