import CoreGraphics
import Foundation
import Testing
@testable import SnapDesk

struct ScrollingPhase4Tests {

    private func makeTallDocumentImage(width: Int = 240, height: Int = 600) -> CGImage {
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
        ctx.setFillColor(CGColor(red: 0.96, green: 0.97, blue: 0.99, alpha: 1))
        ctx.fill(CGRect(x: 0, y: 0, width: width, height: height))

        // Distinct non-repeating horizontal bands every 28px (CGContext origin bottom-left)
        for index in 0..<20 {
            let y = index * 28 + 10
            let r = CGFloat((index * 37) % 200 + 30) / 255.0
            let g = CGFloat((index * 73) % 200 + 30) / 255.0
            let b = CGFloat((index * 113) % 200 + 30) / 255.0
            ctx.setFillColor(CGColor(red: r, green: g, blue: b, alpha: 1))
            let barW = 80 + (index * 13) % 120
            ctx.fill(CGRect(x: 24, y: y, width: barW, height: 14))
        }
        return ctx.makeImage()!
    }

    @Test func imageStitchingEngineStitchesOverlappingFramesAndSkipsStationary() throws {
        let tallDoc = makeTallDocumentImage(width: 240, height: 600)
        // CGImage.cropping uses top-left origin
        let frame1 = try #require(tallDoc.cropping(to: CGRect(x: 0, y: 0, width: 240, height: 240)))
        let stationary = try #require(tallDoc.cropping(to: CGRect(x: 0, y: 0, width: 240, height: 240)))
        let frame2 = try #require(tallDoc.cropping(to: CGRect(x: 0, y: 80, width: 240, height: 240)))
        let frame3 = try #require(tallDoc.cropping(to: CGRect(x: 0, y: 170, width: 240, height: 240)))

        // Stationary frame returns nil
        #expect(ImageStitchingEngine.appendFrame(stationary, previousFrame: frame1, accumulatedImage: frame1) == nil)

        let stitched = try #require(ImageStitchingEngine.stitchFrames([frame1, stationary, frame2, frame3]))
        // Expected height: 240 + 80 + 90 = 410 (allow +/- 2px)
        #expect(abs(stitched.height - 410) <= 2)
        #expect(stitched.width == 240)
    }

    @Test func imageStitchingEngineRejectsMismatchedFrameSizes() throws {
        let tallDoc = makeTallDocumentImage(width: 240, height: 300)
        let f1 = try #require(tallDoc.cropping(to: CGRect(x: 0, y: 0, width: 240, height: 200)))
        let f2 = try #require(tallDoc.cropping(to: CGRect(x: 0, y: 0, width: 200, height: 200)))
        #expect(ImageStitchingEngine.appendFrame(f2, previousFrame: f1, accumulatedImage: f1) == nil)
    }
}
