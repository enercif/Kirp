//
//  DrawingToolbar.swift
//  paylas
//
//  Tools for drawing on the section, in the bar that opens with the drawing mode.
//

import AppKit
import SwiftUI

/// Connects the system color panel to the pen, and lets go of it when the settings' color picker takes over.
final class PenColorPicker: NSObject {
    private let tools: DrawingTools
    /// Never shown.
    private let well = NSColorWell()

    init(tools: DrawingTools) {
        self.tools = tools
        super.init()
        well.supportsAlpha = false
        well.target = self
        well.action = #selector(colorPicked)
    }

    func open() {
        well.color = NSColor(tools.pen.color)
        // Menu bar apps are not active by default, and the color panel hides while its app is inactive.
        NSApp.activate()
        well.activate(true)
        // Above the overlay, which would otherwise take the clicks for strokes.
        NSColorPanel.shared.level = NSWindow.Level(NSWindow.Level.floating.rawValue + 1)
    }

    func close() {
        guard well.isActive else { return }
        well.deactivate()
        NSColorPanel.shared.close()
    }

    @objc private func colorPicked() {
        tools.pen.colors[tools.pen.colorIndex] = Color(nsColor: well.color).rawValue
    }
}

struct DrawingToolbar: View {
    static let length = BarMetrics.length(buttons: 5, options: 9, separators: 3)

    @Bindable var tools: DrawingTools
    let isVertical: Bool
    let onEditColor: () -> Void
    let onUndo: () -> Void
    let onDeleteAll: () -> Void
    @State private var editedWidth: Int?

    var body: some View {
        tool("pencil.tip", label: "Stift", .pen)
        tool("eraser", label: "Radiergummi", .eraser)
        tool(
            tools.pen.laserDrawsLine ? "scribble.variable" : "smallcircle.filled.circle",
            label: tools.pen.laserDrawsLine ? "Laserpointer: Strich" : "Laserpointer: Punkt", .laser
        )
        BarSeparator(isVertical: isVertical)
        ForEach(tools.pen.colors.indices, id: \.self, content: color)
        BarSeparator(isVertical: isVertical)
        ForEach(tools.pen.widths.indices, id: \.self, content: width)
        BarSeparator(isVertical: isVertical)
        BarButton("arrow.uturn.backward", label: "Rückgängig", isVertical: isVertical, action: onUndo)
        BarButton("trash", label: "Alles löschen", isVertical: isVertical, action: onDeleteAll)
    }

    private func tool(_ symbol: String, label: String, _ tool: DrawingTool) -> some View {
        BarButton(symbol, label: label, isVertical: isVertical, active: tools.tool == tool) { tools.select(tool) }
    }

    private func color(_ index: Int) -> some View {
        let isFree = index == tools.pen.colors.count - 1
        let edit = {
            tools.pen.colorIndex = index
            onEditColor()
        }
        return BarOption(
            isVertical: isVertical,
            label: isFree ? "Freie Farbe" : "Farbe \(index + 1)",
            help: isFree ? "Freie Farbe wählen" : "Rechtsklick zum Ändern",
            selected: tools.pen.colorIndex == index,
            select: { if isFree { edit() } else { tools.pen.colorIndex = index } },
            edit: edit
        ) {
            Circle()
                .fill(Color(rawValue: tools.pen.colors[index]) ?? .red)
                .frame(width: 16, height: 16)
                .overlay {
                    // The rainbow ring tells the free color from the presets.
                    if isFree {
                        Circle().strokeBorder(AngularGradient(colors: [.red, .yellow, .green, .cyan, .blue, .purple, .red], center: .center), lineWidth: 3)
                    } else {
                        Circle().strokeBorder(.white.opacity(0.4))
                    }
                }
        }
    }

    private func width(_ index: Int) -> some View {
        let millimeters = tools.pen.widths[index]
        return BarOption(
            isVertical: isVertical,
            label: "Dicke \(Self.formatted(millimeters))",
            help: "\(Self.formatted(millimeters)), Rechtsklick zum Ändern",
            selected: tools.pen.widthIndex == index,
            select: { tools.pen.widthIndex = index },
            edit: {
                tools.pen.widthIndex = index
                editedWidth = index
            }
        ) {
            Circle().fill(.white).frame(width: 3 + 1.5 * millimeters, height: 3 + 1.5 * millimeters)
        }
        .popover(isPresented: Binding { editedWidth == index } set: { if !$0 { editedWidth = nil } }) {
            HStack {
                Slider(value: $tools.pen.widths[index], in: PenSettings.widthRange)
                    .frame(width: 160)
                    .accessibilityLabel("Dicke")
                Text(Self.formatted(tools.pen.widths[index]))
                    .monospacedDigit()
                    .frame(width: 60, alignment: .trailing)
            }
            .padding(12)
        }
    }

    private static func formatted(_ millimeters: Double) -> String {
        "\(millimeters.formatted(.number.precision(.fractionLength(1)))) mm"
    }
}
