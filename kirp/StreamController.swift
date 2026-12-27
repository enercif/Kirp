//
//  StreamController.swift
//  kirp
//
//  Orchestrates the single section stream: selection overlay, stream window,
//  capture and border. A new selection replaces the running stream and
//  reuses its window.
//

import AppKit
import AVFoundation
import KeyboardShortcuts
import Observation
import os
import ScreenCaptureKit
import SwiftUI

private let logger = Logger(subsystem: Bundle.main.bundleIdentifier ?? "kirp", category: "stream")

/// Captures `self` strongly throughout: the controller lives as long as the app.
@Observable
final class StreamController {
    private var windowController: StreamWindowController?
    private var captureManager: ScreenCaptureManager?
    private var borderWindow: StreamBorderWindow?
    private var overlayWindow: SectionOverlayWindow?
    let tools = DrawingTools()
    let zoom = StreamZoom()
    private var streamDisplayID: CGDirectDisplayID?
    private var lastSections = AppSettings.lastSections {
        didSet { AppSettings.lastSections = lastSections }
    }
    private var startTask: Task<Void, Never>?
    private let selector = SectionSelectorOverlay()
    private let onboarding = Onboarding()

    var isStreaming: Bool { windowController != nil }

    var hasLastSection: Bool { !lastSections.isEmpty }

    var isBlurred = false {
        didSet { windowController?.streamView.isBlurred = isBlurred }
    }

    /// Only for the current stream. New ones start with the setting.
    var isPinned = false {
        didSet { windowController?.isPinned = isPinned }
    }

    enum Mode { case drawing, zoom }
    /// Only one at a time. Its toolbar is open meanwhile. The drawings stay when it changes.
    private(set) var mode: Mode? {
        didSet {
            guard mode != oldValue else { return }
            // Starts with the pen.
            tools.tool = mode == .drawing ? .pen : nil
        }
    }

    var isDrawing: Bool {
        get { mode == .drawing }
        set { if newValue != isDrawing { toggle(.drawing) } }
    }

    var isZooming: Bool {
        get { mode == .zoom }
        set { if newValue != isZooming { toggle(.zoom) } }
    }

    func toggle(_ mode: Mode) {
        withAnimation(BarsView.fade) { self.mode = self.mode == mode ? nil : mode }
    }

    init() {
        onboarding.onSelectSection = { self.startSectionSelector() }
        // The app is still launching here, too early for a window.
        DispatchQueue.main.async { self.onboarding.showIfNeeded() }

        KeyboardShortcuts.onKeyUp(for: .sectionSelector) {
            self.startSectionSelector()
        }
        KeyboardShortcuts.onKeyUp(for: .lastSection) {
            self.editLastSection()
        }
        KeyboardShortcuts.onKeyUp(for: .toggleDrawing) {
            if self.isStreaming { self.toggle(.drawing) }
        }
        KeyboardShortcuts.onKeyUp(for: .toggleZoom) {
            if self.isStreaming { self.toggle(.zoom) }
        }
        KeyboardShortcuts.onKeyUp(for: .toggleBlur) {
            if self.isStreaming { self.isBlurred.toggle() }
        }
        KeyboardShortcuts.onKeyUp(for: .togglePin) {
            if self.isStreaming { self.isPinned.toggle() }
        }
        KeyboardShortcuts.onKeyUp(for: .stopStream) {
            if self.isStreaming { self.stopStream() }
        }
    }

    /// Always starts from scratch.
    func startSectionSelector() {
        guard let screen = Self.screenUnderCursor() ?? NSScreen.main else { return }
        selectSection(on: screen, startingWith: nil)
    }

    /// Starts from the last section of the streamed screen, or of the one under the cursor if nothing is streaming.
    func editLastSection() {
        let streamed = isStreaming ? NSScreen.screens.first { $0.displayID == streamDisplayID } : nil
        guard let screen = streamed ?? Self.screenUnderCursor() ?? NSScreen.main else { return }
        let section = screen.displayUUID.flatMap { lastSections[$0] }.map(NSRectFromString)
        selectSection(on: screen, startingWith: section)
    }

    private func selectSection(on screen: NSScreen, startingWith section: CGRect?) {
        guard Onboarding.hasAccess else { return onboarding.show() }
        // The running stream's border and bars would only distract from the new selection.
        borderWindow?.orderOut(nil)
        overlayWindow?.orderOut(nil)
        selector.present(on: screen, section: section) { rect in
            guard let rect else {
                self.borderWindow?.orderFrontRegardless()
                self.overlayWindow?.orderFrontRegardless()
                return
            }
            if let uuid = screen.displayUUID { self.lastSections[uuid] = NSStringFromRect(rect) }
            // Adjusting the running stream keeps its pin.
            if !self.isStreaming || section == nil { self.isPinned = AppSettings.pinsWindow }
            self.startStream(rect: rect, screen: screen)
        }
    }

    func stopStream() {
        startTask?.cancel()
        captureManager?.stop()
        captureManager = nil
        borderWindow?.close()
        borderWindow = nil
        overlayWindow?.close()
        overlayWindow = nil
        isBlurred = false
        isPinned = false
        mode = nil
        // Cleared before closing, because closing re-enters here via windowWillClose.
        let windowController = self.windowController
        self.windowController = nil
        windowController?.close()
    }

    private func startStream(rect: CGRect, screen: NSScreen) {
        // A newer selection wins; the older start stops its own stream when it notices.
        startTask?.cancel()
        startTask = Task {
            do {
                let currentContent = {
                    try await ScreenCaptureManager.content(
                        for: screen, hidingAppIDs: AppSettings.hiddenAppIDs, showsNotifications: AppSettings.showsNotifications
                    )
                }
                let content = try await currentContent()
                try Task.checkCancellation()

                let windowController = self.windowController ?? makeWindowController(contentSize: rect.size)
                self.windowController = windowController
                self.streamDisplayID = screen.displayID

                let captureManager = self.captureManager ?? makeCaptureManager(displayLayers: windowController.streamView.displayLayers)
                self.captureManager = captureManager
                try await captureManager.start(
                    displayID: screen.displayID,
                    content: content,
                    updatedContent: currentContent,
                    cropRect: rect.flipped(inContainerHeight: screen.frame.height),
                    scale: screen.backingScaleFactor,
                    showsCursor: UserDefaults.standard.object(forKey: AppSettings.showsCursorKey) as? Bool ?? AppSettings.showsCursorDefault
                )
                // A newer selection or a stop came in while the running stream was updated.
                try Task.checkCancellation()
                // Only now, so a reused window doesn't show the old section in the new ratio.
                windowController.fit(to: rect.size, on: screen)
                windowController.showWindow(nil)

                self.borderWindow?.close()
                let borderWindow = StreamBorderWindow(rect: rect, screen: screen, controller: self)
                borderWindow.orderFrontRegardless()
                self.borderWindow = borderWindow

                // A new one starts without drawings and zoom: the old ones belong to the old section.
                self.overlayWindow?.close()
                self.isZooming = false
                self.zoom.reset()
                let overlayWindow = SectionOverlayWindow(
                    rect: rect, screen: screen, controller: self, streamView: windowController.streamView
                )
                overlayWindow.orderFrontRegardless()
                self.overlayWindow = overlayWindow
            } catch {
                guard !Task.isCancelled else { return }
                logger.error("Stream could not be started: \(error.localizedDescription, privacy: .public)")
                self.stopStream()
                self.presentCaptureError(error)
            }
        }
    }

    private func makeWindowController(contentSize: CGSize) -> StreamWindowController {
        let windowController = StreamWindowController(contentSize: contentSize)
        windowController.onWindowClosed = { self.stopStream() }
        windowController.isPinned = isPinned
        return windowController
    }

    private func makeCaptureManager(displayLayers: [AVSampleBufferDisplayLayer]) -> ScreenCaptureManager {
        let captureManager = ScreenCaptureManager(displayLayers: displayLayers)
        captureManager.onUnexpectedStop = { error in
            self.stopStream()
            // Ended via the system's "Stop sharing" control: nothing failed.
            if (error as? SCStreamError)?.code != .userStopped {
                self.presentCaptureError(error)
            }
        }
        return captureManager
    }

    private func presentCaptureError(_ error: Error) {
        // Menu bar apps are not active by default, so the alert would open behind others.
        NSApp.activate()
        let alert = NSAlert()
        alert.messageText = String(localized: "Screen Sharing Failed")
        alert.informativeText = error.localizedDescription
        alert.alertStyle = .warning
        alert.runModal()
    }

    private static func screenUnderCursor() -> NSScreen? {
        let mouseLocation = NSEvent.mouseLocation
        return NSScreen.screens.first { NSMouseInRect(mouseLocation, $0.frame, false) }
    }
}
