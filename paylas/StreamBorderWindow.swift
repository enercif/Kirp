//
//  StreamBorderWindow.swift
//  paylas
//
//  Click-through window that draws a dashed border around the captured
//  section. The border sits just outside the capture rect so it never shows
//  up in the stream itself. Enabled state and color follow the settings live,
//  except while the stream is blurred: that is always shown.
//

import AppKit
import SwiftUI

final class StreamBorderWindow: NSWindow {
    private static let lineWidth: CGFloat = 4

    /// - Parameter rect: The captured section in the screen's local (bottom-left origin) coordinates.
    init(rect: CGRect, screen: NSScreen, controller: StreamController) {
        // 1pt gap between border and capture rect so no border pixel gets captured.
        let frame = rect
            .offsetBy(dx: screen.frame.minX, dy: screen.frame.minY)
            .insetBy(dx: -(Self.lineWidth + 1), dy: -(Self.lineWidth + 1))
        super.init(contentRect: frame, styleMask: [.borderless], backing: .buffered, defer: false)
        isOpaque = false
        backgroundColor = .clear
        hasShadow = false
        ignoresMouseEvents = true
        level = .floating
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        isReleasedWhenClosed = false
        contentView = NSHostingView(rootView: StreamBorderView(controller: controller, lineWidth: Self.lineWidth))
    }
}

private struct StreamBorderView: View {
    let controller: StreamController
    /// While blurred. Half of it otherwise.
    let lineWidth: CGFloat
    @AppStorage(AppSettings.showsBorderKey) private var showsBorder = AppSettings.showsBorderDefault
    @AppStorage(AppSettings.borderColorKey) private var borderColor = AppSettings.borderColorDefault

    var body: some View {
        if controller.isBlurred {
            Rectangle()
                .strokeBorder(.orange, lineWidth: lineWidth)
        } else if showsBorder {
            Rectangle()
                .strokeBorder(borderColor, style: StrokeStyle(lineWidth: lineWidth / 2, dash: [6, 4]))
                .padding(lineWidth / 2)
        }
    }
}
