import CoreGraphics
import Foundation
import SwiftUI

enum EditorTool: String, CaseIterable, Identifiable, Sendable {
    case select
    case arrow
    case line
    case rectangle
    case ellipse
    case freehand
    case highlighter
    case text
    case stepNumber
    case blur
    case pixelate
    case eraseObject
    case spotlight
    case magnifier
    case ruler
    case eyedropper
    case crop

    var id: String { rawValue }

    var title: String {
        switch self {
        case .select: return "Select"
        case .arrow: return "Arrow"
        case .line: return "Line"
        case .rectangle: return "Rectangle"
        case .ellipse: return "Ellipse"
        case .freehand: return "Freehand"
        case .highlighter: return "Highlighter"
        case .text: return "Text"
        case .stepNumber: return "Step Number"
        case .blur: return "Blur"
        case .pixelate: return "Pixelate"
        case .eraseObject: return "Erase"
        case .spotlight: return "Spotlight"
        case .magnifier: return "Magnifier"
        case .ruler: return "Pixel Ruler"
        case .eyedropper: return "Color Picker"
        case .crop: return "Crop"
        }
    }

    var systemImage: String {
        switch self {
        case .select: return "cursorarrow"
        case .arrow: return "arrow.up.right"
        case .line: return "line.diagonal"
        case .rectangle: return "rectangle"
        case .ellipse: return "circle"
        case .freehand: return "scribble.variable"
        case .highlighter: return "highlighter"
        case .text: return "textformat"
        case .stepNumber: return "1.circle.fill"
        case .blur: return "drop.halffull"
        case .pixelate: return "square.grid.3x3"
        case .eraseObject: return "eraser.fill"
        case .spotlight: return "light.max"
        case .magnifier: return "magnifyingglass.circle"
        case .ruler: return "ruler"
        case .eyedropper: return "eyedropper"
        case .crop: return "crop"
        }
    }
}

struct RGBAColor: Codable, Equatable, Hashable, Sendable {
    var red: Double
    var green: Double
    var blue: Double
    var alpha: Double

    static let red = RGBAColor(red: 0.95, green: 0.24, blue: 0.24, alpha: 1.0)
    static let orange = RGBAColor(red: 0.98, green: 0.56, blue: 0.14, alpha: 1.0)
    static let yellow = RGBAColor(red: 0.99, green: 0.86, blue: 0.20, alpha: 1.0)
    static let green = RGBAColor(red: 0.18, green: 0.78, blue: 0.42, alpha: 1.0)
    static let cyan = RGBAColor(red: 0.16, green: 0.74, blue: 0.96, alpha: 1.0)
    static let blue = RGBAColor(red: 0.22, green: 0.46, blue: 0.98, alpha: 1.0)
    static let white = RGBAColor(red: 1.0, green: 1.0, blue: 1.0, alpha: 1.0)
    static let black = RGBAColor(red: 0.08, green: 0.09, blue: 0.11, alpha: 1.0)

    var cgColor: CGColor {
        CGColor(red: red, green: green, blue: blue, alpha: alpha)
    }

    var swiftUIColor: Color {
        Color(.sRGB, red: red, green: green, blue: blue, opacity: alpha)
    }

    static let palette: [RGBAColor] = [.red, .orange, .yellow, .green, .cyan, .blue, .white, .black]
}

enum GradientPreset: String, CaseIterable, Codable, Identifiable, Sendable {
    case ocean = "Ocean"
    case sunset = "Sunset"
    case aurora = "Aurora"
    case lavender = "Lavender"
    case graphite = "Graphite"
    case custom = "Custom"

    var id: String { rawValue }

    var colors: (start: RGBAColor, end: RGBAColor) {
        switch self {
        case .ocean:
            return (RGBAColor(red: 0.07, green: 0.25, blue: 0.55, alpha: 1), RGBAColor(red: 0.06, green: 0.68, blue: 0.76, alpha: 1))
        case .sunset:
            return (RGBAColor(red: 0.88, green: 0.28, blue: 0.34, alpha: 1), RGBAColor(red: 0.96, green: 0.64, blue: 0.24, alpha: 1))
        case .aurora:
            return (RGBAColor(red: 0.12, green: 0.48, blue: 0.44, alpha: 1), RGBAColor(red: 0.28, green: 0.24, blue: 0.68, alpha: 1))
        case .lavender:
            return (RGBAColor(red: 0.44, green: 0.34, blue: 0.86, alpha: 1), RGBAColor(red: 0.84, green: 0.44, blue: 0.78, alpha: 1))
        case .graphite:
            return (RGBAColor(red: 0.14, green: 0.16, blue: 0.20, alpha: 1), RGBAColor(red: 0.29, green: 0.32, blue: 0.38, alpha: 1))
        case .custom:
            return (RGBAColor(red: 0.18, green: 0.26, blue: 0.48, alpha: 1), RGBAColor(red: 0.16, green: 0.56, blue: 0.68, alpha: 1))
        }
    }
}

struct BackgroundStyle: Codable, Equatable, Sendable {
    var isEnabled: Bool = false
    var preset: GradientPreset = .ocean
    var customStartColor: RGBAColor = GradientPreset.custom.colors.start
    var customEndColor: RGBAColor = GradientPreset.custom.colors.end
    var angleDegrees: Double = 135
    var padding: CGFloat = 44
    var cornerRadius: CGFloat = 14
    var shadowRadius: CGFloat = 22
    var shadowOpacity: Double = 0.32

    var resolvedColors: (start: RGBAColor, end: RGBAColor) {
        preset == .custom ? (customStartColor, customEndColor) : preset.colors
    }
}

enum AnnotationKind: Codable, Equatable, Sendable {
    case arrow
    case line
    case rectangle
    case ellipse
    case freehand(points: [CGPoint])
    case highlighter(points: [CGPoint])
    case text(content: String, fontSize: CGFloat, hasPillBackground: Bool)
    case stepNumber(number: Int)
    case blur(intensity: Double)
    case pixelate(scale: Double)
    case eraseObject
    case spotlight
    case magnifier(zoomFactor: Double, sourcePoint: CGPoint)
    case imageOverlay(pngData: Data)
}

struct AnnotationItem: Identifiable, Codable, Equatable, Sendable {
    let id: UUID
    var kind: AnnotationKind
    var startPoint: CGPoint
    var endPoint: CGPoint
    var color: RGBAColor
    var strokeWidth: CGFloat

    init(
        id: UUID = UUID(),
        kind: AnnotationKind,
        startPoint: CGPoint,
        endPoint: CGPoint,
        color: RGBAColor = .red,
        strokeWidth: CGFloat = 3.0
    ) {
        self.id = id
        self.kind = kind
        self.startPoint = startPoint
        self.endPoint = endPoint
        self.color = color
        self.strokeWidth = strokeWidth
    }

    var boundingRect: CGRect {
        switch kind {
        case .freehand(let points), .highlighter(let points):
            guard let first = points.first else {
                return CGRect(origin: startPoint, size: .zero)
            }
            var minX = first.x
            var minY = first.y
            var maxX = first.x
            var maxY = first.y
            for p in points {
                minX = min(minX, p.x)
                minY = min(minY, p.y)
                maxX = max(maxX, p.x)
                maxY = max(maxY, p.y)
            }
            return CGRect(x: minX, y: minY, width: max(1, maxX - minX), height: max(1, maxY - minY))
        case .stepNumber:
            let radius: CGFloat = 15
            return CGRect(x: startPoint.x - radius, y: startPoint.y - radius, width: radius * 2, height: radius * 2)
        case .text(let content, let fontSize, _):
            let approxWidth = max(60, CGFloat(content.count) * fontSize * 0.62 + 16)
            let approxHeight = fontSize * 1.45 + 10
            return CGRect(x: startPoint.x, y: startPoint.y, width: approxWidth, height: approxHeight)
        default:
            return ScreenCoordinateConverter.normalizedRect(from: startPoint, to: endPoint)
        }
    }

    mutating func translate(by delta: CGSize) {
        startPoint.x += delta.width
        startPoint.y += delta.height
        endPoint.x += delta.width
        endPoint.y += delta.height

        switch kind {
        case .freehand(var points):
            points = points.map { CGPoint(x: $0.x + delta.width, y: $0.y + delta.height) }
            kind = .freehand(points: points)
        case .highlighter(var points):
            points = points.map { CGPoint(x: $0.x + delta.width, y: $0.y + delta.height) }
            kind = .highlighter(points: points)
        case .magnifier(let zoom, var source):
            source.x += delta.width
            source.y += delta.height
            kind = .magnifier(zoomFactor: zoom, sourcePoint: source)
        default:
            break
        }
    }
}

struct EditorDocumentState: @unchecked Sendable {
    var workingImage: CGImage
    var pointSize: CGSize
    var backingScaleFactor: CGFloat
    var annotations: [AnnotationItem]
    var backgroundStyle: BackgroundStyle
    var nextStepNumber: Int
}
