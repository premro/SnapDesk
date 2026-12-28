import AppKit
import CoreGraphics
import Foundation
import Observation

@Observable
@MainActor
final class EditorViewModel {
    private(set) var state: EditorDocumentState
    private var undoStack: [EditorDocumentState] = []
    private var redoStack: [EditorDocumentState] = []
    let clipboardHistoryStore: ClipboardHistoryStore?

    var selectedTool: EditorTool = .arrow
    var selectedAnnotationID: UUID?
    var strokeColor: RGBAColor = .red
    var strokeWidth: CGFloat = 3.5
    var fontSize: CGFloat = 18
    var textHasPillBackground: Bool = true
    var blurIntensity: Double = 14
    var pixelateScale: Double = 14
    var magnifierZoom: Double = 2.0
    var zoomScale: CGFloat = 1.0
    var pendingCropRect: CGRect?
    var statusBannerMessage: String?
    var showPixelRuler: Bool = false
    var activeMeasurement: PixelMeasurement?
    var hoveredColor: PickedColor?
    let colorPickerState = ColorPickerState()

    var canUndo: Bool { !undoStack.isEmpty }
    var canRedo: Bool { !redoStack.isEmpty }

    var activeTelemetryColor: PickedColor {
        hoveredColor ?? colorPickerState.activeColor
    }

    var activeTelemetryHex: String {
        activeTelemetryColor.hexString
    }

    init(
        captureResult: CaptureResult,
        clipboardHistoryStore: ClipboardHistoryStore? = nil,
        initialStatusMessage: String? = nil
    ) {
        self.clipboardHistoryStore = clipboardHistoryStore
        self.state = EditorDocumentState(
            workingImage: captureResult.cgImage,
            pointSize: captureResult.pointSize,
            backingScaleFactor: captureResult.backingScaleFactor,
            annotations: [],
            backgroundStyle: BackgroundStyle(),
            nextStepNumber: 1
        )
        self.statusBannerMessage = initialStatusMessage
    }

    func commitSnapshot() {
        undoStack.append(state)
        if undoStack.count > 50 {
            undoStack.removeFirst()
        }
        redoStack.removeAll()
    }

    func undo() {
        guard let previous = undoStack.popLast() else { return }
        redoStack.append(state)
        state = previous
        selectedAnnotationID = nil
        pendingCropRect = nil
    }

    func redo() {
        guard let next = redoStack.popLast() else { return }
        undoStack.append(state)
        state = next
        selectedAnnotationID = nil
        pendingCropRect = nil
    }

    func addAnnotation(_ item: AnnotationItem, incrementStepIfNeeded: Bool = false) {
        commitSnapshot()
        state.annotations.append(item)
        if incrementStepIfNeeded {
            state.nextStepNumber += 1
        }
        selectedAnnotationID = item.id
    }

    func setNextStepNumber(_ value: Int) {
        state.nextStepNumber = max(1, value)
    }

    func resetStepNumber() {
        state.nextStepNumber = 1
    }

    func moveAnnotation(id: UUID, by delta: CGSize) {
        guard let index = state.annotations.firstIndex(where: { $0.id == id }) else { return }
        state.annotations[index].translate(by: delta)
    }

    func deleteSelectedAnnotation() {
        guard let selectedAnnotationID,
              let index = state.annotations.firstIndex(where: { $0.id == selectedAnnotationID }) else {
            return
        }
        commitSnapshot()
        state.annotations.remove(at: index)
        self.selectedAnnotationID = nil
    }

    func updateTextAnnotation(id: UUID, newText: String) {
        guard let index = state.annotations.firstIndex(where: { $0.id == id }),
              case .text(_, let size, let pill) = state.annotations[index].kind else {
            return
        }
        commitSnapshot()
        state.annotations[index].kind = .text(content: newText, fontSize: size, hasPillBackground: pill)
    }

    func updateBackgroundStyle(_ transform: (inout BackgroundStyle) -> Void) {
        commitSnapshot()
        transform(&state.backgroundStyle)
    }

    func applyCrop() {
        guard let cropRect = pendingCropRect,
              cropRect.width >= 8,
              cropRect.height >= 8 else {
            return
        }
        guard let baked = ExportRenderer.renderFlattenedImage(
            state: EditorDocumentState(
                workingImage: state.workingImage,
                pointSize: state.pointSize,
                backingScaleFactor: state.backingScaleFactor,
                annotations: state.annotations,
                backgroundStyle: BackgroundStyle(isEnabled: false),
                nextStepNumber: state.nextStepNumber
            )
        ),
        let cropped = ExportRenderer.cropImage(baked, rectInPoints: cropRect, pointSize: state.pointSize) else {
            return
        }

        commitSnapshot()
        state.workingImage = cropped
        state.pointSize = CGSize(
            width: CGFloat(cropped.width) / state.backingScaleFactor,
            height: CGFloat(cropped.height) / state.backingScaleFactor
        )
        state.annotations.removeAll()
        pendingCropRect = nil
        selectedAnnotationID = nil
        selectedTool = .select
    }

    func applyResize(targetPixelSize: CGSize) {
        guard let baked = ExportRenderer.renderFlattenedImage(
            state: EditorDocumentState(
                workingImage: state.workingImage,
                pointSize: state.pointSize,
                backingScaleFactor: state.backingScaleFactor,
                annotations: state.annotations,
                backgroundStyle: BackgroundStyle(isEnabled: false),
                nextStepNumber: state.nextStepNumber
            )
        ),
        let resized = ExportRenderer.resizeImage(baked, targetPixelSize: targetPixelSize) else {
            return
        }
        commitSnapshot()
        state.workingImage = resized
        state.pointSize = CGSize(
            width: CGFloat(resized.width) / state.backingScaleFactor,
            height: CGFloat(resized.height) / state.backingScaleFactor
        )
        state.annotations.removeAll()
        selectedAnnotationID = nil
    }

    func applyCanvasExpansion(topPt: CGFloat, rightPt: CGFloat, bottomPt: CGFloat, leftPt: CGFloat, fillColor: RGBAColor) {
        let scale = state.backingScaleFactor
        guard let expanded = ExportRenderer.expandCanvas(
            state.workingImage,
            topPx: Int((topPt * scale).rounded()),
            rightPx: Int((rightPt * scale).rounded()),
            bottomPx: Int((bottomPt * scale).rounded()),
            leftPx: Int((leftPt * scale).rounded()),
            fillColor: fillColor.cgColor
        ) else {
            return
        }

        commitSnapshot()
        state.workingImage = expanded
        state.pointSize = CGSize(
            width: CGFloat(expanded.width) / scale,
            height: CGFloat(expanded.height) / scale
        )
        for idx in state.annotations.indices {
            state.annotations[idx].translate(by: CGSize(width: leftPt, height: topPt))
        }
    }

    func addImageOverlay(from url: URL) {
        let accessed = url.startAccessingSecurityScopedResource()
        defer {
            if accessed { url.stopAccessingSecurityScopedResource() }
        }
        guard let nsImage = NSImage(contentsOf: url),
              let cgImage = nsImage.cgImage(forProposedRect: nil, context: nil, hints: nil) else {
            return
        }
        addImageOverlay(cgImage: cgImage)
    }

    func addImageOverlay(cgImage: CGImage) {
        guard let pngData = ExportRenderer.encodeMetadataStripped(cgImage, format: .png) else {
            return
        }

        let maxDim = min(state.pointSize.width, state.pointSize.height) * 0.45
        let aspect = CGFloat(cgImage.width) / max(1, CGFloat(cgImage.height))
        let w = min(maxDim, CGFloat(cgImage.width) / state.backingScaleFactor)
        let h = w / max(0.1, aspect)
        let origin = CGPoint(
            x: (state.pointSize.width - w) / 2,
            y: (state.pointSize.height - h) / 2
        )

        let item = AnnotationItem(
            kind: .imageOverlay(pngData: pngData),
            startPoint: origin,
            endPoint: CGPoint(x: origin.x + w, y: origin.y + h)
        )
        addAnnotation(item)
        selectedTool = .select
        statusBannerMessage = "Added image overlay"
    }

    func renderExportImage() -> CGImage? {
        ExportRenderer.renderFlattenedImage(state: state)
    }

    func exportData(format: ExportImageFormat, jpegQuality: Double) -> Data? {
        guard let flattened = renderExportImage() else { return nil }
        return ExportRenderer.encodeMetadataStripped(flattened, format: format, jpegQuality: jpegQuality)
    }

    func copyTelemetryHexToClipboard() {
        let hex = activeTelemetryHex
        let pb = NSPasteboard.general
        pb.clearContents()
        pb.setString(hex, forType: .string)
        if let clipboardHistoryStore, clipboardHistoryStore.isMonitoringEnabled {
            clipboardHistoryStore.recordText(hex)
        }
        statusBannerMessage = "Copied \(hex)"
    }

    func copyFlattenedToClipboard() {
        guard let cgImage = renderExportImage() else { return }
        let size = CGSize(
            width: CGFloat(cgImage.width) / state.backingScaleFactor,
            height: CGFloat(cgImage.height) / state.backingScaleFactor
        )
        ExportService.copyImageToClipboard(cgImage, pointSize: size)
        if let clipboardHistoryStore, clipboardHistoryStore.isMonitoringEnabled {
            clipboardHistoryStore.recordImage(cgImage)
        }
        statusBannerMessage = "Copied to clipboard"
    }

    func runOCRToClipboard() async {
        guard let cgImage = renderExportImage() else { return }
        do {
            let text = try await VisionAnalyzer.recognizeText(in: cgImage)
            VisionAnalyzer.copyToClipboard(text)
            if let clipboardHistoryStore, clipboardHistoryStore.isMonitoringEnabled {
                clipboardHistoryStore.recordText(text)
            }
            statusBannerMessage = "OCR copied (\(text.count) chars)"
        } catch {
            statusBannerMessage = error.localizedDescription
        }
    }

    func runQRScanToClipboard() async {
        guard let cgImage = renderExportImage() else { return }
        do {
            let payloads = try await VisionAnalyzer.detectBarcodes(in: cgImage)
            let joined = payloads.joined(separator: "\n")
            VisionAnalyzer.copyToClipboard(joined)
            if let clipboardHistoryStore, clipboardHistoryStore.isMonitoringEnabled {
                clipboardHistoryStore.recordText(joined)
            }
            statusBannerMessage = "QR/Barcode copied (\(payloads.count))"
        } catch {
            statusBannerMessage = error.localizedDescription
        }
    }

    func makePinCaptureResult(mode: CaptureMode = .area) -> CaptureResult? {
        guard let cgImage = renderExportImage() else { return nil }
        return CaptureResult(
            cgImage: cgImage,
            backingScaleFactor: state.backingScaleFactor,
            mode: mode
        )
    }
}
