import CoreGraphics
import Foundation
import Testing
@testable import SnapDesk

struct PixelToolsPhase3Tests {

    @Test func colorConversionsHexRgbHsl() throws {
        let red = PickedColor(red: 255, green: 0, blue: 0)
        #expect(red.hexString == "#FF0000")
        #expect(red.rgbString == "rgb(255, 0, 0)")
        #expect(red.hsl == HSLColor(hue: 0, saturation: 100, lightness: 50))
        #expect(red.hslString == "hsl(0°, 100%, 50%)")

        let green = PickedColor(red: 0, green: 255, blue: 0)
        #expect(green.hsl == HSLColor(hue: 120, saturation: 100, lightness: 50))

        let parsed = try #require(PickedColor(hex: "#1E88E5"))
        #expect(parsed.red == 30)
        #expect(parsed.green == 136)
        #expect(parsed.blue == 229)

        #expect(PickedColor(hex: "invalid") == nil)
    }

    @Test func wcagContrastRatios() {
        let black = PickedColor(red: 0, green: 0, blue: 0)
        let white = PickedColor(red: 255, green: 255, blue: 255)
        let maxContrast = ColorMath.contrast(foreground: black, background: white)
        #expect(abs(maxContrast.ratio - 21.0) < 0.01)
        #expect(maxContrast.aaNormal)
        #expect(maxContrast.aaLarge)
        #expect(maxContrast.aaaNormal)
        #expect(maxContrast.aaaLarge)

        let sameContrast = ColorMath.contrast(foreground: white, background: white)
        #expect(abs(sameContrast.ratio - 1.0) < 0.001)
        #expect(!sameContrast.aaNormal)
        #expect(!sameContrast.aaLarge)

        let midGray = PickedColor(red: 118, green: 118, blue: 118) // #767676 on #FFFFFF ~ 4.54:1
        let midResult = ColorMath.contrast(foreground: midGray, background: white)
        #expect(midResult.aaNormal)
        #expect(midResult.aaLarge)
        #expect(!midResult.aaaNormal)
    }

    @Test func pixelMeasurementRightTriangleAndAngle() {
        let measurement = PixelMeasurement(
            startPoint: CGPoint(x: 10, y: 20),
            endPoint: CGPoint(x: 40, y: 60),
            scaleFactor: 2.0
        )
        #expect(measurement.dxPt == 30)
        #expect(measurement.dyPt == 40)
        #expect(measurement.distancePt == 50)
        #expect(measurement.dxPx == 60)
        #expect(measurement.dyPx == 80)
        #expect(measurement.distancePx == 100)
    }

    @Test func pixelSamplerReadsExactPixelColor() throws {
        let colorSpace = CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB()
        let ctx = try #require(CGContext(
            data: nil,
            width: 40,
            height: 40,
            bitsPerComponent: 8,
            bytesPerRow: 0,
            space: colorSpace,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ))
        ctx.setFillColor(CGColor(red: 0.0, green: 0.0, blue: 1.0, alpha: 1.0))
        ctx.fill(CGRect(x: 0, y: 0, width: 40, height: 40))
        let image = try #require(ctx.makeImage())

        let sampled = try #require(PixelSampler.sampleColor(
            from: image,
            atPoint: CGPoint(x: 10, y: 10),
            pointSize: CGSize(width: 20, height: 20)
        ))
        #expect(sampled.blue > 245)
        #expect(sampled.red < 10)
    }
}
