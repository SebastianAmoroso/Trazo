import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

// Renders the Trazo app icon (1024×1024) in light, dark and tinted variants.
let size: CGFloat = 1024
let space = CGColorSpace(name: CGColorSpace.displayP3)!

func color(_ r: CGFloat, _ g: CGFloat, _ b: CGFloat, _ a: CGFloat = 1) -> CGColor {
    CGColor(colorSpace: space, components: [r, g, b, a])!
}

struct P { var x: CGFloat; var y: CGFloat }
func lerp(_ a: P, _ b: P, _ t: CGFloat) -> P { P(x: a.x + (b.x - a.x) * t, y: a.y + (b.y - a.y) * t) }
func cubic(_ p0: P, _ c1: P, _ c2: P, _ p1: P, _ t: CGFloat) -> P {
    let a = lerp(p0, c1, t), b = lerp(c1, c2, t), c = lerp(c2, p1, t)
    return lerp(lerp(a, b, t), lerp(b, c, t), t)
}

// The letter "t" written with a fountain pen: a long stem that curls out to the right, and a crossbar.
struct Stroke { let segments: [(P, P, P, P)]; let maxWidth: CGFloat; let entryTaper: CGFloat; let exitTaper: CGFloat }

let stem = Stroke(segments: [
    (P(x: 560, y: 150), P(x: 540, y: 330), P(x: 470, y: 600), P(x: 476, y: 730)),
    (P(x: 476, y: 730), P(x: 476, y: 900), P(x: 690, y: 880), P(x: 800, y: 700)),
], maxWidth: 92, entryTaper: 0.10, exitTaper: 0.40)

let crossbar = Stroke(segments: [
    (P(x: 300, y: 420), P(x: 420, y: 396), P(x: 600, y: 372), P(x: 760, y: 360)),
], maxWidth: 58, entryTaper: 0.22, exitTaper: 0.45)

func samples(_ stroke: Stroke) -> [P] {
    var pts: [P] = []
    for (i, s) in stroke.segments.enumerated() {
        let steps = 200
        for k in 0...steps where !(i > 0 && k == 0) {
            pts.append(cubic(s.0, s.1, s.2, s.3, CGFloat(k) / CGFloat(steps)))
        }
    }
    return pts
}

func smoothstep(_ x: CGFloat) -> CGFloat { x * x * (3 - 2 * x) }

func ribbon(_ stroke: Stroke) -> CGPath {
    let pts = samples(stroke)
    var left: [P] = [], right: [P] = []
    for (i, p) in pts.enumerated() {
        let a = pts[max(0, i - 1)], b = pts[min(pts.count - 1, i + 1)]
        var dx = b.x - a.x, dy = b.y - a.y
        let len = max(0.0001, sqrt(dx * dx + dy * dy)); dx /= len; dy /= len
        let t = CGFloat(i) / CGFloat(pts.count - 1)
        let entry = smoothstep(min(1, t / stroke.entryTaper))
        let exit = smoothstep(min(1, (1 - t) / stroke.exitTaper))
        // Broad-nib pen held at ~35°: downstrokes are full, horizontal strokes thinner.
        let nib = 0.55 + 0.45 * abs(dx * 0.57 + dy * 0.82)
        let w = max(4, stroke.maxWidth * nib * entry * exit) / 2
        left.append(P(x: p.x - dy * w, y: p.y + dx * w))
        right.append(P(x: p.x + dy * w, y: p.y - dx * w))
    }
    let path = CGMutablePath()
    path.move(to: CGPoint(x: left[0].x, y: left[0].y))
    for p in left.dropFirst() { path.addLine(to: CGPoint(x: p.x, y: p.y)) }
    // Round caps keep the tapered ends smooth.
    for p in right.reversed() { path.addLine(to: CGPoint(x: p.x, y: p.y)) }
    path.closeSubpath()
    return path
}

func ribbon() -> CGPath {
    let path = CGMutablePath()
    path.addPath(ribbon(stem))
    path.addPath(ribbon(crossbar))
    return path
}

enum Variant { case light, dark, tinted }

func render(_ variant: Variant, to url: URL) {
    let ctx = CGContext(data: nil, width: Int(size), height: Int(size), bitsPerComponent: 8, bytesPerRow: 0,
                        space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    // Flip to a top-left origin so the coordinates above read like a page.
    ctx.translateBy(x: 0, y: size); ctx.scaleBy(x: 1, y: -1)
    let full = CGRect(x: 0, y: 0, width: size, height: size)

    // Paper
    let paperColors: [CGColor]
    switch variant {
    case .light: paperColors = [color(1, 1, 1), color(0.93, 0.94, 0.97)]
    case .dark: paperColors = [color(0.16, 0.17, 0.20), color(0.06, 0.06, 0.08)]
    case .tinted: paperColors = [color(0.10, 0.10, 0.10), color(0.0, 0.0, 0.0)]
    }
    let bg = CGGradient(colorsSpace: space, colors: paperColors as CFArray, locations: [0, 1])!
    ctx.drawLinearGradient(bg, start: CGPoint(x: 0, y: 0), end: CGPoint(x: size * 0.4, y: size),
                           options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])

    // Notebook grid, fading out toward the bottom-right.
    if variant != .tinted {
        let step: CGFloat = 64
        ctx.saveGState()
        ctx.setLineWidth(2.5)
        let gridAlpha: CGFloat = variant == .light ? 0.075 : 0.10
        ctx.setStrokeColor(variant == .light ? color(0.10, 0.25, 0.55, gridAlpha) : color(0.7, 0.8, 1, gridAlpha))
        var v = step / 2
        while v < size {
            ctx.move(to: CGPoint(x: v, y: 0)); ctx.addLine(to: CGPoint(x: v, y: size))
            ctx.move(to: CGPoint(x: 0, y: v)); ctx.addLine(to: CGPoint(x: size, y: v))
            v += step
        }
        ctx.strokePath()
        ctx.restoreGState()
    }

    // Center the letter on its real outline (stem + crossbar), not on the hand-placed curve points.
    let letter = ribbon()
    let box = letter.boundingBoxOfPath
    var centering = CGAffineTransform(translationX: size / 2 - box.midX, y: size / 2 - box.midY)
    let path = letter.copy(using: &centering)!
    let inkStart = CGPoint(x: 300, y: 160).applying(centering)
    let inkEnd = CGPoint(x: 780, y: 840).applying(centering)
    let inkColors: [CGColor]
    switch variant {
    case .light: inkColors = [color(0.20, 0.62, 1.00), color(0.00, 0.42, 0.98), color(0.30, 0.26, 0.92)]
    case .dark: inkColors = [color(0.40, 0.74, 1.00), color(0.12, 0.56, 1.00), color(0.48, 0.44, 1.00)]
    case .tinted: inkColors = [color(1, 1, 1), color(0.86, 0.86, 0.86), color(0.72, 0.72, 0.72)]
    }

    // Soft shadow so the ink sits on the page.
    ctx.saveGState()
    ctx.setShadow(offset: CGSize(width: 0, height: -14), blur: 30,
                  color: variant == .light ? color(0.0, 0.2, 0.6, 0.28) : color(0, 0, 0, 0.55))
    ctx.addPath(path); ctx.setFillColor(inkColors[1]); ctx.fillPath()
    ctx.restoreGState()

    // Ink with a diagonal sheen.
    ctx.saveGState()
    ctx.addPath(path); ctx.clip()
    let ink = CGGradient(colorsSpace: space, colors: inkColors as CFArray, locations: [0, 0.5, 1])!
    ctx.drawLinearGradient(ink, start: inkStart, end: inkEnd,
                           options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
    ctx.restoreGState()

    // Ink drop at the start of the stroke, as if the pen just touched the paper.
    let dot = CGRect(x: 800, y: 640, width: 0, height: 0)
    ctx.saveGState()
    ctx.setShadow(offset: CGSize(width: 0, height: -8), blur: 18,
                  color: variant == .light ? color(0.0, 0.2, 0.6, 0.25) : color(0, 0, 0, 0.5))
    ctx.setFillColor(inkColors[2]); ctx.fillEllipse(in: dot)
    ctx.restoreGState()

    _ = full
    let image = ctx.makeImage()!
    let dest = CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil)!
    CGImageDestinationAddImage(dest, image, nil)
    CGImageDestinationFinalize(dest)
}

let out = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
render(.light, to: out.appending(path: "AppIcon.png"))
render(.dark, to: out.appending(path: "AppIcon-Dark.png"))
render(.tinted, to: out.appending(path: "AppIcon-Tinted.png"))
print("ok")
