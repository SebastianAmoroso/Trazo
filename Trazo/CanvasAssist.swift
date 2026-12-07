import SwiftUI
import PencilKit
import UIKit

enum SymmetryMode: String, CaseIterable, Identifiable {
    case none = "Sin simetría"
    case vertical = "Vertical"
    case horizontal = "Horizontal"
    case quadrant = "Cuadrante"
    case radial = "Radial"

    var id: Self { self }

    var symbol: String {
        switch self {
        case .none: "rectangle"
        case .vertical: "rectangle.split.2x1"
        case .horizontal: "rectangle.split.1x2"
        case .quadrant: "rectangle.split.2x2"
        case .radial: "asterisk"
        }
    }
}

enum QuickShapeEngine {
    /// Analyzes a freehand stroke and returns a snapped geometric PKStroke if it matches
    /// a line, ellipse, or rectangle; otherwise returns nil.
    static func snap(_ stroke: PKStroke) -> PKStroke? {
        let count = stroke.path.count
        guard count >= 6 else { return nil }
        let pts = (0..<count).map { stroke.path[$0].location }
        let avgWidth = max(1.5, stroke.path[0].size.width)
        let opacity = stroke.path[0].opacity

        guard let first = pts.first, let last = pts.last else { return nil }
        let directDist = hypot(last.x - first.x, last.y - first.y)

        var pathLen: CGFloat = 0
        for i in 1..<pts.count {
            pathLen += hypot(pts[i].x - pts[i - 1].x, pts[i].y - pts[i - 1].y)
        }
        guard pathLen > 24 else { return nil }

        // 1. Straight line check
        if directDist / pathLen > 0.88 {
            let snappedPts = interpolate(from: first, to: last, steps: 24)
            return makeStroke(points: snappedPts, ink: stroke.ink, width: avgWidth, opacity: opacity)
        }

        // Bounding box
        let xs = pts.map(\.x), ys = pts.map(\.y)
        guard let minX = xs.min(), let maxX = xs.max(), let minY = ys.min(), let maxY = ys.max() else { return nil }
        let w = maxX - minX, h = maxY - minY
        let maxDim = max(w, h)
        guard maxDim > 28 else { return nil }

        // Closed shape check
        if directDist < maxDim * 0.45 {
            let cx = (minX + maxX) / 2
            let cy = (minY + maxY) / 2
            let rx = max(6, w / 2)
            let ry = max(6, h / 2)

            // Measure distance to ellipse vs rectangle
            var ellipseErr: CGFloat = 0
            var rectErr: CGFloat = 0
            for p in pts {
                let norm = hypot((p.x - cx) / rx, (p.y - cy) / ry)
                ellipseErr += abs(norm - 1.0)
                let dx = min(abs(p.x - minX), abs(p.x - maxX))
                let dy = min(abs(p.y - minY), abs(p.y - maxY))
                rectErr += min(dx, dy) / maxDim
            }
            ellipseErr /= CGFloat(pts.count)
            rectErr /= CGFloat(pts.count)

            if ellipseErr < 0.22 && ellipseErr <= rectErr * 1.15 {
                let steps = 48
                let circlePts = (0...steps).map { i -> CGPoint in
                    let theta = (CGFloat(i) / CGFloat(steps)) * .pi * 2
                    return CGPoint(x: cx + cos(theta) * rx, y: cy + sin(theta) * ry)
                }
                return makeStroke(points: circlePts, ink: stroke.ink, width: avgWidth, opacity: opacity)
            } else if rectErr < 0.16 {
                let tl = CGPoint(x: minX, y: minY)
                let tr = CGPoint(x: maxX, y: minY)
                let br = CGPoint(x: maxX, y: maxY)
                let bl = CGPoint(x: minX, y: maxY)
                let rectPts = interpolate(from: tl, to: tr, steps: 14)
                    + interpolate(from: tr, to: br, steps: 14)
                    + interpolate(from: br, to: bl, steps: 14)
                    + interpolate(from: bl, to: tl, steps: 14)
                return makeStroke(points: rectPts, ink: stroke.ink, width: avgWidth, opacity: opacity)
            }
        }

        return nil
    }

    private static func makeStroke(points: [CGPoint], ink: PKInk, width: CGFloat, opacity: CGFloat) -> PKStroke {
        let strokePoints = points.enumerated().map { idx, pt in
            PKStrokePoint(
                location: pt,
                timeOffset: TimeInterval(idx) * 0.008,
                size: CGSize(width: width, height: width),
                opacity: opacity,
                force: 1.0,
                azimuth: 0,
                altitude: .pi / 2
            )
        }
        return PKStroke(ink: ink, path: PKStrokePath(controlPoints: strokePoints, creationDate: Date()))
    }

    private static func interpolate(from a: CGPoint, to b: CGPoint, steps: Int) -> [CGPoint] {
        (0...steps).map { i in
            let t = CGFloat(i) / CGFloat(steps)
            return CGPoint(x: a.x + (b.x - a.x) * t, y: a.y + (b.y - a.y) * t)
        }
    }
}

enum SymmetryEngine {
    static func mirroredStrokes(for stroke: PKStroke, mode: SymmetryMode, canvasSize: CGSize) -> [PKStroke] {
        guard mode != .none else { return [] }
        let cx = canvasSize.width / 2
        let cy = canvasSize.height / 2

        var transforms: [CGAffineTransform] = []
        switch mode {
        case .none:
            return []
        case .vertical:
            transforms = [mirrorX(cx)]
        case .horizontal:
            transforms = [mirrorY(cy)]
        case .quadrant:
            transforms = [mirrorX(cx), mirrorY(cy), mirrorX(cx).concatenating(mirrorY(cy))]
        case .radial:
            for k in 1..<8 {
                let angle = CGFloat(k) * (.pi / 4)
                let t = CGAffineTransform(translationX: cx, y: cy)
                    .rotated(by: angle)
                    .translatedBy(x: -cx, y: -cy)
                transforms.append(t)
            }
        }

        return transforms.map { t in
            let pts = (0..<stroke.path.count).map { i -> PKStrokePoint in
                let p = stroke.path[i]
                return PKStrokePoint(
                    location: p.location.applying(t),
                    timeOffset: p.timeOffset,
                    size: p.size,
                    opacity: p.opacity,
                    force: p.force,
                    azimuth: p.azimuth,
                    altitude: p.altitude
                )
            }
            return PKStroke(ink: stroke.ink, path: PKStrokePath(controlPoints: pts, creationDate: Date()))
        }
    }

    private static func mirrorX(_ cx: CGFloat) -> CGAffineTransform {
        CGAffineTransform(translationX: cx, y: 0)
            .scaledBy(x: -1, y: 1)
            .translatedBy(x: -cx, y: 0)
    }

    private static func mirrorY(_ cy: CGFloat) -> CGAffineTransform {
        CGAffineTransform(translationX: 0, y: cy)
            .scaledBy(x: 1, y: -1)
            .translatedBy(x: 0, y: -cy)
    }
}

enum CanvasColorSampler {
    static func sampleColor(at point: CGPoint, in image: UIImage) -> UIColor? {
        guard let cgImage = image.cgImage else { return nil }
        let scale = image.scale
        let px = Int(point.x * scale)
        let py = Int(point.y * scale)
        guard px >= 0, py >= 0, px < cgImage.width, py < cgImage.height else { return nil }

        var pixel: [UInt8] = [0, 0, 0, 0]
        let colorSpace = CGColorSpaceCreateDeviceRGB()
        guard let ctx = CGContext(
            data: &pixel,
            width: 1,
            height: 1,
            bitsPerComponent: 8,
            bytesPerRow: 4,
            space: colorSpace,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else { return nil }

        ctx.draw(cgImage, in: CGRect(x: -px, y: -(cgImage.height - 1 - py), width: cgImage.width, height: cgImage.height))
        return UIColor(
            red: CGFloat(pixel[0]) / 255.0,
            green: CGFloat(pixel[1]) / 255.0,
            blue: CGFloat(pixel[2]) / 255.0,
            alpha: 1.0
        )
    }

    /// Fills a bounded raster of the active ink and returns a transparent image for the canvas region.
    static func floodFill(at point: CGPoint, fillColor: UIColor, in drawing: PKDrawing, canvasSize: CGSize) -> UIImage? {
        let rect = CGRect(origin: .zero, size: canvasSize)
        guard canvasSize.width > 0, canvasSize.height > 0, canvasSize.width.isFinite,
              canvasSize.height.isFinite, rect.contains(point) else { return nil }
        // Extended sheets can be much taller than the visible viewport. Bound both pixel count and dimensions.
        let scale = min(1, sqrt(2_000_000 / (canvasSize.width * canvasSize.height)),
                        4_096 / max(canvasSize.width, canvasSize.height))
        guard scale > 0 else { return nil }
        let inkImage = drawing.image(from: rect, scale: scale)
        guard let cgInk = inkImage.cgImage else { return nil }
        let width = cgInk.width
        let height = cgInk.height
        let startX = min(width - 1, Int(point.x * CGFloat(width) / canvasSize.width))
        let startY = min(height - 1, Int(point.y * CGFloat(height) / canvasSize.height))

        var srcPixels = [UInt8](repeating: 0, count: width * height * 4)
        let colorSpace = CGColorSpaceCreateDeviceRGB()
        guard let srcCtx = CGContext(
            data: &srcPixels,
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: width * 4,
            space: colorSpace,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else { return nil }
        srcCtx.draw(cgInk, in: CGRect(x: 0, y: 0, width: width, height: height))

        let seedIdx = (startY * width + startX) * 4
        // Don't fill if tapping directly on an opaque stroke
        if srcPixels[seedIdx + 3] > 180 { return nil }

        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 1
        fillColor.getRed(&r, green: &g, blue: &b, alpha: &a)
        let fr = UInt8(min(255, max(0, r * 255)))
        let fg = UInt8(min(255, max(0, g * 255)))
        let fb = UInt8(min(255, max(0, b * 255)))
        let fa = UInt8(min(255, max(0, a * 255)))

        var outPixels = [UInt8](repeating: 0, count: width * height * 4)
        var visited = [Bool](repeating: false, count: width * height)

        var stack: [(Int, Int)] = [(startX, startY)]
        while let (x, y) = stack.popLast() {
            let pos = y * width + x
            if visited[pos] { continue }
            if srcPixels[pos * 4 + 3] > 60 { continue }

            visited[pos] = true
            let outIdx = pos * 4
            outPixels[outIdx] = fr
            outPixels[outIdx + 1] = fg
            outPixels[outIdx + 2] = fb
            outPixels[outIdx + 3] = fa

            if x > 0 { stack.append((x - 1, y)) }
            if x + 1 < width { stack.append((x + 1, y)) }
            if y > 0 { stack.append((x, y - 1)) }
            if y + 1 < height { stack.append((x, y + 1)) }
        }

        guard let outCtx = CGContext(
            data: &outPixels,
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: width * 4,
            space: colorSpace,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ), let outCG = outCtx.makeImage() else { return nil }

        return UIImage(cgImage: outCG, scale: scale, orientation: .up)
    }
}

final class SymmetryGuideView: UIView {
    var mode: SymmetryMode = .none {
        didSet { if oldValue != mode { setNeedsDisplay() } }
    }

    override init(frame: CGRect) {
        super.init(frame: frame)
        isOpaque = false
        backgroundColor = .clear
        isUserInteractionEnabled = false
        contentMode = .redraw
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func draw(_ rect: CGRect) {
        guard mode != .none, let ctx = UIGraphicsGetCurrentContext() else { return }
        ctx.saveGState()
        ctx.setStrokeColor(UIColor.systemBlue.withAlphaComponent(0.55).cgColor)
        ctx.setLineWidth(1.5)
        ctx.setLineDash(phase: 0, lengths: [6, 5])

        let cx = bounds.midX
        let cy = bounds.midY

        switch mode {
        case .none:
            break
        case .vertical:
            ctx.move(to: CGPoint(x: cx, y: 0))
            ctx.addLine(to: CGPoint(x: cx, y: bounds.height))
        case .horizontal:
            ctx.move(to: CGPoint(x: 0, y: cy))
            ctx.addLine(to: CGPoint(x: bounds.width, y: cy))
        case .quadrant:
            ctx.move(to: CGPoint(x: cx, y: 0))
            ctx.addLine(to: CGPoint(x: cx, y: bounds.height))
            ctx.move(to: CGPoint(x: 0, y: cy))
            ctx.addLine(to: CGPoint(x: bounds.width, y: cy))
        case .radial:
            let radius = max(bounds.width, bounds.height)
            for k in 0..<4 {
                let angle = CGFloat(k) * (.pi / 4)
                let dx = cos(angle) * radius
                let dy = sin(angle) * radius
                ctx.move(to: CGPoint(x: cx - dx, y: cy - dy))
                ctx.addLine(to: CGPoint(x: cx + dx, y: cy + dy))
            }
        }
        ctx.strokePath()
        ctx.restoreGState()
    }
}

enum StrokeStabilizer {
    /// Smooths jittery handwriting coordinates and normalizes stroke width/force
    /// toward a uniform Apple-style ink weight while preserving endpoints.
    static func stabilize(_ stroke: PKStroke, amount: Double) -> PKStroke? {
        let clamped = min(1.0, max(0.0, amount))
        let count = stroke.path.count
        guard clamped > 0.02, count >= 8 else { return nil }

        let firstTime = stroke.path[0].timeOffset
        let lastTime = stroke.path[count - 1].timeOffset
        let duration = lastTime - firstTime
        // Skip very fast flicks/accents so rapid handwriting stays zero-latency.
        if duration > 0, duration < 0.14, count < 18 {
            return nil
        }

        let rawPoints = (0..<count).map { stroke.path[$0] }
        let passes = max(1, Int(round(clamped * 3)))
        var locations = rawPoints.map(\.location)

        for _ in 0..<passes {
            var smoothed = locations
            for i in 1..<(count - 1) {
                let prev = locations[i - 1]
                let curr = locations[i]
                let next = locations[i + 1]
                let weight = CGFloat(0.25 + clamped * 0.25)
                let avgX = (prev.x + next.x) * 0.5
                let avgY = (prev.y + next.y) * 0.5
                smoothed[i] = CGPoint(
                    x: curr.x * (1 - weight) + avgX * weight,
                    y: curr.y * (1 - weight) + avgY * weight
                )
            }
            locations = smoothed
        }

        let maxDisplacement = zip(rawPoints, locations).reduce(CGFloat.zero) { best, pair in
            let dx = pair.1.x - pair.0.location.x
            let dy = pair.1.y - pair.0.location.y
            return max(best, hypot(dx, dy))
        }
        guard maxDisplacement >= 0.6 else { return nil }

        // Uniformize stroke width and force toward the stroke's average
        let avgW = rawPoints.map(\.size.width).reduce(0, +) / CGFloat(count)
        let avgH = rawPoints.map(\.size.height).reduce(0, +) / CGFloat(count)
        let avgForce = rawPoints.map(\.force).reduce(0, +) / CGFloat(count)
        let uniformity = CGFloat(clamped * 0.85)

        let stabilizedPoints = zip(rawPoints, locations).map { pt, loc in
            let w = pt.size.width * (1 - uniformity) + avgW * uniformity
            let h = pt.size.height * (1 - uniformity) + avgH * uniformity
            let f = pt.force * (1 - uniformity) + avgForce * uniformity
            return PKStrokePoint(
                location: loc,
                timeOffset: pt.timeOffset,
                size: CGSize(width: w, height: h),
                opacity: pt.opacity,
                force: f,
                azimuth: pt.azimuth,
                altitude: pt.altitude
            )
        }

        return PKStroke(
            ink: stroke.ink,
            path: PKStrokePath(controlPoints: stabilizedPoints, creationDate: stroke.path.creationDate)
        )
    }
}
