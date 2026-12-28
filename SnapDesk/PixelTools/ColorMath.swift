import AppKit
import CoreGraphics
import Foundation

struct HSLColor: Equatable, Sendable {
    let hue: Int        // 0...360
    let saturation: Int // 0...100
    let lightness: Int  // 0...100
}

struct PickedColor: Equatable, Sendable {
    let red: UInt8
    let green: UInt8
    let blue: UInt8

    init(red: UInt8, green: UInt8, blue: UInt8) {
        self.red = red
        self.green = green
        self.blue = blue
    }

    init?(nsColor: NSColor) {
        guard let srgb = nsColor.usingColorSpace(.sRGB) else { return nil }
        let r = UInt8((max(0, min(1, srgb.redComponent)) * 255.0).rounded())
        let g = UInt8((max(0, min(1, srgb.greenComponent)) * 255.0).rounded())
        let b = UInt8((max(0, min(1, srgb.blueComponent)) * 255.0).rounded())
        self.init(red: r, green: g, blue: b)
    }

    init?(hex: String) {
        var cleaned = hex.trimmingCharacters(in: .whitespacesAndNewlines)
        if cleaned.hasPrefix("#") {
            cleaned.removeFirst()
        }
        guard cleaned.count == 6, let value = UInt32(cleaned, radix: 16) else {
            return nil
        }
        self.init(
            red: UInt8((value >> 16) & 0xFF),
            green: UInt8((value >> 8) & 0xFF),
            blue: UInt8(value & 0xFF)
        )
    }

    var hexString: String {
        String(format: "#%02X%02X%02X", red, green, blue)
    }

    var rgbString: String {
        "rgb(\(red), \(green), \(blue))"
    }

    var hsl: HSLColor {
        let r = Double(red) / 255.0
        let g = Double(green) / 255.0
        let b = Double(blue) / 255.0

        let maxC = max(r, g, b)
        let minC = min(r, g, b)
        let delta = maxC - minC

        let l = (maxC + minC) / 2.0
        var h: Double = 0
        var s: Double = 0

        if delta > 0.0001 {
            s = delta / (1.0 - abs(2.0 * l - 1.0))
            if maxC == r {
                h = ((g - b) / delta).truncatingRemainder(dividingBy: 6.0)
            } else if maxC == g {
                h = (b - r) / delta + 2.0
            } else {
                h = (r - g) / delta + 4.0
            }
            h *= 60.0
            if h < 0 { h += 360.0 }
        }

        return HSLColor(
            hue: Int(h.rounded()) % 360,
            saturation: Int((s * 100.0).rounded()),
            lightness: Int((l * 100.0).rounded())
        )
    }

    var hslString: String {
        let c = hsl
        return "hsl(\(c.hue)°, \(c.saturation)%, \(c.lightness)%)"
    }

    var rgbaColor: RGBAColor {
        RGBAColor(
            red: Double(red) / 255.0,
            green: Double(green) / 255.0,
            blue: Double(blue) / 255.0,
            alpha: 1.0
        )
    }
}

struct WCAGContrastResult: Equatable, Sendable {
    let ratio: Double

    var formattedRatio: String {
        String(format: "%.2f:1", ratio)
    }

    var aaNormal: Bool { ratio >= 4.5 }
    var aaLarge: Bool { ratio >= 3.0 }
    var aaaNormal: Bool { ratio >= 7.0 }
    var aaaLarge: Bool { ratio >= 4.5 }
}

enum ColorMath {
    static func relativeLuminance(of color: PickedColor) -> Double {
        func linearize(_ channel: UInt8) -> Double {
            let v = Double(channel) / 255.0
            return v <= 0.04045 ? (v / 12.92) : pow((v + 0.055) / 1.055, 2.4)
        }
        let r = linearize(color.red)
        let g = linearize(color.green)
        let b = linearize(color.blue)
        return 0.2126 * r + 0.7152 * g + 0.0722 * b
    }

    static func contrast(foreground: PickedColor, background: PickedColor) -> WCAGContrastResult {
        let l1 = relativeLuminance(of: foreground)
        let l2 = relativeLuminance(of: background)
        let lighter = max(l1, l2)
        let darker = min(l1, l2)
        let ratio = (lighter + 0.05) / (darker + 0.05)
        return WCAGContrastResult(ratio: ratio)
    }
}

struct PixelMeasurement: Equatable, Sendable {
    let startPoint: CGPoint
    let endPoint: CGPoint
    let scaleFactor: CGFloat

    var dxPt: CGFloat { abs(endPoint.x - startPoint.x) }
    var dyPt: CGFloat { abs(endPoint.y - startPoint.y) }
    var distancePt: CGFloat { hypot(dxPt, dyPt) }

    var dxPx: Int { Int((dxPt * scaleFactor).rounded()) }
    var dyPx: Int { Int((dyPt * scaleFactor).rounded()) }
    var distancePx: Int { Int((distancePt * scaleFactor).rounded()) }

    var angleDegrees: Double {
        let angle = atan2(endPoint.y - startPoint.y, endPoint.x - startPoint.x) * 180.0 / .pi
        return angle
    }
}

enum PixelSampler {
    static func sampleColor(
        from image: CGImage,
        atPoint pointInPoints: CGPoint,
        pointSize: CGSize
    ) -> PickedColor? {
        let scaleX = CGFloat(image.width) / max(1, pointSize.width)
        let scaleY = CGFloat(image.height) / max(1, pointSize.height)
        let px = max(0, min(image.width - 1, Int((pointInPoints.x * scaleX).rounded())))
        let py = max(0, min(image.height - 1, Int((pointInPoints.y * scaleY).rounded())))

        guard let cropped = image.cropping(to: CGRect(x: px, y: py, width: 1, height: 1)) else {
            return nil
        }
        let colorSpace = CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB()
        var pixel = [UInt8](repeating: 0, count: 4)
        guard let ctx = CGContext(
            data: &pixel,
            width: 1,
            height: 1,
            bitsPerComponent: 8,
            bytesPerRow: 4,
            space: colorSpace,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else {
            return nil
        }
        ctx.draw(cropped, in: CGRect(x: 0, y: 0, width: 1, height: 1))
        return PickedColor(red: pixel[0], green: pixel[1], blue: pixel[2])
    }
}
