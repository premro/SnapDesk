import AppKit
import SwiftUI

struct EditorCanvasView: View {
    @Bindable var viewModel: EditorViewModel

    @State private var draftStart: CGPoint?
    @State private var draftCurrent: CGPoint?
    @State private var draftPoints: [CGPoint] = []
    @State private var draggingAnnotationID: UUID?
    @State private var lastDragLocation: CGPoint?
    @State private var didCommitDragSnapshot = false

    @State private var pendingTextPoint: CGPoint?
    @State private var pendingTextValue = ""
    @State private var showingTextPopover = false

    var body: some View {
        let state = viewModel.state
        let bgPad = state.backgroundStyle.isEnabled ? state.backgroundStyle.padding : 0
        let totalW = (state.pointSize.width + bgPad * 2) * viewModel.zoomScale
        let totalH = (state.pointSize.height + bgPad * 2) * viewModel.zoomScale

        ZStack {
            if let rendered = renderPreviewImage() {
                Image(
                    nsImage: NSImage(
                        cgImage: rendered,
                        size: CGSize(
                            width: state.pointSize.width + bgPad * 2,
                            height: state.pointSize.height + bgPad * 2
                        )
                    )
                )
                .resizable()
                .interpolation(.high)
                .frame(width: totalW, height: totalH)
            }

            // Interactive image coordinate overlay
            ZStack(alignment: .topLeading) {
                Color.clear
                    .contentShape(Rectangle())
                    .onContinuousHover { phase in
                        switch phase {
                        case .active(let location):
                            let pt = CGPoint(
                                x: location.x / viewModel.zoomScale,
                                y: location.y / viewModel.zoomScale
                            )
                            viewModel.hoveredColor = PixelSampler.sampleColor(
                                from: viewModel.state.workingImage,
                                atPoint: pt,
                                pointSize: viewModel.state.pointSize
                            )
                        case .ended:
                            viewModel.hoveredColor = nil
                        }
                    }
                    .gesture(canvasDragGesture())

                if let selectedID = viewModel.selectedAnnotationID,
                   let selected = state.annotations.first(where: { $0.id == selectedID }) {
                    let rect = selected.boundingRect
                    Rectangle()
                        .stroke(Color.accentColor, style: StrokeStyle(lineWidth: 1.5, dash: [5, 3]))
                        .frame(width: max(12, rect.width) * viewModel.zoomScale, height: max(12, rect.height) * viewModel.zoomScale)
                        .offset(x: rect.minX * viewModel.zoomScale, y: rect.minY * viewModel.zoomScale)
                        .allowsHitTesting(false)
                }

                if let cropRect = viewModel.pendingCropRect {
                    cropOverlay(rect: cropRect)
                }

                if let measurement = viewModel.activeMeasurement {
                    let scaled = PixelMeasurement(
                        startPoint: CGPoint(x: measurement.startPoint.x * viewModel.zoomScale, y: measurement.startPoint.y * viewModel.zoomScale),
                        endPoint: CGPoint(x: measurement.endPoint.x * viewModel.zoomScale, y: measurement.endPoint.y * viewModel.zoomScale),
                        scaleFactor: measurement.scaleFactor
                    )
                    PixelRulerOverlay(measurement: scaled)
                }

                if viewModel.showPixelRuler {
                    CanvasPixelRulerBars(
                        widthPt: state.pointSize.width,
                        heightPt: state.pointSize.height,
                        zoomScale: viewModel.zoomScale,
                        scaleFactor: state.backingScaleFactor
                    )
                }

                draftOverlay()
            }
            .frame(
                width: state.pointSize.width * viewModel.zoomScale,
                height: state.pointSize.height * viewModel.zoomScale
            )
            .popover(isPresented: $showingTextPopover, arrowEdge: .bottom) {
                VStack(alignment: .leading, spacing: 10) {
                    Text("Add Text Annotation")
                        .font(.headline)
                    TextField("Enter text…", text: $pendingTextValue)
                        .textFieldStyle(.roundedBorder)
                        .frame(width: 220)
                        .onSubmit {
                            commitTextAnnotation()
                        }
                    HStack {
                        Spacer()
                        Button("Cancel") {
                            showingTextPopover = false
                        }
                        Button("Add") {
                            commitTextAnnotation()
                        }
                        .buttonStyle(.borderedProminent)
                        .disabled(pendingTextValue.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    }
                }
                .padding(14)
            }
        }
        .frame(width: totalW, height: totalH)
    }

    private func renderPreviewImage() -> CGImage? {
        ExportRenderer.renderFlattenedImage(state: viewModel.state)
    }

    private func canvasDragGesture() -> some Gesture {
        DragGesture(minimumDistance: 0)
            .onChanged { value in
                let pt = CGPoint(
                    x: value.location.x / viewModel.zoomScale,
                    y: value.location.y / viewModel.zoomScale
                )

                switch viewModel.selectedTool {
                case .select:
                    if draggingAnnotationID == nil {
                        if let hit = viewModel.state.annotations.last(where: { $0.boundingRect.insetBy(dx: -8, dy: -8).contains(pt) }) {
                            draggingAnnotationID = hit.id
                            viewModel.selectedAnnotationID = hit.id
                            lastDragLocation = pt
                            didCommitDragSnapshot = false
                        } else {
                            viewModel.selectedAnnotationID = nil
                        }
                    } else if let id = draggingAnnotationID, let prev = lastDragLocation {
                        let delta = CGSize(width: pt.x - prev.x, height: pt.y - prev.y)
                        if abs(delta.width) > 0.2 || abs(delta.height) > 0.2 {
                            if !didCommitDragSnapshot {
                                viewModel.commitSnapshot()
                                didCommitDragSnapshot = true
                            }
                            viewModel.moveAnnotation(id: id, by: delta)
                            lastDragLocation = pt
                        }
                    }

                case .stepNumber, .text:
                    break

                case .eyedropper:
                    if let picked = PixelSampler.sampleColor(
                        from: viewModel.state.workingImage,
                        atPoint: pt,
                        pointSize: viewModel.state.pointSize
                    ) {
                        viewModel.colorPickerState.activeColor = picked
                    }

                case .ruler:
                    if draftStart == nil {
                        draftStart = pt
                    }
                    draftCurrent = pt
                    if let start = draftStart {
                        viewModel.activeMeasurement = PixelMeasurement(
                            startPoint: start,
                            endPoint: pt,
                            scaleFactor: viewModel.state.backingScaleFactor
                        )
                    }

                case .freehand, .highlighter:
                    if draftStart == nil {
                        draftStart = pt
                        draftPoints = [pt]
                    } else {
                        draftPoints.append(pt)
                    }

                default:
                    if draftStart == nil {
                        draftStart = pt
                    }
                    draftCurrent = pt
                    if viewModel.selectedTool == .crop, let start = draftStart {
                        viewModel.pendingCropRect = clampedCropRect(from: start, to: pt)
                    }
                }
            }
            .onEnded { value in
                let pt = CGPoint(
                    x: value.location.x / viewModel.zoomScale,
                    y: value.location.y / viewModel.zoomScale
                )

                defer {
                    draftStart = nil
                    draftCurrent = nil
                    draftPoints = []
                    draggingAnnotationID = nil
                    lastDragLocation = nil
                    didCommitDragSnapshot = false
                }

                switch viewModel.selectedTool {
                case .select:
                    break

                case .eyedropper:
                    if let picked = PixelSampler.sampleColor(
                        from: viewModel.state.workingImage,
                        atPoint: pt,
                        pointSize: viewModel.state.pointSize
                    ) {
                        viewModel.colorPickerState.activeColor = picked
                        viewModel.strokeColor = picked.rgbaColor
                    }

                case .ruler:
                    if let start = draftStart {
                        viewModel.activeMeasurement = PixelMeasurement(
                            startPoint: start,
                            endPoint: pt,
                            scaleFactor: viewModel.state.backingScaleFactor
                        )
                    }

                case .stepNumber:
                    let item = AnnotationItem(
                        kind: .stepNumber(number: viewModel.state.nextStepNumber),
                        startPoint: pt,
                        endPoint: pt,
                        color: viewModel.strokeColor,
                        strokeWidth: viewModel.strokeWidth
                    )
                    viewModel.addAnnotation(item, incrementStepIfNeeded: true)

                case .text:
                    pendingTextPoint = pt
                    pendingTextValue = ""
                    showingTextPopover = true

                case .freehand:
                    guard draftPoints.count >= 2 else { return }
                    let item = AnnotationItem(
                        kind: .freehand(points: draftPoints),
                        startPoint: draftPoints[0],
                        endPoint: pt,
                        color: viewModel.strokeColor,
                        strokeWidth: viewModel.strokeWidth
                    )
                    viewModel.addAnnotation(item)

                case .highlighter:
                    guard draftPoints.count >= 2 else { return }
                    let item = AnnotationItem(
                        kind: .highlighter(points: draftPoints),
                        startPoint: draftPoints[0],
                        endPoint: pt,
                        color: viewModel.strokeColor,
                        strokeWidth: viewModel.strokeWidth
                    )
                    viewModel.addAnnotation(item)

                case .crop:
                    if let start = draftStart {
                        let rect = clampedCropRect(from: start, to: pt)
                        viewModel.pendingCropRect = (rect.width >= 8 && rect.height >= 8) ? rect : nil
                    }

                default:
                    guard let start = draftStart else { return }
                    let dist = hypot(pt.x - start.x, pt.y - start.y)
                    guard dist >= 4 else { return }
                    let item = makeShapeAnnotation(tool: viewModel.selectedTool, start: start, end: pt)
                    if let item {
                        viewModel.addAnnotation(item)
                    }
                }
            }
    }

    private func makeShapeAnnotation(tool: EditorTool, start: CGPoint, end: CGPoint) -> AnnotationItem? {
        let kind: AnnotationKind?
        switch tool {
        case .arrow:
            kind = .arrow
        case .line:
            kind = .line
        case .rectangle:
            kind = .rectangle
        case .ellipse:
            kind = .ellipse
        case .blur:
            kind = .blur(intensity: viewModel.blurIntensity)
        case .pixelate:
            kind = .pixelate(scale: viewModel.pixelateScale)
        case .eraseObject:
            kind = .eraseObject
        case .spotlight:
            kind = .spotlight
        case .magnifier:
            let rect = ScreenCoordinateConverter.normalizedRect(from: start, to: end)
            let center = CGPoint(x: rect.midX, y: rect.midY)
            kind = .magnifier(zoomFactor: viewModel.magnifierZoom, sourcePoint: center)
        default:
            kind = nil
        }
        guard let kind else { return nil }
        return AnnotationItem(
            kind: kind,
            startPoint: start,
            endPoint: end,
            color: viewModel.strokeColor,
            strokeWidth: viewModel.strokeWidth
        )
    }

    private func commitTextAnnotation() {
        let trimmed = pendingTextValue.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, let pt = pendingTextPoint else {
            showingTextPopover = false
            return
        }
        let item = AnnotationItem(
            kind: .text(content: trimmed, fontSize: viewModel.fontSize, hasPillBackground: viewModel.textHasPillBackground),
            startPoint: pt,
            endPoint: pt,
            color: viewModel.strokeColor,
            strokeWidth: viewModel.strokeWidth
        )
        viewModel.addAnnotation(item)
        showingTextPopover = false
    }

    private func clampedCropRect(from start: CGPoint, to end: CGPoint) -> CGRect {
        let raw = ScreenCoordinateConverter.normalizedRect(from: start, to: end)
        let bounds = CGRect(origin: .zero, size: viewModel.state.pointSize)
        return raw.intersection(bounds)
    }

    @ViewBuilder
    private func cropOverlay(rect: CGRect) -> some View {
        let z = viewModel.zoomScale
        Rectangle()
            .strokeBorder(Color.cyan, lineWidth: 2)
            .background(Color.cyan.opacity(0.12))
            .frame(width: rect.width * z, height: rect.height * z)
            .offset(x: rect.minX * z, y: rect.minY * z)
            .allowsHitTesting(false)
    }

    @ViewBuilder
    private func draftOverlay() -> some View {
        let z = viewModel.zoomScale
        if (viewModel.selectedTool == .freehand || viewModel.selectedTool == .highlighter),
           draftPoints.count >= 2 {
            Path { path in
                path.move(to: CGPoint(x: draftPoints[0].x * z, y: draftPoints[0].y * z))
                for pt in draftPoints.dropFirst() {
                    path.addLine(to: CGPoint(x: pt.x * z, y: pt.y * z))
                }
            }
            .stroke(
                viewModel.strokeColor.swiftUIColor.opacity(viewModel.selectedTool == .highlighter ? 0.4 : 1.0),
                style: StrokeStyle(
                    lineWidth: (viewModel.selectedTool == .highlighter ? max(14, viewModel.strokeWidth * 4.5) : viewModel.strokeWidth) * z,
                    lineCap: .round,
                    lineJoin: .round
                )
            )
            .allowsHitTesting(false)
        } else if let start = draftStart, let end = draftCurrent, viewModel.selectedTool != .crop, viewModel.selectedTool != .ruler {
            let rect = ScreenCoordinateConverter.normalizedRect(from: start, to: end)
            if viewModel.selectedTool == .arrow || viewModel.selectedTool == .line {
                Path { path in
                    path.move(to: CGPoint(x: start.x * z, y: start.y * z))
                    path.addLine(to: CGPoint(x: end.x * z, y: end.y * z))
                }
                .stroke(viewModel.strokeColor.swiftUIColor, lineWidth: viewModel.strokeWidth * z)
                .allowsHitTesting(false)
            } else if viewModel.selectedTool == .ellipse || viewModel.selectedTool == .magnifier {
                Ellipse()
                    .stroke(viewModel.strokeColor.swiftUIColor, style: StrokeStyle(lineWidth: 2, dash: [4, 3]))
                    .frame(width: rect.width * z, height: rect.height * z)
                    .offset(x: rect.minX * z, y: rect.minY * z)
                    .allowsHitTesting(false)
            } else {
                Rectangle()
                    .stroke(viewModel.strokeColor.swiftUIColor, style: StrokeStyle(lineWidth: 2, dash: [4, 3]))
                    .frame(width: rect.width * z, height: rect.height * z)
                    .offset(x: rect.minX * z, y: rect.minY * z)
                    .allowsHitTesting(false)
            }
        }
    }
}
