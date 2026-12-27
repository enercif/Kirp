//
//  ScreenCaptureManager.swift
//  kirp
//
//  Captures a cropped region of a single display via ScreenCaptureKit and
//  feeds the resulting sample buffers straight into the AVSampleBufferDisplayLayers
//  owned by a StreamWindow, so the mirrored section updates live.
//

import AppKit
import AVFoundation
import ScreenCaptureKit
import os

private nonisolated let logger = Logger(subsystem: Bundle.main.bundleIdentifier ?? "kirp", category: "capture")

enum ScreenCaptureError: LocalizedError {
    case displayNotFound

    var errorDescription: String? {
        switch self {
        case .displayNotFound:
            return String(localized: "The selected screen could not be found for recording.")
        }
    }
}

/// A filter along with what went into it, because SCContentFilter doesn't tell its exceptions.
struct CaptureContent {
    let filter: SCContentFilter
    /// Whether `apps` are the hidden ones instead of the shown ones.
    let isExcluding: Bool
    let apps: Set<pid_t>
    let widgets: Set<CGWindowID>

    func shows(sameAs other: CaptureContent) -> Bool {
        isExcluding == other.isExcluding && apps == other.apps && widgets == other.widgets
    }
}

/// One manager per stream window: `start` moves a running stream to the new section, or replaces
/// it on another display, so the display layers stay attached to a single synchronizer.
final class ScreenCaptureManager: NSObject {
    private let captureQueue = DispatchQueue(label: "\(Bundle.main.bundleIdentifier ?? "kirp").capture")
    private let synchronizer: AVSampleBufferRenderSynchronizer
    /// Only used on captureQueue after init.
    private nonisolated(unsafe) let renderers: [AVSampleBufferVideoRenderer]
    private var stream: SCStream?
    private var displayID: CGDirectDisplayID?
    private var filterUpdates: Task<Void, Never>?
    /// Called on the main actor when the stream dies on its own (permission revoked, display gone).
    var onUnexpectedStop: ((Error) -> Void)?

    init(displayLayers: [AVSampleBufferDisplayLayer]) {
        let synchronizer = AVSampleBufferRenderSynchronizer()
        // Frames carry host clock timestamps, so let the timebase follow the host clock right away.
        synchronizer.delaysRateChangeUntilHasSufficientMediaData = false
        synchronizer.setRate(1, time: CMClock.hostTimeClock.time)
        self.synchronizer = synchronizer
        renderers = displayLayers.map(\.sampleBufferRenderer)
        renderers.forEach(synchronizer.addRenderer)
        super.init()
    }

    /// Draws both the notification banners and the desktop widgets.
    private static let notificationCenterID = "com.apple.notificationcenterui"

    /// Builds a filter for the display matching the given NSScreen (by CGDirectDisplayID).
    /// Kirp itself (stream window, border, overlay) is always hidden.
    ///
    /// With apps hidden by the user, it lists the apps to show, not the ones to hide: macOS only knows
    /// apps that have opened a window, so a hidden app opened later would otherwise show up. That keeps
    /// macOS busy with a whole CPU core though, so without such apps it lists the ones to hide.
    static func content(
        for screen: NSScreen, hidingAppIDs appIDs: Set<String>, showsNotifications: Bool
    ) async throws -> CaptureContent {
        let content = try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: false)
        guard let display = content.displays.first(where: { $0.displayID == screen.displayID }) else {
            throw ScreenCaptureError.displayNotFound
        }
        let hiddenIDs = showsNotifications ? appIDs : appIDs.union([notificationCenterID])
        let ownID = ProcessInfo.processInfo.processIdentifier
        let hiddenApps = content.applications.filter { hiddenIDs.contains($0.bundleIdentifier) || $0.processID == ownID }
        // What macOS doesn't know yet can't be excluded.
        let isExcluding = appIDs.isEmpty && hiddenApps.contains { $0.processID == ownID }
            && (showsNotifications || hiddenApps.contains { $0.bundleIdentifier == notificationCenterID })
        let hiddenProcesses = Set(hiddenApps.map(\.processID))
        let apps = isExcluding ? hiddenApps : content.applications.filter { !hiddenProcesses.contains($0.processID) }
        // Exceptions of a hidden app are shown. Widgets lie on the desktop, so below the normal level.
        let widgets = showsNotifications ? [] : content.windows.filter {
            $0.owningApplication?.bundleIdentifier == notificationCenterID && $0.windowLayer < 0
        }
        return CaptureContent(
            filter: isExcluding
                ? SCContentFilter(display: display, excludingApplications: apps, exceptingWindows: widgets)
                : SCContentFilter(display: display, including: apps, exceptingWindows: widgets),
            isExcluding: isExcluding,
            apps: Set(apps.map(\.processID)),
            widgets: Set(widgets.map(\.windowID))
        )
    }

    /// - Parameters:
    ///   - updatedContent: Asked every second, to let newly opened apps in and apply changed settings.
    ///   - cropRect: The capture region in points, in the display's own top-left-origin
    ///     coordinate space (not the global desktop space).
    func start(
        displayID: CGDirectDisplayID?, content: CaptureContent, updatedContent: @escaping () async throws -> CaptureContent,
        cropRect: CGRect, scale: CGFloat, showsCursor: Bool
    ) async throws {
        let configuration = SCStreamConfiguration()
        configuration.sourceRect = cropRect
        configuration.width = max(2, Int(cropRect.width * scale))
        configuration.height = max(2, Int(cropRect.height * scale))
        configuration.showsCursor = showsCursor
        configuration.pixelFormat = kCVPixelFormatType_32BGRA
        configuration.queueDepth = 5
        configuration.minimumFrameInterval = CMTime(value: 1, timescale: 60)

        // The filter only depends on the display and keeps itself up to date.
        if let stream, displayID == self.displayID {
            do {
                try await stream.updateConfiguration(configuration)
                return
            } catch {
                logger.error("Section could not be updated, restarting: \(error.localizedDescription, privacy: .public)")
                try Task.checkCancellation()
            }
        }
        stop()

        let stream = SCStream(filter: content.filter, configuration: configuration, delegate: self)
        try stream.addStreamOutput(self, type: .screen, sampleHandlerQueue: captureQueue)
        try await stream.startCapture()

        // A newer start may have begun while we waited; don't clobber its stream.
        if Task.isCancelled {
            try? await stream.stopCapture()
            throw CancellationError()
        }
        self.stream = stream
        self.displayID = displayID
        filterUpdates = Task {
            var shown = content
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(1))
                // On failure the old filter stays, which keeps unknown apps hidden; the next round retries.
                guard let content = try? await updatedContent(), !Task.isCancelled,
                      !content.shows(sameAs: shown) else { continue }
                do {
                    try await stream.updateContentFilter(content.filter)
                    shown = content
                } catch {
                    logger.error("Filter could not be updated: \(error.localizedDescription, privacy: .public)")
                }
            }
        }
    }

    func stop() {
        filterUpdates?.cancel()
        guard let stream else { return }
        self.stream = nil
        Task { try? await stream.stopCapture() }
    }
}

nonisolated extension ScreenCaptureManager: SCStreamOutput {
    func stream(_ stream: SCStream, didOutputSampleBuffer sampleBuffer: CMSampleBuffer, of type: SCStreamOutputType) {
        // Idle frames (nothing changed on screen) carry no image.
        guard type == .screen, sampleBuffer.isValid, sampleBuffer.imageBuffer != nil else { return }

        for renderer in renderers {
            if renderer.requiresFlushToResumeDecoding { renderer.flush() }
            renderer.enqueue(sampleBuffer)
        }
    }
}

nonisolated extension ScreenCaptureManager: SCStreamDelegate {
    func stream(_ stream: SCStream, didStopWithError error: Error) {
        logger.error("Stream stopped unexpectedly: \(error.localizedDescription, privacy: .public)")
        let stoppedStream = ObjectIdentifier(stream)
        Task { @MainActor in
            // A replaced stream's late error must not tear down the current one.
            guard let current = self.stream, ObjectIdentifier(current) == stoppedStream else { return }
            self.stream = nil
            filterUpdates?.cancel()
            onUnexpectedStop?(error)
        }
    }
}

extension NSScreen {
    var displayID: CGDirectDisplayID? {
        (deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber)?.uint32Value
    }

    /// Unlike the display ID, stays the same across restarts and reconnects.
    var displayUUID: String? {
        guard let displayID, let uuid = CGDisplayCreateUUIDFromDisplayID(displayID)?.takeRetainedValue() else { return nil }
        return CFUUIDCreateString(nil, uuid) as String?
    }
}

extension CGRect {
    /// Converts between bottom-left and top-left origin inside a container of the given height.
    nonisolated func flipped(inContainerHeight containerHeight: CGFloat) -> CGRect {
        CGRect(x: minX, y: containerHeight - maxY, width: width, height: height)
    }
}
