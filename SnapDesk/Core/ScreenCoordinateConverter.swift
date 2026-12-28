import Foundation
import CoreGraphics

/// Converts rectangles between AppKit global coordinates (origin bottom-left of primary screen, Y up)
/// and Quartz / ScreenCaptureKit display coordinates (origin top-left of primary screen, Y down).
enum ScreenCoordinateConverter {

    /// Converts an AppKit global rectangle to Quartz global coordinates given the primary screen height.
    static func appKitGlobalToQuartzGlobal(_ appKitRect: CGRect, primaryScreenHeight: CGFloat) -> CGRect {
        let quartzY = primaryScreenHeight - appKitRect.maxY
        return CGRect(
            x: appKitRect.origin.x,
            y: quartzY,
            width: appKitRect.width,
            height: appKitRect.height
        )
    }

    /// Converts a Quartz global rectangle to AppKit global coordinates given the primary screen height.
    static func quartzGlobalToAppKitGlobal(_ quartzRect: CGRect, primaryScreenHeight: CGFloat) -> CGRect {
        let appKitY = primaryScreenHeight - quartzRect.maxY
        return CGRect(
            x: quartzRect.origin.x,
            y: appKitY,
            width: quartzRect.width,
            height: quartzRect.height
        )
    }

    /// Given a global Quartz rectangle and a display's global Quartz frame, returns the local
    /// `sourceRect` clamped to the display bounds (in display-local top-left coordinates).
    static func displayLocalSourceRect(
        quartzGlobalRect: CGRect,
        displayQuartzFrame: CGRect
    ) -> CGRect? {
        let intersection = quartzGlobalRect.intersection(displayQuartzFrame)
        guard !intersection.isNull, intersection.width >= 1, intersection.height >= 1 else {
            return nil
        }
        return CGRect(
            x: intersection.origin.x - displayQuartzFrame.origin.x,
            y: intersection.origin.y - displayQuartzFrame.origin.y,
            width: intersection.width,
            height: intersection.height
        )
    }

    /// Normalizes a drag selection between two points so width and height are non-negative.
    static func normalizedRect(from start: CGPoint, to end: CGPoint) -> CGRect {
        CGRect(
            x: min(start.x, end.x),
            y: min(start.y, end.y),
            width: abs(end.x - start.x),
            height: abs(end.y - start.y)
        )
    }
}
