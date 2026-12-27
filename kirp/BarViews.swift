//
//  BarViews.swift
//  kirp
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
        .help("Drag to move, hold ⇧ to place freely")
        .accessibilityLabel("Move Bar")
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
    let symbol: String, label: LocalizedStringKey, isVertical: Bool, active: Bool, tint: Color, action: () -> Void

    init(_ symbol: String, label: LocalizedStringKey, isVertical: Bool, active: Bool = false, tint: Color = .accentColor, action: @escaping () -> Void) {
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
    let label: LocalizedStringKey, help: LocalizedStringKey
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
        .accessibilityAction(named: "Change", edit)
    }
}

/// Dots for several sizes. The selected one is changed with a slider that takes their place,
/// so the bar keeps its length and nothing has to be closed.
struct BarSizes: View {
    let name: String
    @Binding var sizes: [Double]
    @Binding var selection: Int
    @Binding var isEditing: Bool
    let range: ClosedRange<Double>
    /// Number and unit, separated by a space.
    let text: (Double) -> String
    let diameter: (Double) -> CGFloat
    let isVertical: Bool

    var body: some View {
        if isEditing {
            BarSlider(
                name: name, value: $sizes[selection], range: range, text: text, diameter: diameter,
                length: CGFloat(sizes.count) * (BarMetrics.option + BarMetrics.spacing) - BarMetrics.spacing, isVertical: isVertical
            )
        } else {
            ForEach(sizes.indices, id: \.self) { index in
                let edit = {
                    selection = index
                    withAnimation(BarsView.fade) { isEditing = true }
                }
                BarOption(
                    isVertical: isVertical,
                    label: LocalizedStringKey("\(name) \(text(sizes[index]))" as String),
                    help: selection == index ? "\(text(sizes[index])), click to change" : "\(text(sizes[index])), right-click to change",
                    selected: selection == index,
                    select: { if selection == index { edit() } else { selection = index } },
                    edit: edit
                ) {
                    Circle().fill(.white).frame(width: diameter(sizes[index]), height: diameter(sizes[index]))
                }
            }
        }
        // Always there, so the bar keeps its length when the slider opens.
        value
    }

    /// The unit is below the number, which fits into a vertical bar too.
    private var value: some View {
        let parts = text(sizes[selection]).split(separator: " ")
        return VStack(spacing: -1) {
            Text(parts[0]).font(.system(size: 12, weight: .medium)).monospacedDigit()
            Text(parts[1]).font(.system(size: 9)).opacity(0.7)
        }
        .foregroundStyle(.white)
        .fixedSize()
        .barItem(length: BarMetrics.label, isVertical: isVertical)
        .accessibilityHidden(true)
    }
}

struct BarSlider: View {
    let name: String
    @Binding var value: Double
    let range: ClosedRange<Double>
    let text: (Double) -> String
    let diameter: (Double) -> CGFloat
    let length: CGFloat
    let isVertical: Bool

    /// The knob's center stays this far from the ends.
    private static let inset: CGFloat = 10

    /// - Parameter position: From the end with the smallest value.
    static func value(at position: CGFloat, length: CGFloat, in range: ClosedRange<Double>) -> Double {
        let fraction = min(max((position - inset) / (length - 2 * inset), 0), 1)
        return range.lowerBound + Double(fraction) * (range.upperBound - range.lowerBound)
    }

    var body: some View {
        let fraction = CGFloat((value - range.lowerBound) / (range.upperBound - range.lowerBound))
        let offset = (fraction - 0.5) * (length - 2 * Self.inset)
        ZStack {
            Capsule()
                .fill(.white.opacity(0.3))
                .frame(width: isVertical ? 3 : length - 2 * Self.inset, height: isVertical ? length - 2 * Self.inset : 3)
            Circle()
                .fill(.white)
                .frame(width: max(diameter(value), 10), height: max(diameter(value), 10))
                .shadow(radius: 1)
                .offset(x: isVertical ? 0 : offset, y: isVertical ? -offset : 0)
        }
        .barItem(length: length, isVertical: isVertical)
        .contentShape(.rect)
        .gesture(DragGesture(minimumDistance: 0).onChanged {
            value = Self.value(at: isVertical ? length - $0.location.y : $0.location.x, length: length, in: range)
        })
        .help(text(value))
        .accessibilityElement()
        .accessibilityLabel(name)
        .accessibilityValue(text(value))
        .accessibilityAdjustableAction { direction in
            let step = (range.upperBound - range.lowerBound) / 20 * (direction == .increment ? 1 : -1)
            value = min(max(value + step, range.lowerBound), range.upperBound)
        }
    }
}

/// A button that shows a changing value.
struct BarLabel: View {
    let text: String, help: LocalizedStringKey, isVertical: Bool, action: () -> Void

    init(_ text: String, help: LocalizedStringKey, isVertical: Bool, action: @escaping () -> Void) {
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
