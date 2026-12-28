import AppKit
import CoreGraphics
import CoreImage
import Foundation
import Testing
@testable import SnapDesk

struct ExtrasPhase5Tests {

    private func makeTextImage(text: String) -> CGImage? {
        let width = 640
        let height = 180
        let colorSpace = CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB()
        guard let ctx = CGContext(
            data: nil,
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: 0,
            space: colorSpace,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else { return nil }

        ctx.setFillColor(CGColor(red: 1, green: 1, blue: 1, alpha: 1))
        ctx.fill(CGRect(x: 0, y: 0, width: width, height: height))

        let graphicsCtx = NSGraphicsContext(cgContext: ctx, flipped: false)
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = graphicsCtx
        let attrs: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: 48, weight: .bold),
            .foregroundColor: NSColor.black
        ]
        NSAttributedString(string: text, attributes: attrs).draw(at: NSPoint(x: 40, y: 60))
        NSGraphicsContext.restoreGraphicsState()
        return ctx.makeImage()
    }

    private func makeQRCodeImage(payload: String) -> CGImage? {
        guard let filter = CIFilter(name: "CIQRCodeGenerator") else { return nil }
        filter.setValue(Data(payload.utf8), forKey: "inputMessage")
        filter.setValue("M", forKey: "inputCorrectionLevel")
        guard let output = filter.outputImage else { return nil }

        let scaled = output.transformed(by: CGAffineTransform(scaleX: 10, y: 10))
        let padded = scaled.cropped(to: scaled.extent)
        let ciContext = CIContext()
        guard let qrCG = ciContext.createCGImage(padded, from: padded.extent) else { return nil }

        // Add quiet zone border so Vision barcode detector reliably recognizes it
        let margin = 40
        let w = qrCG.width + margin * 2
        let h = qrCG.height + margin * 2
        let colorSpace = CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB()
        guard let ctx = CGContext(
            data: nil,
            width: w,
            height: h,
            bitsPerComponent: 8,
            bytesPerRow: 0,
            space: colorSpace,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else { return nil }
        ctx.setFillColor(CGColor(red: 1, green: 1, blue: 1, alpha: 1))
        ctx.fill(CGRect(x: 0, y: 0, width: w, height: h))
        ctx.draw(qrCG, in: CGRect(x: margin, y: margin, width: qrCG.width, height: qrCG.height))
        return ctx.makeImage()
    }

    @Test func filenameTemplateRendersTokensAndSanitizes() {
        let fixedDate = Date(timeIntervalSince1970: 1_700_000_000)
        let rendered = FilenameTemplateEngine.render(
            template: "Shot/{mode}:{width}x{height}#{n}",
            mode: .window,
            pixelSize: CGSize(width: 1440, height: 900),
            date: fixedDate,
            sequenceNumber: 7
        )
        #expect(!rendered.contains("/"))
        #expect(!rendered.contains(":"))
        #expect(rendered.contains("Window"))
        #expect(rendered.contains("1440x900"))
        #expect(rendered.contains("7"))

        let fallback = FilenameTemplateEngine.render(
            template: "   ",
            mode: .area,
            pixelSize: CGSize(width: 100, height: 100),
            date: fixedDate
        )
        #expect(fallback.hasPrefix("SnapDesk "))
    }

    @Test func onDeviceOCRRecognizesText() async throws {
        let image = try #require(makeTextImage(text: "SNAPDESK 2026"))
        let recognized = try await VisionAnalyzer.recognizeText(in: image)
        #expect(recognized.uppercased().contains("SNAPDESK"))
        #expect(recognized.contains("2026"))
    }

    @Test func onDeviceQRReadsPayload() async throws {
        let expected = "SNAPDESK-OFFLINE-QR-98765"
        let qrImage = try #require(makeQRCodeImage(payload: expected))
        let payloads = try await VisionAnalyzer.detectBarcodes(in: qrImage)
        #expect(payloads.contains(expected))
    }

    @Test func temporaryDragFileCreatesReadablePNG() throws {
        let image = try #require(makeTextImage(text: "DRAG"))
        let url = try #require(ExportService.writeTemporaryDragFile(for: image))
        defer { try? FileManager.default.removeItem(at: url) }

        #expect(FileManager.default.fileExists(atPath: url.path))
        let data = try Data(contentsOf: url)
        #expect(data.count > 100)
    }

    @Test func bookmarkResolutionHandlesStandardBookmark() throws {
        let tempDir = FileManager.default.temporaryDirectory
        let bookmark = try tempDir.bookmarkData(
            options: [],
            includingResourceValuesForKeys: nil,
            relativeTo: nil
        )
        let resolved = ExportService.resolveFolderBookmark(bookmark)
        #expect(resolved?.standardizedFileURL.path == tempDir.standardizedFileURL.path)
        #expect(ExportService.resolveFolderBookmark(Data([0x01, 0x02])) == nil)
    }

    @MainActor
    @Test func launchAtLoginStatusDescriptionIsNonEmpty() {
        #expect(!LaunchAtLoginService.statusDescription.isEmpty)
    }

    @MainActor
    @Test func autoCopyHelperWritesPNGAndPreferenceDefaultsMatchThumbnailWorkflow() throws {
        let suiteName = "com.prem.SnapDesk.tests.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let prefs = AppPreferences(defaults: defaults)
        #expect(prefs.autoCopyAfterCapture == true)
        #expect(prefs.openEditorAfterCapture == false)
        #expect(prefs.showFloatingThumbnail == true)
        #expect(prefs.clipboardHistoryEnabled == true)
        #expect(prefs.launchAtLoginPreferred == true)

        prefs.launchAtLoginPreferred = false
        let reloaded = AppPreferences(defaults: defaults)
        #expect(reloaded.launchAtLoginPreferred == false)

        let image = try #require(makeTextImage(text: "CLIP"))
        let testPasteboard = NSPasteboard.withUniqueName()
        ExportService.copyImageToClipboard(
            image,
            pointSize: CGSize(width: 320, height: 90),
            pasteboard: testPasteboard
        )
        let pngData = testPasteboard.data(forType: .png)
        #expect(pngData != nil)
        #expect((pngData?.count ?? 0) > 100)
    }

    @MainActor
    @Test func clipboardHistoryEnforcesRecentAndPinnedCapsAndDeduplicates() throws {
        let dir = FileManager.default.temporaryDirectory
            .appendingPathComponent("SnapDeskClipTests-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: dir) }

        let store = ClipboardHistoryStore(
            storageDirectory: dir,
            isMonitoringEnabled: true,
            startMonitoringAutomatically: false
        )

        for i in 1...18 {
            store.recordText("Snippet \(i)")
        }
        #expect(store.recentItems.count == ClipboardHistoryStore.maxRecentCount)
        #expect(store.recentItems.first?.previewTitle == "Snippet 18")
        #expect(store.recentItems.last?.previewTitle == "Snippet 4")

        // Deduplication moves existing item back to front without growing count
        store.recordText("Snippet 10")
        #expect(store.recentItems.count == 15)
        #expect(store.recentItems.first?.previewTitle == "Snippet 10")

        // Pin up to 5 items; 6th pin must be rejected
        for _ in 0..<5 {
            let target = try #require(store.recentItems.first)
            #expect(store.togglePin(id: target.id) == true)
        }
        #expect(store.pinnedItems.count == ClipboardHistoryStore.maxPinnedCount)

        let extra = try #require(store.recentItems.first)
        #expect(store.togglePin(id: extra.id) == false)
        #expect(store.pinnedItems.count == 5)
    }

    @MainActor
    @Test func clipboardHistoryStoresImageRemovesDiskAssetAndClearsRecent() throws {
        let dir = FileManager.default.temporaryDirectory
            .appendingPathComponent("SnapDeskClipImgTests-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: dir) }

        let store = ClipboardHistoryStore(
            storageDirectory: dir,
            isMonitoringEnabled: true,
            startMonitoringAutomatically: false
        )

        let img = try #require(makeTextImage(text: "HISTORY"))
        store.recordImage(img)
        #expect(store.recentItems.count == 1)
        let imgItem = try #require(store.recentItems.first)
        #expect(imgItem.isImage)
        #expect(store.loadCGImage(for: imgItem) != nil)
        #expect(store.loadNSImage(for: imgItem) != nil)
        let thumb = try #require(store.loadThumbnailNSImage(for: imgItem, maxPixelSize: 200))
        #expect(max(thumb.size.width, thumb.size.height) <= 200)

        store.recordText("Keep Pinned")
        let textItem = try #require(store.recentItems.first)
        #expect(store.togglePin(id: textItem.id) == true)

        store.clearRecent()
        #expect(store.recentItems.isEmpty)
        #expect(store.pinnedItems.count == 1)

        store.delete(id: textItem.id)
        #expect(store.items.isEmpty)
    }

    @MainActor
    @Test func clipboardHistoryIgnoresConcealedPasswordManagerTypes() throws {
        let dir = FileManager.default.temporaryDirectory
            .appendingPathComponent("SnapDeskClipSecTests-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: dir) }

        let store = ClipboardHistoryStore(
            storageDirectory: dir,
            isMonitoringEnabled: true,
            startMonitoringAutomatically: false
        )

        let pb = NSPasteboard.withUniqueName()
        pb.clearContents()
        pb.declareTypes([.string, NSPasteboard.PasteboardType("org.nspasteboard.ConcealedType")], owner: nil)
        pb.setString("super-secret-password", forType: .string)

        store.pollPasteboard(pb)
        #expect(store.items.isEmpty)
    }

    @MainActor
    @Test func editorStepNumbersTelemetryHexAndImageOverlay() throws {
        let img = try #require(makeTextImage(text: "EDITOR"))
        let capture = CaptureResult(cgImage: img, backingScaleFactor: 2.0, mode: .area)
        let vm = EditorViewModel(captureResult: capture)

        #expect(vm.state.nextStepNumber == 1)
        vm.setNextStepNumber(4)
        #expect(vm.state.nextStepNumber == 4)
        vm.resetStepNumber()
        #expect(vm.state.nextStepNumber == 1)

        vm.hoveredColor = PickedColor(red: 0x22, green: 0x24, blue: 0x2A)
        #expect(vm.activeTelemetryHex == "#22242A")

        vm.addImageOverlay(cgImage: img)
        #expect(vm.state.annotations.count == 1)
        #expect(vm.selectedTool == .select)
    }
}
