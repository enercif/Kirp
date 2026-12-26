//
//  BarViews.swift
//  paylas
//
//  The building blocks of the bars on the section. They have fixed lengths, so
//  that a bar's frame is known before it is laid out.
//

import AppKit
import SwiftUI

enum BarMetrics {
    static let grip: CGFloat = 16
    static let button: CGFloat = 34
    static let option: CGFloat = 26
    static let separator: CGFloat = 9
    static let label: CGFloat = 40
    static let spacing: CGFloat = 2
    static let padding: CGFloat = 6
    static let itemThickness: CGFloat = 30

    static func length(buttons: Int, options: Int = 0, separators: Int = 0, labels: Int = 0) -> CGFloat {
        let items = CGFloat(buttons) * button + CGFloat(options) * option + CGFloat(separators) * separator + CGFloat(labels) * label
        return grip + items + CGFloat(buttons + options + separators + labels) * spacing + 2 * padding
    }
}

/// A glass capsule with a grip to drag it by.
struct Bar<Content: View>: View {
    let isVertical: Bool
    let onDrag: (DragGesture.Value) -> Void
    let onDrop: (DragGesture.Value) -> Void
    @ViewBuilder let content: Content

    var body: some View {
        // Keeps the items when the direction changes, so they glide to their new places.
        let layout = isVertical ? AnyLayout(VStackLayout(spacing: BarMetrics.spacing)) : AnyLayout(HStackLayout(spacing: BarMetrics.spacing))
        layout {
            grip
            content
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .contentShape(.capsule)
        .glassEffect(.regular, in: .capsule)
        .glassEffectTransition(.materialize)
        .environment(\.colorScheme, .dark)
    }

    private var grip: some View {
        Grid(horizontalSpacing: 3, verticalSpacing: 3) {
            ForEach(0..<(isVertical ? 2 : 3), id: \.self) { _ in
                GridRow {
                    ForEach(0..<(isVertical ? 3 : 2), id: \.self) { _ in
                        Circle().fill(.white.opacity(0.55)).frame(width: 3, height: 3)
                    }
                }
            }
        }
        .barItem(length: BarMetrics.grip, isVertical: isVertical)
        .contentShape(.rect)
        .pointerStyle(.grabIdle)
        .gesture(DragGesture(minimumDistance: 1, coordinateSpace: .named(BarsView.space)).onChanged(onDrag).onEnded(onDrop))
        .help("Ziehen zum Verschieben, mit ⇧ ohne Einrasten")
        .accessibilityLabel("Leiste verschieben")
    }
}

struct BarSeparator: View {
    let isVertical: Bool

    var body: some View {
        Capsule()
            .fill(.white.opacity(0.25))
            .frame(width: isVertical ? 20 : 1, height: isVertical ? 1 : 20)
            .barItem(length: BarMetrics.separator, isVertical: isVertical)
    }
}

struct BarButton: View {
    let symbol: String, label: String, isVertical: Bool, active: Bool, tint: Color, action: () -> Void

    init(_ symbol: String, label: String, isVertical: Bool, active: Bool = false, tint: Color = .accentColor, action: @escaping () -> Void) {
        self.symbol = symbol
        self.label = label
        self.isVertical = isVertical
        self.active = active
        self.tint = tint
        self.action = action
    }

    var body: some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 15, weight: .medium))
                .foregroundStyle(active ? tint : .white)
                .barItem(length: BarMetrics.button, isVertical: isVertical)
                .background(active ? .white.opacity(0.22) : .clear, in: Capsule())
                .contentShape(.capsule)
        }
        .buttonStyle(.plain)
        .help(label)
        .accessibilityLabel(label)
        .accessibilityAddTraits(active ? .isSelected : [])
    }
}

/// One of several choices, which a right click lets the user change.
struct BarOption<Content: View>: View {
    let isVertical: Bool
    let label: String, help: String
    let selected: Bool
    let select: () -> Void, edit: () -> Void
    @ViewBuilder let content: Content

    var body: some View {
        Button(action: select) {
            content
                .barItem(length: BarMetrics.option, isVertical: isVertical)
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
}

/// A dot for one of several sizes, which a right click lets the user change with a slider.
struct BarSizeOption: View {
    let name: String
    @Binding var value: Double
    let range: ClosedRange<Double>
    let text: (Double) -> String
    let diameter: CGFloat
    let isVertical: Bool
    let selected: Bool
    let select: () -> Void

    var body: some View {
        BarOption(
            isVertical: isVertical,
            label: "\(name) \(text(value))",
            help: "\(text(value)), Rechtsklick zum Ändern",
            selected: selected,
            select: select,
            edit: {
                select()
                showSlider()
            }
        ) {
            Circle().fill(.white).frame(width: diameter, height: diameter)
        }
    }

    /// In a menu, because a popover opens window transactions during a CA commit, which AppKit warns about.
    private func showSlider() {
        let slider = NSHostingView(rootView: BarSlider(name: name, value: $value, range: range, text: text))
        slider.frame.size = slider.fittingSize
        let item = NSMenuItem()
        item.view = slider
        let menu = NSMenu()
        menu.addItem(item)
        menu.popUp(positioning: nil, at: NSEvent.mouseLocation, in: nil)
    }
}

private struct BarSlider: View {
    let name: String
    @Binding var value: Double
    let range: ClosedRange<Double>
    let text: (Double) -> String

    var body: some View {
        HStack {
            Slider(value: $value, in: range)
                .frame(width: 160)
                .accessibilityLabel(name)
            Text(text(value))
                .monospacedDigit()
                .frame(width: 60, alignment: .trailing)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 6)
    }
}

/// A button that shows a changing value.
struct BarLabel: View {
    let text: String, help: String, isVertical: Bool, action: () -> Void

    init(_ text: String, help: String, isVertical: Bool, action: @escaping () -> Void) {
        self.text = text
        self.help = help
        self.isVertical = isVertical
        self.action = action
    }

    var body: some View {
        Button(action: action) {
            Text(text)
                .font(.system(size: 12, weight: .medium))
                .monospacedDigit()
                .foregroundStyle(.white)
                .fixedSize()
                .barItem(length: BarMetrics.label, isVertical: isVertical)
                .contentShape(.capsule)
        }
        .buttonStyle(.plain)
        .help(help)
    }
}

private extension View {
    func barItem(length: CGFloat, isVertical: Bool) -> some View {
        frame(width: isVertical ? BarMetrics.itemThickness : length, height: isVertical ? length : BarMetrics.itemThickness)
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
