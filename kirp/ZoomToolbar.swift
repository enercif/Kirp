//
//  ZoomToolbar.swift
//  kirp
//
//  The options of the zoom, in the bar that opens with it.
//

import SwiftUI

struct ZoomToolbar: View {
    static func length(for settings: ZoomSettings) -> CGFloat {
        settings.mode == .screen
            ? BarMetrics.length(buttons: 3, separators: 2, labels: 1)
            : BarMetrics.length(buttons: 2, options: 3, separators: 2, labels: 2)
    }

    @Bindable var zoom: StreamZoom
    @Binding var isEditingSize: Bool
    let isVertical: Bool

    var body: some View {
        mode("rectangle.inset.filled", label: "Magnify Whole Stream", .screen)
        mode("circle.circle", label: "Lens at the Mouse", .lens)
        BarSeparator(isVertical: isVertical)
        if zoom.settings.mode == .screen {
            BarButton(
                "cursorarrow.motionlines",
                label: zoom.settings.followsMouse ? "Follows the mouse" : "Follows the mouse only while holding ⌃⌥",
                isVertical: isVertical, active: zoom.settings.followsMouse
            ) { zoom.settings.followsMouse.toggle() }
        } else {
            BarSizes(
                name: String(localized: "Lens Size"), sizes: $zoom.settings.lensSizes, selection: $zoom.settings.lensIndex, isEditing: $isEditingSize,
                range: ZoomSettings.lensRange, text: { "\(Int($0)) pt" }, diameter: { 4 + $0 / 40 }, isVertical: isVertical
            )
        }
        BarSeparator(isVertical: isVertical)
        BarLabel(
            "\(Double(zoom.level).formatted(.number.precision(.fractionLength(1))))×",
            help: "Reset to 1×. Hold ⌃⌥ and scroll to zoom", isVertical: isVertical
        ) { zoom.resetLevel() }
    }

    private func mode(_ symbol: String, label: LocalizedStringKey, _ mode: ZoomSettings.Mode) -> some View {
        BarButton(symbol, label: label, isVertical: isVertical, active: zoom.settings.mode == mode) { zoom.settings.mode = mode }
    }
}
