//
//  ScreenCaptureManager.swift
//  paylas
//
//  Captures a cropped region of a single display via ScreenCaptureKit and
//  feeds the resulting sample buffers straight into the AVSampleBufferDisplayLayer
//  owned by a StreamWindow, so the mirrored section updates live.
//

import AppKit
import AVFoundation
import ScreenCaptureKit
import os

private nonisolated let logger = Logger(subsystem: Bundle.main.bundleIdentifier ?? "paylas", category: "capture")

enum ScreenCaptureError: LocalizedError {
    case displayNotFound

    var errorDescription: String? {
        switch self {
        case .displayNotFound:
            return "Der ausgewählte Bildschirm konnte nicht für die Aufnahme gefunden werden."
        }
    }
}

/// One manager per stream window: `start` moves a running stream to the new section, or replaces
/// it on another display, so the display layer stays attached to a single synchronizer.
final class ScreenCaptureManager: NSObject {
    private let captureQueue = DispatchQueue(label: "\(Bundle.main.bundleIdentifier ?? "paylas").capture")
    private let synchronizer: AVSampleBufferRenderSynchronizer
    /// Only used on captureQueue after init.
    private nonisolated(unsafe) let receiver: AVSampleBufferVideoRenderer.Receiver
    private var stream: SCStream?
    private var displayID: CGDirectDisplayID?
    private var filterUpdates: Task<Void, Never>?
    /// Called on the main actor when the stream dies on its own (permission revoked, display gone).
    var onUnexpectedStop: ((Error) -> Void)?

    init(displayLayer: AVSampleBufferDisplayLayer) {
        let synchronizer = AVSampleBufferRenderSynchronizer()
        // Frames carry host clock timestamps, so let the timebase follow the host clock right away.
        synchronizer.delaysRateChangeUntilHasSufficientMediaData = false
        synchronizer.setRate(1, time: CMClock.hostTimeClock.time)
        self.synchronizer = synchronizer
        receiver = synchronizer.sampleBufferReceiver(adding: displayLayer.sampleBufferRenderer)
        super.init()
    }

    /// Builds a filter for the display matching the given NSScreen (by CGDirectDisplayID).
    /// Lists the apps to show, not the ones to hide: macOS only knows apps that have opened a
    /// window, so a hidden app opened later would otherwise show up. Paylas itself (stream
    /// window, border, overlay) is always hidden.
    static func contentFilter(for screen: NSScreen, hidingAppIDs appIDs: Set<String>) async throws -> SCContentFilter {
        let content = try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: false)
        guard let display = content.displays.first(where: { $0.displayID == screen.displayID }) else {
            throw ScreenCaptureError.displayNotFound
        }
        let shownApps = content.applications.filter {
            !appIDs.contains($0.bundleIdentifier) && $0.processID != ProcessInfo.processInfo.processIdentifier
        }
        return SCContentFilter(display: display, including: shownApps, exceptingWindows: [])
    }

    /// - Parameters:
    ///   - updatedFilter: Asked every second, to let newly opened apps in and apply changed settings.
    ///   - cropRect: The capture region in points, in the display's own top-left-origin
    ///     coordinate space (not the global desktop space).
    func start(
        displayID: CGDirectDisplayID?, filter: SCContentFilter, updatedFilter: @escaping () async throws -> SCContentFilter,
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

        let stream = SCStream(filter: filter, configuration: configuration, delegate: self)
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
            var shown = Self.shownProcesses(filter)
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(1))
                // On failure the old filter stays, which keeps unknown apps hidden; the next round retries.
                guard let filter = try? await updatedFilter(), !Task.isCancelled,
                      Self.shownProcesses(filter) != shown else { continue }
                do {
                    try await stream.updateContentFilter(filter)
                    shown = Self.shownProcesses(filter)
                } catch {
                    logger.error("Filter could not be updated: \(error.localizedDescription, privacy: .public)")
                }
            }
        }
    }

    private static func shownProcesses(_ filter: SCContentFilter) -> Set<pid_t> {
        Set(filter.includedApplications.map(\.processID))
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

        // ScreenCaptureKit hands the buffer over and never touches it again.
        nonisolated(unsafe) let sampleBuffer = sampleBuffer
        if case .cancelledDueToFlushRequiredToResume = receiver.enqueueImmediately(CMReadySampleBuffer(unsafeBuffer: sampleBuffer)) {
            receiver.flush()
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
