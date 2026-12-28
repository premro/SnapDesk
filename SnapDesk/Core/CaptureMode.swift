import Foundation
import CoreGraphics

enum CaptureMode: Equatable, Hashable, Sendable {
    case area
    case window
    case fullScreen
    case repeatLastArea
    case delayed(seconds: Int)
    case scrolling

    var displayTitle: String {
        switch self {
        case .area:
            return "Capture Area"
        case .window:
            return "Capture Window"
        case .fullScreen:
            return "Capture Full Screen"
        case .repeatLastArea:
            return "Repeat Last Area"
        case .delayed(let seconds):
            return "Delayed Capture (\(seconds)s)"
        case .scrolling:
            return "Scrolling Capture"
        }
    }
}

enum ExportImageFormat: String, CaseIterable, Codable, Identifiable, Sendable {
    case png = "PNG"
    case jpeg = "JPEG"

    var id: String { rawValue }

    var fileExtension: String {
        switch self {
        case .png:
            return "png"
        case .jpeg:
            return "jpg"
        }
    }
}

struct CaptureResult: @unchecked Sendable {
    let id: UUID
    let cgImage: CGImage
    let backingScaleFactor: CGFloat
    let mode: CaptureMode
    let capturedAt: Date
    let sourceRect: CGRect?

    init(
        id: UUID = UUID(),
        cgImage: CGImage,
        backingScaleFactor: CGFloat = 2.0,
        mode: CaptureMode,
        capturedAt: Date = Date(),
        sourceRect: CGRect? = nil
    ) {
        self.id = id
        self.cgImage = cgImage
        self.backingScaleFactor = max(1.0, backingScaleFactor)
        self.mode = mode
        self.capturedAt = capturedAt
        self.sourceRect = sourceRect
    }

    var pixelSize: CGSize {
        CGSize(width: cgImage.width, height: cgImage.height)
    }

    var pointSize: CGSize {
        CGSize(
            width: CGFloat(cgImage.width) / backingScaleFactor,
            height: CGFloat(cgImage.height) / backingScaleFactor
        )
    }
}
