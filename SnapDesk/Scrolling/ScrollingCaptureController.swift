import AppKit
import CoreImage
import CoreMedia
import Foundation
import Observation
import ScreenCaptureKit
import SwiftUI

@Observable
@MainActor
final class ScrollingHUDState {
    var stitchedHeightPx: Int = 0
    var frameCount: Int = 0
    var statusText: String = "Scroll slowly down inside the selected region…"
}

@MainActor
final class ScrollingCaptureController: NSObject {
    private var stream: SCStream?
    private var streamOutput: StreamOutputHandler?
    private var hudPanel: NSPanel?
    private let hudState = ScrollingHUDState()

    private var previousFrame: CGImage?
    private var accumulatedImage: CGImage?
    private var scaleFactor: CGFloat = 2.0
    private var targetQuartzRect: CGRect?
    private var continuation: CheckedContinuation<CaptureResult?, Never>?

    func startGuidedCapture(
        quartzGlobalRect: CGRect,
        display: SCDisplay,
        scaleFactor: CGFloat,
        showCursor: Bool
    ) async -> CaptureResult? {
        guard let localRect = ScreenCoordinateConverter.displayLocalSourceRect(
            quartzGlobalRect: quartzGlobalRect,
            displayQuartzFrame: display.frame
        ), localRect.width >= 32, localRect.height >= 48 else {
            return nil
        }

        self.scaleFactor = scaleFactor
        self.targetQuartzRect = quartzGlobalRect
        self.previousFrame = nil
        self.accumulatedImage = nil
        self.hudState.frameCount = 0
        self.hudState.stitchedHeightPx = Int((localRect.height * scaleFactor).rounded())
        self.hudState.statusText = "Scroll slowly down inside the selected region…"

        return await withCheckedContinuation { continuation in
            self.continuation = continuation
            Task {
                await self.beginStream(
                    localRect: localRect,
                    display: display,
                    scaleFactor: scaleFactor,
                    showCursor: showCursor
                )
            }
        }
    }

    private func beginStream(
        localRect: CGRect,
        display: SCDisplay,
        scaleFactor: CGFloat,
        showCursor: Bool
    ) async {
        do {
            let content = try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: true)
            let ownBundleID = Bundle.main.bundleIdentifier
            let excluded = content.applications.filter { $0.bundleIdentifier == ownBundleID }
            let filter = SCContentFilter(display: display, excludingApplications: excluded, exceptingWindows: [])

            let config = SCStreamConfiguration()
            config.sourceRect = localRect
            config.width = max(32, Int((localRect.width * scaleFactor).rounded()))
            config.height = max(48, Int((localRect.height * scaleFactor).rounded()))
            config.minimumFrameInterval = CMTime(value: 1, timescale: 12)
            config.queueDepth = 4
            config.showsCursor = showCursor
            config.scalesToFit = true

            let output = StreamOutputHandler { [weak self] cgImage in
                Task { @MainActor in
                    self?.processIncomingFrame(cgImage)
                }
            }
            self.streamOutput = output

            let stream = SCStream(filter: filter, configuration: config, delegate: nil)
            let queue = DispatchQueue(label: "com.prem.SnapDesk.scrollingStream", qos: .userInitiated)
            try stream.addStreamOutput(output, type: .screen, sampleHandlerQueue: queue)
            try await stream.startCapture()
            self.stream = stream

            showHUDPanel()
        } catch {
            finish(cancelled: true)
        }
    }

    private func processIncomingFrame(_ frame: CGImage) {
        if accumulatedImage == nil {
            accumulatedImage = frame
            previousFrame = frame
            hudState.frameCount = 1
            hudState.stitchedHeightPx = frame.height
            return
        }

        guard let prev = previousFrame, let acc = accumulatedImage else { return }
        if let result = ImageStitchingEngine.appendFrame(frame, previousFrame: prev, accumulatedImage: acc) {
            accumulatedImage = result.stitchedImage
            previousFrame = frame
            hudState.frameCount += 1
            hudState.stitchedHeightPx = result.stitchedImage.height
            hudState.statusText = "Stitched +\(result.detectedScrollDeltaPx) px (\(hudState.frameCount) slices)"
        }
    }

    private func showHUDPanel() {
        let view = ScrollingHUDView(
            state: hudState,
            onFinish: { [weak self] in self?.finish(cancelled: false) },
            onCancel: { [weak self] in self?.finish(cancelled: true) }
        )
        let hosting = NSHostingView(rootView: view)
        let panelSize = NSSize(width: 360, height: 112)
        let targetScreen = ScreenCaptureService.targetScreen(forQuartzRect: targetQuartzRect)
        let screenFrame = targetScreen?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1280, height: 800)
        let origin = NSPoint(x: screenFrame.midX - panelSize.width / 2, y: screenFrame.minY + 36)

        let panel = NSPanel(
            contentRect: NSRect(origin: origin, size: panelSize),
            styleMask: [.nonactivatingPanel, .borderless],
            backing: .buffered,
            defer: false
        )
        panel.level = .floating
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        panel.contentView = hosting
        panel.orderFrontRegardless()
        self.hudPanel = panel
    }

    private func finish(cancelled: Bool) {
        let activeStream = stream
        stream = nil
        streamOutput = nil

        hudPanel?.orderOut(nil)
        hudPanel?.close()
        hudPanel = nil

        let finalImage = cancelled ? nil : accumulatedImage
        let capturedSourceRect = targetQuartzRect
        targetQuartzRect = nil
        accumulatedImage = nil
        previousFrame = nil

        Task {
            try? await activeStream?.stopCapture()
        }

        if let continuation {
            self.continuation = nil
            if let finalImage {
                continuation.resume(
                    returning: CaptureResult(
                        cgImage: finalImage,
                        backingScaleFactor: scaleFactor,
                        mode: .scrolling,
                        sourceRect: capturedSourceRect
                    )
                )
            } else {
                continuation.resume(returning: nil)
            }
        }
    }
}

private final class StreamOutputHandler: NSObject, SCStreamOutput {
    private let ciContext = CIContext()
    private let onFrame: (CGImage) -> Void

    init(onFrame: @escaping (CGImage) -> Void) {
        self.onFrame = onFrame
    }

    func stream(_ stream: SCStream, didOutputSampleBuffer sampleBuffer: CMSampleBuffer, of type: SCStreamOutputType) {
        guard type == .screen,
              CMSampleBufferIsValid(sampleBuffer),
              let pixelBuffer = CMSampleBufferGetImageBuffer(sampleBuffer) else {
            return
        }
        let ciImage = CIImage(cvImageBuffer: pixelBuffer)
        if let cgImage = ciContext.createCGImage(ciImage, from: ciImage.extent) {
            onFrame(cgImage)
        }
    }
}

private struct ScrollingHUDView: View {
    let state: ScrollingHUDState
    let onFinish: () -> Void
    let onCancel: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Label("Guided Scrolling Capture", systemImage: "scroll")
                    .font(.headline)
                Spacer()
                Text("\(state.stitchedHeightPx) px")
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(.cyan)
            }

            Text(state.statusText)
                .font(.caption)
                .foregroundStyle(.secondary)
                .lineLimit(1)

            HStack {
                Spacer()
                Button("Cancel") {
                    onCancel()
                }
                .controlSize(.small)

                Button("Finish") {
                    onFinish()
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.small)
            }
        }
        .padding(14)
        .background(.ultraThickMaterial, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(.white.opacity(0.18), lineWidth: 1)
        )
    }
}
