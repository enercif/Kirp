//
//  BarPlacement.swift
//  paylas
//
//  Where the bars with the buttons and tools sit: in a corner of the section,
//  or anywhere inside when placed with Shift. All coordinates start at the top left.
//

import CoreGraphics
import Foundation

struct BarPlacement: Codable, Equatable {
    /// Clockwise.
    enum Corner: Int, Codable, CaseIterable {
        case topLeft, topRight, bottomRight, bottomLeft

        var isLeft: Bool { self == .topLeft || self == .bottomLeft }
        var isTop: Bool { self == .topLeft || self == .topRight }
        var next: Corner { Corner(rawValue: (rawValue + 1) % 4)! }
    }

    static let thickness: CGFloat = 40
    static let margin: CGFloat = 10

    var corner: Corner
    var isVertical = false
    /// As a fraction of the section, if the bar was placed freely.
    var center: CGPoint?

    /// The corner closest to the point, along the edge closest to it.
    /// - Parameters:
    ///   - center: Where to leave the bar instead, if it was placed freely.
    ///   - current: A freely placed bar keeps its direction.
    init(droppedAt point: CGPoint, center: CGPoint? = nil, in section: CGRect, keeping current: BarPlacement? = nil) {
        let isLeft = point.x < section.midX, isTop = point.y < section.midY
        corner = isTop ? (isLeft ? .topLeft : .topRight) : (isLeft ? .bottomLeft : .bottomRight)
        isVertical = min(abs(point.x - section.minX), abs(point.x - section.maxX)) < min(abs(point.y - section.minY), abs(point.y - section.maxY))
        if center != nil, let current { isVertical = current.isVertical }
        self.center = center.map { CGPoint(x: ($0.x - section.minX) / section.width, y: ($0.y - section.minY) / section.height) }
    }

    init(corner: Corner, isVertical: Bool = false) {
        self.corner = corner
        self.isVertical = isVertical
    }

    /// Inside the section, or outside at the same corner if it doesn't fit. Always inside `area`.
    func frame(length: CGFloat, in section: CGRect, area: CGRect) -> CGRect {
        let size = isVertical ? CGSize(width: Self.thickness, height: length) : CGSize(width: length, height: Self.thickness)
        let fits = size.width + 2 * Self.margin <= section.width && size.height + 2 * Self.margin <= section.height
        if let center {
            let point = CGPoint(x: section.minX + center.x * section.width, y: section.minY + center.y * section.height)
            let rect = CGRect(origin: .zero, size: size).centered(on: point)
            return (fits ? rect.moved(into: section) : rect).moved(into: area)
        }
        let outset = Self.thickness + Self.margin
        let box = fits ? section.insetBy(dx: Self.margin, dy: Self.margin)
            : section.insetBy(dx: isVertical ? -outset : 0, dy: isVertical ? 0 : -outset)
        return CGRect(
            x: corner.isLeft ? box.minX : box.maxX - size.width,
            y: corner.isTop ? box.minY : box.maxY - size.height,
            width: size.width, height: size.height
        ).moved(into: area)
    }

    /// The next placement clockwise that shares neither the corner nor any space with the other bar.
    func avoiding(_ other: BarPlacement, length: CGFloat, otherLength: CGFloat, in section: CGRect, area: CGRect) -> BarPlacement {
        let taken = other.frame(length: otherLength, in: section, area: area).insetBy(dx: -4, dy: -4)
        func isFree(_ placement: BarPlacement) -> Bool {
            let sharesCorner = placement.center == nil && other.center == nil && placement.corner == other.corner
            return !sharesCorner && !placement.frame(length: length, in: section, area: area).intersects(taken)
        }
        if isFree(self) { return self }
        for isVertical in [isVertical, !isVertical] {
            var candidate = BarPlacement(corner: corner, isVertical: isVertical)
            for _ in Corner.allCases {
                if isFree(candidate) { return candidate }
                candidate.corner = candidate.corner.next
            }
        }
        return self
    }
}
