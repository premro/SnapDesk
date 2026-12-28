import SwiftUI

struct PixelRulerOverlay: View {
    let measurement: PixelMeasurement

    var body: some View {
        let start = measurement.startPoint
        let end = measurement.endPoint
        let mid = CGPoint(x: (start.x + end.x) / 2, y: (start.y + end.y) / 2)

        ZStack(alignment: .topLeading) {
            Path { path in
                // Cross guides
                path.move(to: CGPoint(x: start.x, y: end.y))
                path.addLine(to: start)
                path.move(to: CGPoint(x: start.x, y: end.y))
                path.addLine(to: end)
            }
            .stroke(Color.yellow.opacity(0.55), style: StrokeStyle(lineWidth: 1, dash: [4, 3]))

            Path { path in
                path.move(to: start)
                path.addLine(to: end)
            }
            .stroke(Color.cyan, lineWidth: 2)

            Circle()
                .fill(Color.cyan)
                .frame(width: 7, height: 7)
                .position(start)

            Circle()
                .fill(Color.cyan)
                .frame(width: 7, height: 7)
                .position(end)

            VStack(spacing: 1) {
                Text("\(measurement.distancePx) px (\(Int(measurement.distancePt.rounded())) pt)")
                    .font(.caption2.monospacedDigit().weight(.semibold))
                Text("W \(measurement.dxPx) × H \(measurement.dyPx) px · \(String(format: "%.1f°", measurement.angleDegrees))")
                    .font(.system(size: 10, design: .monospaced))
                    .foregroundStyle(.white.opacity(0.85))
            }
            .foregroundStyle(.white)
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background(.black.opacity(0.84), in: RoundedRectangle(cornerRadius: 6, style: .continuous))
            .position(x: max(70, mid.x), y: max(24, mid.y - 24))
        }
        .allowsHitTesting(false)
    }
}

struct CanvasPixelRulerBars: View {
    let widthPt: CGFloat
    let heightPt: CGFloat
    let zoomScale: CGFloat
    let scaleFactor: CGFloat

    var body: some View {
        let stepPt: CGFloat = 50
        let totalW = widthPt * zoomScale
        let totalH = heightPt * zoomScale

        ZStack(alignment: .topLeading) {
            // Top horizontal ruler bar
            Canvas { ctx, size in
                ctx.fill(Path(CGRect(origin: .zero, size: size)), with: .color(.black.opacity(0.65)))
                var x: CGFloat = 0
                while x <= widthPt {
                    let screenX = x * zoomScale
                    let isMajor = Int(x) % 100 == 0
                    let tickH: CGFloat = isMajor ? 10 : 5
                    var p = Path()
                    p.move(to: CGPoint(x: screenX, y: size.height))
                    p.addLine(to: CGPoint(x: screenX, y: size.height - tickH))
                    ctx.stroke(p, with: .color(.white.opacity(0.7)), lineWidth: 1)
                    if isMajor {
                        let pxVal = Int((x * scaleFactor).rounded())
                        ctx.draw(
                            Text("\(pxVal)").font(.system(size: 9, design: .monospaced)).foregroundColor(.white.opacity(0.85)),
                            at: CGPoint(x: screenX + 14, y: 7)
                        )
                    }
                    x += stepPt
                }
            }
            .frame(width: totalW, height: 18)

            // Left vertical ruler bar
            Canvas { ctx, size in
                ctx.fill(Path(CGRect(origin: .zero, size: size)), with: .color(.black.opacity(0.65)))
                var y: CGFloat = 0
                while y <= heightPt {
                    let screenY = y * zoomScale
                    let isMajor = Int(y) % 100 == 0
                    let tickW: CGFloat = isMajor ? 10 : 5
                    var p = Path()
                    p.move(to: CGPoint(x: size.width, y: screenY))
                    p.addLine(to: CGPoint(x: size.width - tickW, y: screenY))
                    ctx.stroke(p, with: .color(.white.opacity(0.7)), lineWidth: 1)
                    if isMajor && y > 0 {
                        let pxVal = Int((y * scaleFactor).rounded())
                        ctx.draw(
                            Text("\(pxVal)").font(.system(size: 9, design: .monospaced)).foregroundColor(.white.opacity(0.85)),
                            at: CGPoint(x: 10, y: screenY + 6)
                        )
                    }
                    y += stepPt
                }
            }
            .frame(width: 22, height: totalH)
        }
        .allowsHitTesting(false)
    }
}
