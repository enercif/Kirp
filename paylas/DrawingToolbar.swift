//
//  DrawingToolbar.swift
//  paylas
//
//  Tools for drawing on the stream, in a window of their own next to the
//  stream window, so viewers of the shared window don't see them.
//

import AppKit
import SwiftUI

final class DrawingToolbarPanel: NSPanel {
    private static let gap: CGFloat = 8

    private let tools: DrawingTools
    /// Never shown. Only connects the system color panel, and lets go of it when the settings' color picker takes over.
    private let colorWell = NSColorWell()

    init(tools: DrawingTools, onUndo: @escaping () -> Void, onDeleteAll: @escaping () -> Void) {
        self.tools = tools
        super.init(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        isOpaque = false
        backgroundColor = .clear
        hasShadow = false
        // Above the stream window even where it overlaps it. Also keeps the toolbar out of
        // window pickers, which only list layer-0 windows. Deliberately not a child window:
        // those can be captured along with their parent.
        level = .floating
        collectionBehavior = [.moveToActiveSpace, .fullScreenAuxiliary, .ignoresCycle]
        isReleasedWhenClosed = false
        hidesOnDeactivate = false

        colorWell.supportsAlpha = false
        colorWell.target = self
        colorWell.action = #selector(colorPicked)
        let view = ToolbarHostingView(rootView: DrawingToolbar(
            tools: tools,
            onEditColor: { [unowned self] in self.editColor() },
            onUndo: onUndo,
            onDeleteAll: onDeleteAll
        ))
        contentView = view
        setContentSize(view.fittingSize)
    }

    /// Centered below the stream window, else above it, else on its lower edge.
    static func frame(size: CGSize, beside window: NSRect, in area: NSRect) -> NSRect {
        var y = window.minY - gap - size.height
        if y < area.minY { y = window.maxY + gap }
        if y + size.height > area.maxY { y = window.minY + gap }
        return NSRect(origin: NSPoint(x: window.midX - size.width / 2, y: y), size: size).moved(into: area)
    }

    func move(beside window: NSWindow) {
        guard let area = (window.screen ?? .main)?.visibleFrame else { return }
        setFrame(Self.frame(size: frame.size, beside: window.frame, in: area), display: true)
    }

    override func orderOut(_ sender: Any?) {
        closeColorPanel()
        super.orderOut(sender)
    }

    override func close() {
        closeColorPanel()
        super.close()
    }

    private func editColor() {
        colorWell.color = NSColor(tools.pen.color)
        // Menu bar apps are not active by default, and the color panel hides while its app is inactive.
        NSApp.activate()
        colorWell.activate(true)
    }

    private func closeColorPanel() {
        guard colorWell.isActive else { return }
        colorWell.deactivate()
        NSColorPanel.shared.close()
    }

    @objc private func colorPicked() {
        tools.pen.colors[tools.pen.colorIndex] = Color(nsColor: colorWell.color).rawValue
    }
}

private final class ToolbarHostingView: NSHostingView<DrawingToolbar> {
    // The panel never becomes key, so every click is a "first" one.
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}

struct DrawingToolbar: View {
    @Bindable var tools: DrawingTools
    let onEditColor: () -> Void
    let onUndo: () -> Void
    let onDeleteAll: () -> Void
    @State private var editedWidth: Int?

    var body: some View {
        HStack(spacing: 2) {
            tool("pencil.tip", label: "Stift", .pen)
            tool("eraser", label: "Radiergummi", .eraser)
            tool(
                tools.pen.laserDrawsLine ? "scribble.variable" : "smallcircle.filled.circle",
                label: tools.pen.laserDrawsLine ? "Laserpointer: Strich" : "Laserpointer: Punkt", .laser
            )
            separator
            ForEach(tools.pen.colors.indices, id: \.self, content: color)
            separator
            ForEach(tools.pen.widths.indices, id: \.self, content: width)
            separator
            button("arrow.uturn.backward", label: "Rückgängig", action: onUndo)
            button("trash", label: "Alles löschen", action: onDeleteAll)
        }
        .padding(.horizontal, 6)
        .frame(height: 40)
        .glassEffect(.regular, in: .capsule)
        .padding(4)
        .fixedSize()
        .environment(\.colorScheme, .dark)
    }

    private var separator: some View {
        Divider().frame(height: 20).padding(.horizontal, 4)
    }

    private func tool(_ symbol: String, label: String, _ tool: DrawingTool) -> some View {
        button(symbol, label: label, active: tools.tool == tool) { tools.select(tool) }
    }

    private func button(_ symbol: String, label: String, active: Bool = false, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 15, weight: .medium))
                .foregroundStyle(active ? AnyShapeStyle(.tint) : AnyShapeStyle(.white))
                .frame(width: 36, height: 30)
                .background(active ? .white.opacity(0.22) : .clear, in: Capsule())
                .contentShape(.capsule)
        }
        .buttonStyle(.plain)
        .help(label)
        .accessibilityLabel(label)
        .accessibilityAddTraits(active ? .isSelected : [])
    }

    private func color(_ index: Int) -> some View {
        let isFree = index == tools.pen.colors.count - 1
        let edit = {
            tools.pen.colorIndex = index
            onEditColor()
        }
        return option(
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
        return option(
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

    private func option(
        label: String, help: String, selected: Bool, select: @escaping () -> Void, edit: @escaping () -> Void,
        @ViewBuilder content: () -> some View
    ) -> some View {
        Button(action: select) {
            content()
                .frame(width: 26, height: 30)
                .background(selected ? .white.opacity(0.22) : .clear, in: Capsule())
                .contentShape(.capsule)
        }
        .buttonStyle(.plain)
        .overlay { RightClickArea(action: edit) }
        .help(help)
        .accessibilityLabel(label)
        .accessibilityAddTraits(selected ? .isSelected : [])
        .accessibilityAction(named: "Ändern", edit)
    }

    private static func formatted(_ millimeters: Double) -> String {
        "\(millimeters.formatted(.number.precision(.fractionLength(1)))) mm"
    }
}

/// SwiftUI has no right click gesture. Lets every other click through.
private struct RightClickArea: NSViewRepresentable {
    let action: () -> Void

    func makeNSView(context: Context) -> RightClickView { RightClickView() }
    func updateNSView(_ view: RightClickView, context: Context) { view.action = action }

    final class RightClickView: NSView {
        var action: (() -> Void)?

        override func hitTest(_ point: NSPoint) -> NSView? {
            NSApp.currentEvent?.type == .rightMouseDown ? super.hitTest(point) : nil
        }

        override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
        override func rightMouseDown(with event: NSEvent) { action?() }
    }
}
