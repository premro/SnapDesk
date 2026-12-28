import CoreGraphics
import Foundation

struct StitchingStepResult: Sendable {
    let stitchedImage: CGImage
    let detectedScrollDeltaPx: Int
}

enum ImageStitchingEngine {

    /// Stitches an ordered sequence of captured frames (scrolled downward) into one tall image.
    static func stitchFrames(_ frames: [CGImage]) -> CGImage? {
        guard var accumulated = frames.first else { return nil }
        var previousFrame = accumulated

        for nextFrame in frames.dropFirst() {
            if let step = appendFrame(nextFrame, previousFrame: previousFrame, accumulatedImage: accumulated) {
                accumulated = step.stitchedImage
                previousFrame = nextFrame
            }
        }
        return accumulated
    }

    /// Compares `nextFrame` against `previousFrame` to detect downward scroll delta `dy`
    /// and appends the newly revealed bottom slice to `accumulatedImage`.
    static func appendFrame(
        _ nextFrame: CGImage,
        previousFrame: CGImage,
        accumulatedImage: CGImage
    ) -> StitchingStepResult? {
        guard nextFrame.width == previousFrame.width,
              nextFrame.height == previousFrame.height,
              nextFrame.width >= 32,
              nextFrame.height >= 48 else {
            return nil
        }

        guard let prevBytes = rgbaBytes(from: previousFrame),
              let nextBytes = rgbaBytes(from: nextFrame) else {
            return nil
        }

        let width = previousFrame.width
        let height = previousFrame.height

        // Ignore outer 10% top/bottom (sticky toolbars) and rightmost 20px (scrollbar)
        let topIgnore = max(4, Int(Double(height) * 0.10))
        let bottomIgnore = max(4, Int(Double(height) * 0.10))
        let sampleXStart = max(0, Int(Double(width) * 0.06))
        let sampleXEnd = max(sampleXStart + 8, width - max(16, Int(Double(width) * 0.06)))

        // Check if frame is practically identical (no scroll happened)
        let zeroDeltaMAD = meanAbsoluteDifference(
            prevBytes: prevBytes,
            nextBytes: nextBytes,
            width: width,
            height: height,
            dy: 0,
            topIgnore: topIgnore,
            bottomIgnore: bottomIgnore,
            xStart: sampleXStart,
            xEnd: sampleXEnd
        )
        if zeroDeltaMAD < 1.5 {
            return nil
        }

        let minDy = 6
        let maxDy = max(minDy + 1, height - topIgnore - bottomIgnore - 16)

        var bestDy = 0
        var bestMAD = Double.greatestFiniteMagnitude

        // Coarse search at 4px stride
        for dy in stride(from: minDy, through: maxDy, by: 4) {
            let mad = meanAbsoluteDifference(
                prevBytes: prevBytes,
                nextBytes: nextBytes,
                width: width,
                height: height,
                dy: dy,
                topIgnore: topIgnore,
                bottomIgnore: bottomIgnore,
                xStart: sampleXStart,
                xEnd: sampleXEnd
            )
            if mad < bestMAD {
                bestMAD = mad
                bestDy = dy
            }
        }

        // Fine search around coarse best
        let fineStart = max(minDy, bestDy - 4)
        let fineEnd = min(maxDy, bestDy + 4)
        for dy in fineStart...fineEnd {
            let mad = meanAbsoluteDifference(
                prevBytes: prevBytes,
                nextBytes: nextBytes,
                width: width,
                height: height,
                dy: dy,
                topIgnore: topIgnore,
                bottomIgnore: bottomIgnore,
                xStart: sampleXStart,
                xEnd: sampleXEnd
            )
            if mad < bestMAD {
                bestMAD = mad
                bestDy = dy
            }
        }

        // Require confident overlap match
        guard bestDy >= minDy, bestMAD <= 14.0 else {
            return nil
        }

        guard let combined = appendBottomSlice(
            accumulated: accumulatedImage,
            nextFrame: nextFrame,
            deltaY: bestDy,
            bottomIgnore: bottomIgnore
        ) else {
            return nil
        }

        return StitchingStepResult(stitchedImage: combined, detectedScrollDeltaPx: bestDy)
    }

    private static func meanAbsoluteDifference(
        prevBytes: [UInt8],
        nextBytes: [UInt8],
        width: Int,
        height: Int,
        dy: Int,
        topIgnore: Int,
        bottomIgnore: Int,
        xStart: Int,
        xEnd: Int
    ) -> Double {
        let prevRowStart = topIgnore + dy
        let prevRowEnd = height - bottomIgnore
        let overlapRows = prevRowEnd - prevRowStart
        guard overlapRows >= 12 else { return Double.greatestFiniteMagnitude }

        let rowStride = width * 4
        let rowStep = max(1, overlapRows / 24)
        let colStep = max(1, (xEnd - xStart) / 48)

        var totalDiff = 0
        var samples = 0

        var py = prevRowStart
        while py < prevRowEnd {
            let ny = py - dy
            let pBase = py * rowStride
            let nBase = ny * rowStride

            var x = xStart
            while x < xEnd {
                let pIdx = pBase + x * 4
                let nIdx = nBase + x * 4
                let dr = abs(Int(prevBytes[pIdx]) - Int(nextBytes[nIdx]))
                let dg = abs(Int(prevBytes[pIdx + 1]) - Int(nextBytes[nIdx + 1]))
                let db = abs(Int(prevBytes[pIdx + 2]) - Int(nextBytes[nIdx + 2]))
                totalDiff += (dr + dg + db)
                samples += 3
                x += colStep
            }
            py += rowStep
        }

        guard samples > 0 else { return Double.greatestFiniteMagnitude }
        return Double(totalDiff) / Double(samples)
    }

    private static func appendBottomSlice(
        accumulated: CGImage,
        nextFrame: CGImage,
        deltaY: Int,
        bottomIgnore: Int
    ) -> CGImage? {
        let width = accumulated.width
        let newHeight = accumulated.height + deltaY
        let colorSpace = CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB()

        guard let ctx = CGContext(
            data: nil,
            width: width,
            height: newHeight,
            bitsPerComponent: 8,
            bytesPerRow: 0,
            space: colorSpace,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else {
            return nil
        }

        // Draw existing accumulated content at top of tall canvas (CoreGraphics origin is bottom-left)
        ctx.draw(accumulated, in: CGRect(x: 0, y: deltaY, width: width, height: accumulated.height))

        // Extract the newly revealed slice just above bottomIgnore (plus the bottomIgnore strip at the very bottom)
        let sliceHeight = deltaY + bottomIgnore
        let sliceStartYInTopOrigin = max(0, nextFrame.height - sliceHeight)
        let cropRect = CGRect(x: 0, y: sliceStartYInTopOrigin, width: width, height: sliceHeight)
        guard let bottomSlice = nextFrame.cropping(to: cropRect) else {
            return nil
        }

        ctx.draw(bottomSlice, in: CGRect(x: 0, y: 0, width: width, height: sliceHeight))
        return ctx.makeImage()
    }

    private static func rgbaBytes(from image: CGImage) -> [UInt8]? {
        let width = image.width
        let height = image.height
        var bytes = [UInt8](repeating: 0, count: width * height * 4)
        let colorSpace = CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB()
        guard let ctx = CGContext(
            data: &bytes,
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: width * 4,
            space: colorSpace,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else {
            return nil
        }
        ctx.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
        return bytes
    }
}
