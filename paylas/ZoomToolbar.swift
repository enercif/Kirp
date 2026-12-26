//
//  ZoomToolbar.swift
//  paylas
//
//  The options of the zoom, in the bar that opens with it.
//

import SwiftUI

struct ZoomToolbar: View {
    static func length(for settings: ZoomSettings) -> CGFloat {
        settings.mode == .screen
            ? BarMetrics.length(buttons: 3, separators: 2, labels: 1)
            : BarMetrics.length(buttons: 2, options: 3, separators: 2, labels: 1)
    }

    @Bindable var zoom: StreamZoom
    let isVertical: Bool

    var body: some View {
        mode("rectangle.inset.filled", label: "Ganzen Stream vergrößern", .screen)
        mode("circle.circle", label: "Lupe an der Maus", .lens)
        BarSeparator(isVertical: isVertical)
        if zoom.settings.mode == .screen {
            BarButton(
                "cursorarrow.motionlines",
                label: zoom.settings.followsMouse ? "Folgt der Maus" : "Folgt der Maus nur mit gehaltenem ⌃⌥",
                isVertical: isVertical, active: zoom.settings.followsMouse
            ) { zoom.settings.followsMouse.toggle() }
        } else {
            ForEach(zoom.settings.lensSizes.indices, id: \.self) { index in
                let size = zoom.settings.lensSizes[index]
                BarSizeOption(
                    name: "Lupengröße", value: $zoom.settings.lensSizes[index], range: ZoomSettings.lensRange,
                    text: { "\(Int($0)) pt" }, diameter: 4 + size / 40, isVertical: isVertical,
                    selected: zoom.settings.lensIndex == index
                ) { zoom.settings.lensIndex = index }
            }
        }
        BarSeparator(isVertical: isVertical)
        BarLabel(
            "\(Double(zoom.level).formatted(.number.precision(.fractionLength(1))))×",
            help: "Auf 1× zurücksetzen. ⌃⌥ halten und scrollen zum Zoomen", isVertical: isVertical
        ) { zoom.resetLevel() }
    }

    private func mode(_ symbol: String, label: String, _ mode: ZoomSettings.Mode) -> some View {
        BarButton(symbol, label: label, isVertical: isVertical, active: zoom.settings.mode == mode) { zoom.settings.mode = mode }
    }
}
