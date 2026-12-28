import CoreGraphics
import Foundation
import ImageIO
import Testing
@testable import SnapDesk

@MainActor
struct EditorPhase2Tests {

    private func makeHighContrastTestImage(width: Int = 200, height: Int = 200) -> CGImage {
        let colorSpace = CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB()
        let ctx = CGContext(
            data: nil,
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: 0,
            space: colorSpace,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        )!
        // White background
        ctx.setFillColor(CGColor(red: 1, green: 1, blue: 1, alpha: 1))
        ctx.fill(CGRect(x: 0, y: 0, width: width, height: height))

        // Sharp alternating black & white vertical stripes in center (40..160)
        for x in stride(from: 40, to: 160, by: 4) {
            ctx.setFillColor(CGColor(red: 0, green: 0, blue: 0, alpha: 1))
            ctx.fill(CGRect(x: x, y: 40, width: 2, height: 120))
        }
        return ctx.makeImage()!
    }

    private func readRGBPixel(from image: CGImage, x: Int, y: Int) -> (r: UInt8, g: UInt8, b: UInt8) {
        let colorSpace = CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB()
        var pixel = [UInt8](repeating: 0, count: 4)
        let ctx = CGContext(
            data: &pixel,
            width: 1,
            height: 1,
            bitsPerComponent: 8,
            bytesPerRow: 4,
            space: colorSpace,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        )!
        let cropped = image.cropping(to: CGRect(x: x, y: y, width: 1, height: 1))!
        ctx.draw(cropped, in: CGRect(x: 0, y: 0, width: 1, height: 1))
        return (pixel[0], pixel[1], pixel[2])
    }

    @Test func undoRedoTracksAnnotationsAndBackground() {
        let capture = CaptureResult(cgImage: makeHighContrastTestImage(), backingScaleFactor: 1.0, mode: .area)
        let vm = EditorViewModel(captureResult: capture)

        #expect(!vm.canUndo)
        #expect(!vm.canRedo)

        let arrow = AnnotationItem(
            kind: .arrow,
            startPoint: CGPoint(x: 10, y: 10),
            endPoint: CGPoint(x: 90, y: 90)
        )
        vm.addAnnotation(arrow)
        #expect(vm.state.annotations.count == 1)
        #expect(vm.canUndo)

        vm.updateBackgroundStyle { $0.isEnabled = true }
        #expect(vm.state.backgroundStyle.isEnabled)

        vm.undo()
        #expect(!vm.state.backgroundStyle.isEnabled)
        #expect(vm.canRedo)

        vm.undo()
        #expect(vm.state.annotations.isEmpty)

        vm.redo()
        #expect(vm.state.annotations.count == 1)
    }

    @Test func blurAndPixelateAreIrreversibleInExportedPNG() throws {
        let sourceImage = makeHighContrastTestImage(width: 200, height: 200)
        let capture = CaptureResult(cgImage: sourceImage, backingScaleFactor: 1.0, mode: .area)
        let vm = EditorViewModel(captureResult: capture)

        // Confirm source has pure black (0,0,0) and pure white (255,255,255) pixels in the stripe zone
        let origBlack = readRGBPixel(from: sourceImage, x: 80, y: 100)
        let origWhite = readRGBPixel(from: sourceImage, x: 82, y: 100)
        #expect(origBlack.r < 10 && origWhite.r > 245)

        // Apply heavy blur over (40,40,120,120)
        vm.addAnnotation(
            AnnotationItem(
                kind: .blur(intensity: 16),
                startPoint: CGPoint(x: 40, y: 40),
                endPoint: CGPoint(x: 160, y: 160)
            )
        )

        let data = try #require(vm.exportData(format: .png, jpegQuality: 0.9))
        let imageSource = try #require(CGImageSourceCreateWithData(data as CFData, nil))
        #expect(CGImageSourceGetCount(imageSource) == 1) // Single flattened raster layer

        let exportedImage = try #require(CGImageSourceCreateImageAtIndex(imageSource, 0, nil))
        let blurredPx = readRGBPixel(from: exportedImage, x: 80, y: 100)
        // Sharp 0 vs 255 contrast is destroyed and averaged into mid-gray
        #expect(blurredPx.r > 40 && blurredPx.r < 215)

        // Now test pixelate on a fresh editor
        let vm2 = EditorViewModel(captureResult: capture)
        vm2.addAnnotation(
            AnnotationItem(
                kind: .pixelate(scale: 20),
                startPoint: CGPoint(x: 40, y: 40),
                endPoint: CGPoint(x: 160, y: 160)
            )
        )
        let pixData = try #require(vm2.exportData(format: .png, jpegQuality: 0.9))
        let pixSource = try #require(CGImageSourceCreateWithData(pixData as CFData, nil))
        let pixImage = try #require(CGImageSourceCreateImageAtIndex(pixSource, 0, nil))
        let p1 = readRGBPixel(from: pixImage, x: 80, y: 100)
        let p2 = readRGBPixel(from: pixImage, x: 82, y: 100)
        // Adjacent 2px stripes now share the same quantized mosaic cell color
        #expect(abs(Int(p1.r) - Int(p2.r)) <= 5)
    }

    @Test func exportedFilesStripAllMetadataAndContainNoCredit() throws {
        let capture = CaptureResult(cgImage: makeHighContrastTestImage(), backingScaleFactor: 1.0, mode: .area)
        let vm = EditorViewModel(captureResult: capture)

        for format in ExportImageFormat.allCases {
            let data = try #require(vm.exportData(format: format, jpegQuality: 0.85))
            let source = try #require(CGImageSourceCreateWithData(data as CFData, nil))
            let props = (CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any]) ?? [:]

            if let exif = props[kCGImagePropertyExifDictionary] as? [CFString: Any] {
                let allowedStructuralKeys: Set<CFString> = [
                    kCGImagePropertyExifColorSpace,
                    kCGImagePropertyExifPixelXDimension,
                    kCGImagePropertyExifPixelYDimension
                ]
                let extraKeys = Set(exif.keys).subtracting(allowedStructuralKeys)
                #expect(extraKeys.isEmpty)
            }
            #expect(props[kCGImagePropertyIPTCDictionary] == nil)
            #expect(props[kCGImagePropertyGPSDictionary] == nil)
            #expect(props[kCGImagePropertyTIFFDictionary] == nil)

            let rawString = String(decoding: data, as: UTF8.self)
            #expect(!rawString.contains("Created by Prem"))
            #expect(!rawString.contains("SnapDesk"))
        }
    }

    @Test func cropResizeExpandAndBackgroundDimensions() throws {
        let capture = CaptureResult(cgImage: makeHighContrastTestImage(width: 200, height: 100), backingScaleFactor: 1.0, mode: .area)
        let vm = EditorViewModel(captureResult: capture)

        // Crop to 100x50
        vm.pendingCropRect = CGRect(x: 20, y: 10, width: 100, height: 50)
        vm.applyCrop()
        #expect(vm.state.workingImage.width == 100)
        #expect(vm.state.workingImage.height == 50)

        // Expand canvas by +10 top, +20 right, +30 bottom, +40 left => 160x90
        vm.applyCanvasExpansion(topPt: 10, rightPt: 20, bottomPt: 30, leftPt: 40, fillColor: .white)
        #expect(vm.state.workingImage.width == 160)
        #expect(vm.state.workingImage.height == 90)

        // Enable background padding of 20pt (scale 1.0 => +40px W & H)
        vm.updateBackgroundStyle {
            $0.isEnabled = true
            $0.padding = 20
        }
        let withBg = try #require(vm.renderExportImage())
        #expect(withBg.width == 200)
        #expect(withBg.height == 130)

        // Resize to 80x65
        vm.updateBackgroundStyle { $0.isEnabled = false }
        vm.applyResize(targetPixelSize: CGSize(width: 80, height: 65))
        #expect(vm.state.workingImage.width == 80)
        #expect(vm.state.workingImage.height == 65)
    }
}
