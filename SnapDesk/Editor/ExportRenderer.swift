import AppKit
import CoreGraphics
import CoreImage
import Foundation
import ImageIO
import UniformTypeIdentifiers

enum ExportRenderer {
    private static let ciContext = CIContext(options: [.useSoftwareRenderer: false])

    /// Renders the complete flattened image with irreversible blur/pixelate/erase redactions,
    /// annotations, and optional background padding/gradient/rounded corners/shadow.
    static func renderFlattenedImage(state: EditorDocumentState) -> CGImage? {
        let basePixelWidth = state.workingImage.width
        let basePixelHeight = state.workingImage.height
        let scaleX = CGFloat(basePixelWidth) / max(1, state.pointSize.width)
        let scaleY = CGFloat(basePixelHeight) / max(1, state.pointSize.height)

        // 1. Apply irreversible pixel redactions (blur, pixelate, erase) directly onto base image
        guard let redactedImage = applyIrreversibleRedactions(
            to: state.workingImage,
            annotations: state.annotations,
            scaleX: scaleX,
            scaleY: scaleY
        ) else {
            return nil
        }

        // 2. Render vector/text/spotlight/magnifier/overlay annotations into the working image pixels
        guard let annotatedImage = renderAnnotationsOntoImage(
            baseImage: redactedImage,
            annotations: state.annotations,
            pointSize: state.pointSize,
            scaleX: scaleX,
            scaleY: scaleY
        ) else {
            return nil
        }

        // 3. Apply background padding, gradient, rounded corners & shadow if enabled
        guard state.backgroundStyle.isEnabled else {
            return annotatedImage
        }
        return renderWithBackground(
            foreground: annotatedImage,
            style: state.backgroundStyle,
            scale: max(scaleX, scaleY)
        )
    }

    /// Irreversibly bakes blur, pixelate, and erase-object regions directly into the raster buffer.
    static func applyIrreversibleRedactions(
        to image: CGImage,
        annotations: [AnnotationItem],
        scaleX: CGFloat,
        scaleY: CGFloat
    ) -> CGImage? {
        let width = image.width
        let height = image.height
        let colorSpace = CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB()

        guard let ctx = CGContext(
            data: nil,
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: 0,
            space: colorSpace,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else {
            return nil
        }

        ctx.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))

        let redactions = annotations.filter {
            switch $0.kind {
            case .blur, .pixelate, .eraseObject:
                return true
            default:
                return false
            }
        }
        guard !redactions.isEmpty else {
            return ctx.makeImage()
        }

        for item in redactions {
            guard let currentSnapshot = ctx.makeImage() else { continue }
            let pointRect = item.boundingRect
            // Convert top-left point rect to bottom-left pixel rect for CGContext
            let pixelRect = CGRect(
                x: pointRect.minX * scaleX,
                y: CGFloat(height) - pointRect.maxY * scaleY,
                width: max(1, pointRect.width * scaleX),
                height: max(1, pointRect.height * scaleY)
            ).intersection(CGRect(x: 0, y: 0, width: width, height: height))

            guard !pixelRect.isNull, pixelRect.width >= 1, pixelRect.height >= 1 else { continue }

            switch item.kind {
            case .blur(let intensity):
                let ciInput = CIImage(cgImage: currentSnapshot)
                let clamped = ciInput.clampedToExtent()
                if let filter = CIFilter(name: "CIGaussianBlur") {
                    filter.setValue(clamped, forKey: kCIInputImageKey)
                    filter.setValue(max(4.0, intensity * max(scaleX, scaleY)), forKey: kCIInputRadiusKey)
                    if let output = filter.outputImage?.cropped(to: ciInput.extent),
                       let blurredCG = ciContext.createCGImage(output, from: pixelRect) {
                        ctx.saveGState()
                        ctx.clip(to: pixelRect)
                        ctx.draw(blurredCG, in: pixelRect)
                        ctx.restoreGState()
                    }
                }

            case .pixelate(let scale):
                let ciInput = CIImage(cgImage: currentSnapshot)
                let clamped = ciInput.clampedToExtent()
                if let filter = CIFilter(name: "CIPixellate") {
                    filter.setValue(clamped, forKey: kCIInputImageKey)
                    filter.setValue(max(6.0, scale * max(scaleX, scaleY)), forKey: kCIInputScaleKey)
                    filter.setValue(CIVector(x: pixelRect.midX, y: pixelRect.midY), forKey: kCIInputCenterKey)
                    if let output = filter.outputImage?.cropped(to: ciInput.extent),
                       let pixelatedCG = ciContext.createCGImage(output, from: pixelRect) {
                        ctx.saveGState()
                        ctx.clip(to: pixelRect)
                        ctx.draw(pixelatedCG, in: pixelRect)
                        ctx.restoreGState()
                    }
                }

            case .eraseObject:
                let fillColor = sampleBorderFillColor(from: currentSnapshot, around: pixelRect)
                ctx.saveGState()
                ctx.setFillColor(fillColor)
                ctx.fill(pixelRect)
                ctx.restoreGState()

            default:
                break
            }
        }

        return ctx.makeImage()
    }

    private static func renderAnnotationsOntoImage(
        baseImage: CGImage,
        annotations: [AnnotationItem],
        pointSize: CGSize,
        scaleX: CGFloat,
        scaleY: CGFloat
    ) -> CGImage? {
        let width = baseImage.width
        let height = baseImage.height
        let colorSpace = CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB()

        guard let ctx = CGContext(
            data: nil,
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: 0,
            space: colorSpace,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else {
            return nil
        }

        ctx.draw(baseImage, in: CGRect(x: 0, y: 0, width: width, height: height))

        // Flip context so coordinates match top-left SwiftUI point space
        ctx.saveGState()
        ctx.translateBy(x: 0, y: CGFloat(height))
        ctx.scaleBy(x: scaleX, y: -scaleY)

        // Spotlight dimming mask (drawn beneath vector annotations if any spotlights exist)
        let spotlights = annotations.filter {
            if case .spotlight = $0.kind { return true }
            return false
        }
        if !spotlights.isEmpty {
            ctx.saveGState()
            let fullRect = CGRect(origin: .zero, size: pointSize)
            ctx.addRect(fullRect)
            for spot in spotlights {
                ctx.addRect(spot.boundingRect)
            }
            ctx.setFillColor(CGColor(red: 0, green: 0, blue: 0, alpha: 0.56))
            ctx.fillPath(using: .evenOdd)

            for spot in spotlights {
                ctx.setStrokeColor(CGColor(red: 1, green: 1, blue: 1, alpha: 0.75))
                ctx.setLineWidth(1.5)
                ctx.stroke(spot.boundingRect)
            }
            ctx.restoreGState()
        }

        for item in annotations {
            drawAnnotation(item, into: ctx, baseImage: baseImage, pointSize: pointSize)
        }

        ctx.restoreGState()
        return ctx.makeImage()
    }

    private static func drawAnnotation(
        _ item: AnnotationItem,
        into ctx: CGContext,
        baseImage: CGImage,
        pointSize: CGSize
    ) {
        ctx.saveGState()
        defer { ctx.restoreGState() }

        switch item.kind {
        case .arrow:
            drawArrow(from: item.startPoint, to: item.endPoint, color: item.color.cgColor, width: item.strokeWidth, into: ctx)

        case .line:
            ctx.setStrokeColor(item.color.cgColor)
            ctx.setLineWidth(item.strokeWidth)
            ctx.setLineCap(.round)
            ctx.move(to: item.startPoint)
            ctx.addLine(to: item.endPoint)
            ctx.strokePath()

        case .rectangle:
            ctx.setStrokeColor(item.color.cgColor)
            ctx.setLineWidth(item.strokeWidth)
            ctx.stroke(item.boundingRect)

        case .ellipse:
            ctx.setStrokeColor(item.color.cgColor)
            ctx.setLineWidth(item.strokeWidth)
            ctx.strokeEllipse(in: item.boundingRect)

        case .freehand(let points):
            drawPath(points: points, color: item.color.cgColor, width: item.strokeWidth, alpha: 1.0, into: ctx)

        case .highlighter(let points):
            drawPath(points: points, color: item.color.cgColor, width: max(14, item.strokeWidth * 4.5), alpha: 0.38, into: ctx)

        case .text(let content, let fontSize, let hasPill):
            drawText(content, at: item.startPoint, fontSize: fontSize, color: item.color, hasPill: hasPill, into: ctx)

        case .stepNumber(let number):
            drawStepNumber(number, center: item.startPoint, color: item.color.cgColor, into: ctx)

        case .magnifier(let zoomFactor, let sourcePoint):
            drawMagnifier(
                targetRect: item.boundingRect,
                zoomFactor: zoomFactor,
                sourcePoint: sourcePoint,
                baseImage: baseImage,
                pointSize: pointSize,
                borderColor: item.color.cgColor,
                into: ctx
            )

        case .imageOverlay(let pngData):
            if let nsImage = NSImage(data: pngData),
               let overlayCG = nsImage.cgImage(forProposedRect: nil, context: nil, hints: nil) {
                let rect = item.boundingRect
                ctx.saveGState()
                ctx.translateBy(x: rect.minX, y: rect.maxY)
                ctx.scaleBy(x: 1, y: -1)
                ctx.draw(overlayCG, in: CGRect(origin: .zero, size: rect.size))
                ctx.restoreGState()
            }

        case .blur, .pixelate, .eraseObject, .spotlight:
            break
        }
    }

    private static func drawArrow(from start: CGPoint, to end: CGPoint, color: CGColor, width: CGFloat, into ctx: CGContext) {
        let dx = end.x - start.x
        let dy = end.y - start.y
        let length = hypot(dx, dy)
        guard length >= 1 else { return }

        let angle = atan2(dy, dx)
        let headLength = max(12, width * 3.8)
        let headAngle: CGFloat = .pi / 6.5

        let shaftEnd = CGPoint(
            x: end.x - cos(angle) * headLength * 0.65,
            y: end.y - sin(angle) * headLength * 0.65
        )

        ctx.setStrokeColor(color)
        ctx.setFillColor(color)
        ctx.setLineWidth(width)
        ctx.setLineCap(.round)
        ctx.move(to: start)
        ctx.addLine(to: shaftEnd)
        ctx.strokePath()

        let p1 = CGPoint(
            x: end.x - headLength * cos(angle - headAngle),
            y: end.y - headLength * sin(angle - headAngle)
        )
        let p2 = CGPoint(
            x: end.x - headLength * cos(angle + headAngle),
            y: end.y - headLength * sin(angle + headAngle)
        )

        ctx.move(to: end)
        ctx.addLine(to: p1)
        ctx.addLine(to: p2)
        ctx.closePath()
        ctx.fillPath()
    }

    private static func drawPath(points: [CGPoint], color: CGColor, width: CGFloat, alpha: CGFloat, into ctx: CGContext) {
        guard points.count >= 2 else { return }
        ctx.setAlpha(alpha)
        ctx.setStrokeColor(color)
        ctx.setLineWidth(width)
        ctx.setLineCap(.round)
        ctx.setLineJoin(.round)
        ctx.move(to: points[0])
        for pt in points.dropFirst() {
            ctx.addLine(to: pt)
        }
        ctx.strokePath()
    }

    private static func drawText(
        _ text: String,
        at origin: CGPoint,
        fontSize: CGFloat,
        color: RGBAColor,
        hasPill: Bool,
        into ctx: CGContext
    ) {
        guard !text.isEmpty else { return }
        let nsColor = NSColor(srgbRed: color.red, green: color.green, blue: color.blue, alpha: color.alpha)
        let attrs: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: fontSize, weight: .semibold),
            .foregroundColor: nsColor
        ]
        let attrStr = NSAttributedString(string: text, attributes: attrs)
        let textSize = attrStr.size()
        let box = CGRect(x: origin.x, y: origin.y, width: textSize.width + 14, height: textSize.height + 8)

        if hasPill {
            let path = CGPath(roundedRect: box, cornerWidth: 6, cornerHeight: 6, transform: nil)
            ctx.setFillColor(CGColor(red: 0.08, green: 0.09, blue: 0.12, alpha: 0.82))
            ctx.addPath(path)
            ctx.fillPath()
        }

        let graphicsCtx = NSGraphicsContext(cgContext: ctx, flipped: true)
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = graphicsCtx
        attrStr.draw(at: CGPoint(x: box.minX + 7, y: box.minY + 4))
        NSGraphicsContext.restoreGraphicsState()
    }

    private static func drawStepNumber(_ number: Int, center: CGPoint, color: CGColor, into ctx: CGContext) {
        let radius: CGFloat = 15
        let circleRect = CGRect(x: center.x - radius, y: center.y - radius, width: radius * 2, height: radius * 2)

        ctx.setFillColor(color)
        ctx.fillEllipse(in: circleRect)
        ctx.setStrokeColor(CGColor(red: 1, green: 1, blue: 1, alpha: 0.95))
        ctx.setLineWidth(2)
        ctx.strokeEllipse(in: circleRect)

        let text = "\(number)"
        let attrs: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: 15, weight: .bold),
            .foregroundColor: NSColor.white
        ]
        let size = text.size(withAttributes: attrs)
        let graphicsCtx = NSGraphicsContext(cgContext: ctx, flipped: true)
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = graphicsCtx
        text.draw(
            at: CGPoint(x: center.x - size.width / 2, y: center.y - size.height / 2),
            withAttributes: attrs
        )
        NSGraphicsContext.restoreGraphicsState()
    }

    private static func drawMagnifier(
        targetRect: CGRect,
        zoomFactor: Double,
        sourcePoint: CGPoint,
        baseImage: CGImage,
        pointSize: CGSize,
        borderColor: CGColor,
        into ctx: CGContext
    ) {
        let diameter = max(44, min(targetRect.width, targetRect.height))
        let lensRect = CGRect(
            x: targetRect.midX - diameter / 2,
            y: targetRect.midY - diameter / 2,
            width: diameter,
            height: diameter
        )
        let scaleX = CGFloat(baseImage.width) / max(1, pointSize.width)
        let scaleY = CGFloat(baseImage.height) / max(1, pointSize.height)

        let samplePointSize = CGSize(width: diameter / zoomFactor, height: diameter / zoomFactor)
        let cropPixelRect = CGRect(
            x: (sourcePoint.x - samplePointSize.width / 2) * scaleX,
            y: (sourcePoint.y - samplePointSize.height / 2) * scaleY,
            width: samplePointSize.width * scaleX,
            height: samplePointSize.height * scaleY
        )

        if let cropped = baseImage.cropping(to: cropPixelRect) {
            ctx.saveGState()
            ctx.addEllipse(in: lensRect)
            ctx.clip()
            ctx.translateBy(x: lensRect.minX, y: lensRect.maxY)
            ctx.scaleBy(x: 1, y: -1)
            ctx.draw(cropped, in: CGRect(origin: .zero, size: lensRect.size))
            ctx.restoreGState()
        }

        ctx.setStrokeColor(borderColor)
        ctx.setLineWidth(3)
        ctx.strokeEllipse(in: lensRect)
    }

    private static func renderWithBackground(
        foreground: CGImage,
        style: BackgroundStyle,
        scale: CGFloat
    ) -> CGImage? {
        let padPx = style.padding * scale
        let totalW = foreground.width + Int((padPx * 2).rounded())
        let totalH = foreground.height + Int((padPx * 2).rounded())
        let colorSpace = CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB()

        guard let ctx = CGContext(
            data: nil,
            width: totalW,
            height: totalH,
            bitsPerComponent: 8,
            bytesPerRow: 0,
            space: colorSpace,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else {
            return nil
        }

        let colors = style.resolvedColors
        let cgColors = [colors.start.cgColor, colors.end.cgColor] as CFArray
        if let gradient = CGGradient(colorsSpace: colorSpace, colors: cgColors, locations: [0, 1]) {
            let rad = style.angleDegrees * .pi / 180.0
            let dx = cos(rad) * CGFloat(totalW) * 0.5
            let dy = sin(rad) * CGFloat(totalH) * 0.5
            let center = CGPoint(x: CGFloat(totalW) / 2, y: CGFloat(totalH) / 2)
            ctx.drawLinearGradient(
                gradient,
                start: CGPoint(x: center.x - dx, y: center.y - dy),
                end: CGPoint(x: center.x + dx, y: center.y + dy),
                options: [.drawsBeforeStartLocation, .drawsAfterEndLocation]
            )
        }

        let fgRect = CGRect(
            x: padPx,
            y: padPx,
            width: CGFloat(foreground.width),
            height: CGFloat(foreground.height)
        )
        let cornerPx = style.cornerRadius * scale
        let roundedPath = CGPath(roundedRect: fgRect, cornerWidth: cornerPx, cornerHeight: cornerPx, transform: nil)

        if style.shadowOpacity > 0 && style.shadowRadius > 0 {
            ctx.saveGState()
            ctx.setShadow(
                offset: CGSize(width: 0, height: -6 * scale),
                blur: style.shadowRadius * scale,
                color: CGColor(red: 0, green: 0, blue: 0, alpha: style.shadowOpacity)
            )
            ctx.addPath(roundedPath)
            ctx.setFillColor(CGColor(red: 0, green: 0, blue: 0, alpha: 1))
            ctx.fillPath()
            ctx.restoreGState()
        }

        ctx.saveGState()
        ctx.addPath(roundedPath)
        ctx.clip()
        ctx.draw(foreground, in: fgRect)
        ctx.restoreGState()

        return ctx.makeImage()
    }

    private static func sampleBorderFillColor(from image: CGImage, around pixelRect: CGRect) -> CGColor {
        let width = image.width
        let height = image.height
        let colorSpace = CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB()
        var pixel = [UInt8](repeating: 0, count: 4)

        guard let probeCtx = CGContext(
            data: &pixel,
            width: 1,
            height: 1,
            bitsPerComponent: 8,
            bytesPerRow: 4,
            space: colorSpace,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else {
            return CGColor(red: 0.95, green: 0.95, blue: 0.95, alpha: 1)
        }

        let sampleX = max(0, min(width - 1, Int(pixelRect.minX) - 2))
        let sampleY = max(0, min(height - 1, Int(pixelRect.midY)))
        let sampleCropRect = CGRect(x: sampleX, y: height - 1 - sampleY, width: 1, height: 1)
        if let onePx = image.cropping(to: sampleCropRect) {
            probeCtx.draw(onePx, in: CGRect(x: 0, y: 0, width: 1, height: 1))
            return CGColor(
                red: CGFloat(pixel[0]) / 255.0,
                green: CGFloat(pixel[1]) / 255.0,
                blue: CGFloat(pixel[2]) / 255.0,
                alpha: 1.0
            )
        }
        return CGColor(red: 0.95, green: 0.95, blue: 0.95, alpha: 1)
    }

    static func cropImage(_ image: CGImage, rectInPoints: CGRect, pointSize: CGSize) -> CGImage? {
        let scaleX = CGFloat(image.width) / max(1, pointSize.width)
        let scaleY = CGFloat(image.height) / max(1, pointSize.height)
        let pixelRect = CGRect(
            x: (rectInPoints.minX * scaleX).rounded(),
            y: (rectInPoints.minY * scaleY).rounded(),
            width: max(2, (rectInPoints.width * scaleX).rounded()),
            height: max(2, (rectInPoints.height * scaleY).rounded())
        ).intersection(CGRect(x: 0, y: 0, width: image.width, height: image.height))

        guard !pixelRect.isNull else { return nil }
        return image.cropping(to: pixelRect)
    }

    static func resizeImage(_ image: CGImage, targetPixelSize: CGSize) -> CGImage? {
        let w = max(1, Int(targetPixelSize.width.rounded()))
        let h = max(1, Int(targetPixelSize.height.rounded()))
        let colorSpace = CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB()

        guard let ctx = CGContext(
            data: nil,
            width: w,
            height: h,
            bitsPerComponent: 8,
            bytesPerRow: 0,
            space: colorSpace,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else {
            return nil
        }
        ctx.interpolationQuality = .high
        ctx.draw(image, in: CGRect(x: 0, y: 0, width: w, height: h))
        return ctx.makeImage()
    }

    static func expandCanvas(
        _ image: CGImage,
        topPx: Int,
        rightPx: Int,
        bottomPx: Int,
        leftPx: Int,
        fillColor: CGColor
    ) -> CGImage? {
        let newW = image.width + max(0, leftPx) + max(0, rightPx)
        let newH = image.height + max(0, topPx) + max(0, bottomPx)
        guard newW > 0, newH > 0 else { return nil }
        let colorSpace = CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB()

        guard let ctx = CGContext(
            data: nil,
            width: newW,
            height: newH,
            bitsPerComponent: 8,
            bytesPerRow: 0,
            space: colorSpace,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else {
            return nil
        }
        ctx.setFillColor(fillColor)
        ctx.fill(CGRect(x: 0, y: 0, width: newW, height: newH))
        ctx.draw(image, in: CGRect(x: max(0, leftPx), y: max(0, bottomPx), width: image.width, height: image.height))
        return ctx.makeImage()
    }

    /// Encodes PNG or JPEG with ALL metadata dictionaries stripped (EXIF, TIFF, IPTC, GPS, PNG text, XMP).
    static func encodeMetadataStripped(
        _ image: CGImage,
        format: ExportImageFormat,
        jpegQuality: Double = 0.90
    ) -> Data? {
        let data = NSMutableData()
        let utType: CFString = format == .png
            ? (UTType.png.identifier as CFString)
            : (UTType.jpeg.identifier as CFString)

        guard let destination = CGImageDestinationCreateWithData(data, utType, 1, nil) else {
            return nil
        }

        // Re-render into clean sRGB CGImage so embedded metadata tags don't leak
        let cleanImage = stripImageMetadataProperties(image, opaque: format == .jpeg) ?? image

        var options: [CFString: Any] = [
            kCGImageDestinationEmbedThumbnail: false
        ]
        if format == .jpeg {
            options[kCGImageDestinationLossyCompressionQuality] = min(1.0, max(0.1, jpegQuality))
        }

        CGImageDestinationAddImage(destination, cleanImage, options as CFDictionary)
        guard CGImageDestinationFinalize(destination) else {
            return nil
        }
        return data as Data
    }

    private static func stripImageMetadataProperties(_ image: CGImage, opaque: Bool) -> CGImage? {
        let colorSpace = CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB()
        let bitmapInfo: UInt32 = opaque
            ? CGImageAlphaInfo.noneSkipLast.rawValue
            : CGImageAlphaInfo.premultipliedLast.rawValue
        guard let ctx = CGContext(
            data: nil,
            width: image.width,
            height: image.height,
            bitsPerComponent: 8,
            bytesPerRow: 0,
            space: colorSpace,
            bitmapInfo: bitmapInfo
        ) else {
            return nil
        }
        if opaque {
            ctx.setFillColor(CGColor(red: 1, green: 1, blue: 1, alpha: 1))
            ctx.fill(CGRect(x: 0, y: 0, width: image.width, height: image.height))
        }
        ctx.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
        return ctx.makeImage()
    }
}
