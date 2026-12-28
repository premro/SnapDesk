import AppKit
import SwiftUI
import UniformTypeIdentifiers

struct EditorWindowView: View {
    @Bindable var viewModel: EditorViewModel
    let preferences: AppPreferences
    let onPin: ((CaptureResult) -> Void)?
    var onClose: (() -> Void)? = nil

    @State private var showingResizeSheet = false
    @State private var showingExpandSheet = false
    @State private var showingClipboardPopover = false
    @State private var resizeWidthText = ""
    @State private var resizeHeightText = ""
    @State private var lockAspectRatio = true
    @State private var expandTop = "40"
    @State private var expandRight = "40"
    @State private var expandBottom = "40"
    @State private var expandLeft = "40"
    @State private var tabMonitor: Any?

    private static let toolbarTools: [EditorTool] = [
        .select,
        .arrow,
        .line,
        .rectangle,
        .ellipse,
        .text,
        .stepNumber,
        .ruler,
        .blur,
        .pixelate,
        .eraseObject,
        .spotlight,
        .magnifier,
        .freehand,
        .highlighter,
        .eyedropper,
        .crop
    ]

    var body: some View {
        VStack(spacing: 0) {
            topActionBar
            if viewModel.pendingCropRect != nil {
                Divider()
                cropConfirmBar
            }
            Divider()
            HStack(spacing: 0) {
                canvasScrollArea
                Divider()
                rightInspector
            }
        }
        .frame(minWidth: 1040, minHeight: 620)
        .sheet(isPresented: $showingResizeSheet) {
            resizeSheet
        }
        .sheet(isPresented: $showingExpandSheet) {
            expandCanvasSheet
        }
        .onAppear {
            installTabKeyMonitor()
        }
        .onDisappear {
            removeTabKeyMonitor()
        }
    }

    // MARK: - Sleek Shottr-Style Top Toolbar

    private var topActionBar: some View {
        HStack(spacing: 8) {
            // Left Quick Actions: Copy, Save, Pin, Clipboard History
            HStack(spacing: 4) {
                toolbarIconButton(
                    systemImage: "doc.on.doc",
                    help: "Copy to Clipboard (⌘C)",
                    accessibilityLabel: "Copy"
                ) {
                    viewModel.copyFlattenedToClipboard()
                }
                .keyboardShortcut("c", modifiers: [.command])

                toolbarIconButton(
                    systemImage: "checkmark.circle",
                    help: "Copy & Close Editor (⌘↩)",
                    accessibilityLabel: "Copy & Close"
                ) {
                    viewModel.copyFlattenedToClipboard()
                    onClose?()
                }
                .keyboardShortcut(.return, modifiers: [.command])

                toolbarIconButton(
                    systemImage: "square.and.arrow.down",
                    help: "Save Screenshot (⌘S)",
                    accessibilityLabel: "Save…"
                ) {
                    saveExportWithPanel()
                }
                .keyboardShortcut("s", modifiers: [.command])

                if let onPin {
                    toolbarIconButton(
                        systemImage: "pin",
                        help: "Pin Floating Window",
                        accessibilityLabel: "Pin"
                    ) {
                        if let pinResult = viewModel.makePinCaptureResult() {
                            onPin(pinResult)
                        }
                    }
                }

                if let clipboardStore = viewModel.clipboardHistoryStore {
                    toolbarIconButton(
                        systemImage: "list.clipboard",
                        help: "Offline Clipboard History (15 recent, 5 pinned)",
                        accessibilityLabel: "Clipboard History",
                        isActive: showingClipboardPopover
                    ) {
                        showingClipboardPopover.toggle()
                    }
                    .popover(isPresented: $showingClipboardPopover, arrowEdge: .bottom) {
                        ClipboardHistoryView(
                            store: clipboardStore,
                            onInsertImageInEditor: { cgImage in
                                viewModel.addImageOverlay(cgImage: cgImage)
                                showingClipboardPopover = false
                            }
                        )
                        .frame(width: 390, height: 460)
                    }
                }
            }

            toolbarDivider

            // Center Icon-First Annotation & Redaction Tool Strip (includes Step Numbers)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 3) {
                    ForEach(Self.toolbarTools) { tool in
                        toolButton(for: tool)
                    }
                }
                .padding(.vertical, 2)
            }

            // Secondary canvas/export menu
            Menu {
                Button {
                    viewModel.copyFlattenedToClipboard()
                    onClose?()
                } label: {
                    Label("Copy & Close", systemImage: "checkmark.circle")
                }
                .keyboardShortcut(.return, modifiers: [.command])

                Divider()

                Button {
                    resizeWidthText = "\(viewModel.state.workingImage.width)"
                    resizeHeightText = "\(viewModel.state.workingImage.height)"
                    showingResizeSheet = true
                } label: {
                    Label("Resize Image…", systemImage: "arrow.up.left.and.arrow.down.right")
                }

                Button {
                    showingExpandSheet = true
                } label: {
                    Label("Expand Canvas…", systemImage: "rectangle.expand.vertical")
                }

                Button {
                    openImageOverlayPanel()
                } label: {
                    Label("Add Image Overlay…", systemImage: "photo.badge.plus")
                }

                Divider()

                Toggle(isOn: $viewModel.showPixelRuler) {
                    Label("Show Pixel Rulers", systemImage: "ruler")
                }
            } label: {
                Image(systemName: "ellipsis")
                    .font(.system(size: 13, weight: .semibold))
                    .frame(width: 26, height: 26)
                    .contentShape(Rectangle())
            }
            .menuStyle(.borderlessButton)
            .fixedSize()
            .help("Canvas & Export Actions")

            toolbarDivider

            // Right Vision & History Actions + Live Telemetry (HEX, Image Size, Zoom)
            HStack(spacing: 6) {
                toolbarIconButton(
                    systemImage: "text.viewfinder",
                    help: "Extract Text (OCR)",
                    accessibilityLabel: "OCR"
                ) {
                    Task { await viewModel.runOCRToClipboard() }
                }

                toolbarIconButton(
                    systemImage: "qrcode.viewfinder",
                    help: "Scan QR / Barcode",
                    accessibilityLabel: "QR"
                ) {
                    Task { await viewModel.runQRScanToClipboard() }
                }

                toolbarIconButton(
                    systemImage: "arrow.uturn.backward",
                    help: "Undo (⌘Z)",
                    accessibilityLabel: "Undo",
                    tint: viewModel.canUndo ? .orange : nil
                ) {
                    viewModel.undo()
                }
                .disabled(!viewModel.canUndo)
                .keyboardShortcut("z", modifiers: [.command])

                toolbarIconButton(
                    systemImage: "arrow.uturn.forward",
                    help: "Redo (⇧⌘Z)",
                    accessibilityLabel: "Redo"
                ) {
                    viewModel.redo()
                }
                .disabled(!viewModel.canRedo)
                .keyboardShortcut("z", modifiers: [.command, .shift])

                toolbarDivider

                // Live Pixel Color Swatch + HEX + "Tab to copy"
                Button {
                    viewModel.copyTelemetryHexToClipboard()
                } label: {
                    HStack(spacing: 7) {
                        let c = viewModel.activeTelemetryColor
                        Circle()
                            .fill(
                                Color(
                                    .sRGB,
                                    red: Double(c.red) / 255.0,
                                    green: Double(c.green) / 255.0,
                                    blue: Double(c.blue) / 255.0
                                )
                            )
                            .frame(width: 18, height: 18)
                            .overlay(
                                Circle()
                                    .strokeBorder(.primary.opacity(0.24), lineWidth: 1)
                            )

                        VStack(alignment: .leading, spacing: 0) {
                            Text(viewModel.activeTelemetryHex)
                                .font(.system(size: 11, weight: .semibold, design: .monospaced))
                                .foregroundStyle(.primary)
                            Text("Tab to copy")
                                .font(.system(size: 9.5))
                                .foregroundStyle(.secondary)
                        }
                    }
                    .padding(.horizontal, 4)
                    .padding(.vertical, 2)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help("Live pixel color under cursor — press Tab or click to copy HEX")

                toolbarDivider

                // Image Size telemetry (click to resize or expand)
                Menu {
                    Button("Resize Image…") {
                        resizeWidthText = "\(viewModel.state.workingImage.width)"
                        resizeHeightText = "\(viewModel.state.workingImage.height)"
                        showingResizeSheet = true
                    }
                    Button("Expand Canvas…") {
                        showingExpandSheet = true
                    }
                } label: {
                    VStack(alignment: .leading, spacing: 0) {
                        Text("\(Int(viewModel.state.pointSize.width.rounded()))×\(Int(viewModel.state.pointSize.height.rounded()))pt")
                            .font(.system(size: 11, weight: .semibold, design: .monospaced))
                            .foregroundStyle(.primary)
                        Text("Image size")
                            .font(.system(size: 9.5))
                            .foregroundStyle(.secondary)
                    }
                    .padding(.horizontal, 4)
                    .padding(.vertical, 2)
                }
                .menuStyle(.borderlessButton)
                .fixedSize()
                .help("Click to Resize or Expand Canvas")

                toolbarDivider

                // Zoom telemetry menu
                Menu {
                    ForEach([0.5, 0.75, 1.0, 1.5, 2.0, 4.0], id: \.self) { level in
                        Button("\(Int((level * 100).rounded()))%") {
                            viewModel.zoomScale = level
                        }
                    }
                    Divider()
                    Button("Zoom In") {
                        viewModel.zoomScale = min(8.0, viewModel.zoomScale + 0.25)
                    }
                    Button("Zoom Out") {
                        viewModel.zoomScale = max(0.25, viewModel.zoomScale - 0.25)
                    }
                    Toggle("Show Pixel Rulers", isOn: $viewModel.showPixelRuler)
                } label: {
                    VStack(alignment: .leading, spacing: 0) {
                        Text("\(Int((viewModel.zoomScale * 100).rounded()))%")
                            .font(.system(size: 11, weight: .semibold, design: .monospaced))
                            .foregroundStyle(.primary)
                        Text("Zoom")
                            .font(.system(size: 9.5))
                            .foregroundStyle(.secondary)
                    }
                    .padding(.horizontal, 4)
                    .padding(.vertical, 2)
                }
                .menuStyle(.borderlessButton)
                .fixedSize()
                .help("Adjust Canvas Zoom")
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 6)
        .background(.bar)
    }

    private var toolbarDivider: some View {
        Divider()
            .frame(height: 20)
            .padding(.horizontal, 1)
    }

    private func toolbarIconButton(
        systemImage: String,
        help: String,
        accessibilityLabel: String,
        isActive: Bool = false,
        tint: Color? = nil,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            Image(systemName: systemImage)
                .font(.system(size: 13.5, weight: .medium))
                .foregroundStyle(tint ?? .primary)
                .frame(width: 28, height: 28)
                .background(
                    isActive ? Color.accentColor.opacity(0.22) : Color.clear,
                    in: RoundedRectangle(cornerRadius: 6, style: .continuous)
                )
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(help)
        .accessibilityLabel(accessibilityLabel)
    }

    private func toolButton(for tool: EditorTool) -> some View {
        let isSelected = viewModel.selectedTool == tool
        return Button {
            viewModel.selectedTool = tool
            if tool != .crop {
                viewModel.pendingCropRect = nil
            }
        } label: {
            Image(systemName: tool.systemImage)
                .font(.system(size: 13.5, weight: .medium))
                .foregroundStyle(isSelected ? Color.accentColor : Color.primary)
                .frame(width: 28, height: 28)
                .background(
                    isSelected
                    ? Color.accentColor.opacity(0.22)
                    : Color.clear,
                    in: RoundedRectangle(cornerRadius: 6, style: .continuous)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .strokeBorder(isSelected ? Color.accentColor.opacity(0.45) : Color.clear, lineWidth: 1)
                )
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(tool.title)
        .accessibilityLabel(tool.title)
        .accessibilityIdentifier("editor-tool-\(tool.rawValue)")
    }

    private var cropConfirmBar: some View {
        HStack(spacing: 10) {
            Label("Crop selection ready — drag edges to adjust or apply now.", systemImage: "crop")
                .font(.caption)
                .foregroundStyle(.secondary)
            Spacer()
            Button("Cancel Crop") {
                viewModel.pendingCropRect = nil
            }
            .controlSize(.small)
            Button("Apply Crop") {
                viewModel.applyCrop()
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.small)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 6)
        .background(.quaternary.opacity(0.25))
    }

    private var canvasScrollArea: some View {
        ScrollView([.horizontal, .vertical]) {
            ZStack {
                EditorCanvasView(viewModel: viewModel)
                    .padding(32)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .background(Color(nsColor: .underPageBackgroundColor))
        .overlay(alignment: .bottomLeading) {
            HStack(spacing: 12) {
                Text("\(viewModel.state.workingImage.width) × \(viewModel.state.workingImage.height) px")
                    .font(.caption.monospacedDigit())
                if let banner = viewModel.statusBannerMessage {
                    Text(banner)
                        .font(.caption)
                        .foregroundStyle(.teal)
                }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .background(.ultraThinMaterial, in: Capsule())
            .padding(10)
        }
    }

    private var rightInspector: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                VStack(alignment: .leading, spacing: 10) {
                    Text("Tool: \(viewModel.selectedTool.title)")
                        .font(.headline)

                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 26))], spacing: 6) {
                        ForEach(RGBAColor.palette, id: \.self) { color in
                            Button {
                                viewModel.strokeColor = color
                            } label: {
                                Circle()
                                    .fill(color.swiftUIColor)
                                    .frame(width: 22, height: 22)
                                    .overlay(
                                        Circle()
                                            .strokeBorder(
                                                viewModel.strokeColor == color ? Color.accentColor : Color.secondary.opacity(0.4),
                                                lineWidth: viewModel.strokeColor == color ? 2.5 : 1
                                            )
                                    )
                            }
                            .buttonStyle(.plain)
                        }
                    }

                    VStack(alignment: .leading, spacing: 2) {
                        HStack {
                            Text("Stroke")
                                .font(.caption)
                            Spacer()
                            Text("\(Int(viewModel.strokeWidth)) pt")
                                .font(.caption.monospacedDigit())
                                .foregroundStyle(.secondary)
                        }
                        Slider(value: $viewModel.strokeWidth, in: 1...14)
                    }

                    if viewModel.selectedTool == .stepNumber {
                        VStack(alignment: .leading, spacing: 8) {
                            HStack {
                                Text("Next Badge")
                                    .font(.caption)
                                Spacer()
                                Text("#\(viewModel.state.nextStepNumber)")
                                    .font(.caption.monospacedDigit().bold())
                                    .padding(.horizontal, 7)
                                    .padding(.vertical, 2)
                                    .background(viewModel.strokeColor.swiftUIColor.opacity(0.22), in: Capsule())
                            }
                            HStack(spacing: 6) {
                                Button {
                                    viewModel.setNextStepNumber(viewModel.state.nextStepNumber - 1)
                                } label: {
                                    Image(systemName: "minus")
                                        .frame(width: 22, height: 20)
                                }
                                .buttonStyle(.bordered)
                                .controlSize(.small)
                                .disabled(viewModel.state.nextStepNumber <= 1)

                                Button {
                                    viewModel.setNextStepNumber(viewModel.state.nextStepNumber + 1)
                                } label: {
                                    Image(systemName: "plus")
                                        .frame(width: 22, height: 20)
                                }
                                .buttonStyle(.bordered)
                                .controlSize(.small)

                                Spacer()

                                Button("Reset to 1") {
                                    viewModel.resetStepNumber()
                                }
                                .controlSize(.small)
                                .disabled(viewModel.state.nextStepNumber == 1)
                            }
                            Text("Click on the canvas to place numbered badges (1, 2, 3…).")
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                        }
                    }

                    if viewModel.selectedTool == .text {
                        VStack(alignment: .leading, spacing: 4) {
                            HStack {
                                Text("Font Size")
                                    .font(.caption)
                                Spacer()
                                Text("\(Int(viewModel.fontSize)) pt")
                                    .font(.caption.monospacedDigit())
                            }
                            Slider(value: $viewModel.fontSize, in: 12...48)
                            Toggle("Dark Pill Background", isOn: $viewModel.textHasPillBackground)
                                .font(.caption)
                        }
                    }

                    if viewModel.selectedTool == .blur {
                        VStack(alignment: .leading, spacing: 2) {
                            HStack {
                                Text("Blur Radius")
                                    .font(.caption)
                                Spacer()
                                Text("\(Int(viewModel.blurIntensity))")
                                    .font(.caption.monospacedDigit())
                            }
                            Slider(value: $viewModel.blurIntensity, in: 4...40)
                        }
                    }

                    if viewModel.selectedTool == .pixelate {
                        VStack(alignment: .leading, spacing: 2) {
                            HStack {
                                Text("Pixel Scale")
                                    .font(.caption)
                                Spacer()
                                Text("\(Int(viewModel.pixelateScale))")
                                    .font(.caption.monospacedDigit())
                            }
                            Slider(value: $viewModel.pixelateScale, in: 6...40)
                        }
                    }

                    if viewModel.selectedTool == .magnifier {
                        VStack(alignment: .leading, spacing: 2) {
                            HStack {
                                Text("Zoom Factor")
                                    .font(.caption)
                                Spacer()
                                Text(String(format: "%.1fx", viewModel.magnifierZoom))
                                    .font(.caption.monospacedDigit())
                            }
                            Slider(value: $viewModel.magnifierZoom, in: 1.5...4.0, step: 0.5)
                        }
                    }

                    if viewModel.selectedAnnotationID != nil {
                        Button(role: .destructive) {
                            viewModel.deleteSelectedAnnotation()
                        } label: {
                            Label("Delete Selected", systemImage: "trash")
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.bordered)
                    }
                }

                Divider()
                BackgroundStylingPanel(viewModel: viewModel)
                Divider()
                ColorAndContrastView(state: viewModel.colorPickerState)
            }
            .padding(14)
        }
        .frame(width: 268)
        .background(.background.secondary)
    }

    private var resizeSheet: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Resize Image (Pixels)")
                .font(.headline)
            HStack {
                TextField("Width", text: $resizeWidthText)
                    .textFieldStyle(.roundedBorder)
                    .onChange(of: resizeWidthText) { _, newValue in
                        guard lockAspectRatio, let w = Double(newValue), w > 0 else { return }
                        let origW = Double(viewModel.state.workingImage.width)
                        let origH = Double(viewModel.state.workingImage.height)
                        let h = Int((w * origH / max(1, origW)).rounded())
                        resizeHeightText = "\(max(1, h))"
                    }
                Text("×")
                TextField("Height", text: $resizeHeightText)
                    .textFieldStyle(.roundedBorder)
            }
            Toggle("Lock aspect ratio", isOn: $lockAspectRatio)
            HStack {
                Spacer()
                Button("Cancel") { showingResizeSheet = false }
                Button("Apply") {
                    if let w = Double(resizeWidthText), let h = Double(resizeHeightText), w >= 1, h >= 1 {
                        viewModel.applyResize(targetPixelSize: CGSize(width: w, height: h))
                    }
                    showingResizeSheet = false
                }
                .buttonStyle(.borderedProminent)
            }
        }
        .padding(20)
        .frame(width: 320)
    }

    private var expandCanvasSheet: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Expand Canvas (Points)")
                .font(.headline)
            Grid(horizontalSpacing: 10, verticalSpacing: 8) {
                GridRow {
                    Text("Top")
                    TextField("40", text: $expandTop).textFieldStyle(.roundedBorder)
                    Text("Bottom")
                    TextField("40", text: $expandBottom).textFieldStyle(.roundedBorder)
                }
                GridRow {
                    Text("Left")
                    TextField("40", text: $expandLeft).textFieldStyle(.roundedBorder)
                    Text("Right")
                    TextField("40", text: $expandRight).textFieldStyle(.roundedBorder)
                }
            }
            HStack {
                Spacer()
                Button("Cancel") { showingExpandSheet = false }
                Button("Expand") {
                    viewModel.applyCanvasExpansion(
                        topPt: CGFloat(Double(expandTop) ?? 0),
                        rightPt: CGFloat(Double(expandRight) ?? 0),
                        bottomPt: CGFloat(Double(expandBottom) ?? 0),
                        leftPt: CGFloat(Double(expandLeft) ?? 0),
                        fillColor: .white
                    )
                    showingExpandSheet = false
                }
                .buttonStyle(.borderedProminent)
            }
        }
        .padding(20)
        .frame(width: 340)
    }

    private func installTabKeyMonitor() {
        guard tabMonitor == nil else { return }
        tabMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            // keyCode 48 == Tab
            guard event.keyCode == 48,
                  event.modifierFlags.intersection([.command, .control, .option, .shift]).isEmpty,
                  !showingResizeSheet,
                  !showingExpandSheet,
                  !showingClipboardPopover else {
                return event
            }
            if NSApp.keyWindow?.firstResponder is NSTextView {
                return event
            }
            viewModel.copyTelemetryHexToClipboard()
            return nil
        }
    }

    private func removeTabKeyMonitor() {
        if let tabMonitor {
            NSEvent.removeMonitor(tabMonitor)
            self.tabMonitor = nil
        }
    }

    private func openImageOverlayPanel() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.png, .jpeg, .heic, .tiff]
        panel.allowsMultipleSelection = false
        panel.canChooseDirectories = false
        if panel.runModal() == .OK, let url = panel.url {
            viewModel.addImageOverlay(from: url)
        }
    }

    private func saveExportWithPanel() {
        guard let flattened = viewModel.renderExportImage() else { return }
        if let savedURL = ExportService.saveImage(
            flattened,
            mode: .area,
            preferences: preferences,
            forceSavePanel: preferences.defaultFolderBookmark == nil
        ) {
            viewModel.statusBannerMessage = "Saved \(savedURL.lastPathComponent)"
        }
    }
}
