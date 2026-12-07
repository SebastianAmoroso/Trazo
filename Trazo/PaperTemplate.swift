import SwiftUI
import UIKit
import PencilKit

enum Paper: String, CaseIterable, Identifiable, Codable {
    // Light papers first, then dark ones. Raw values of the first four are stored in notebooks.
    case white, ivory, sand, blueprint, kraft, legal, sage, sky, blush, lavender
    case charcoal, chalkboard, navy, black

    var id: Self { self }

    var title: String {
        switch self {
        case .white: "Blanco"
        case .ivory: "Crema"
        case .sand: "Arena"
        case .blueprint: "Gris"
        case .kraft: "Kraft"
        case .legal: "Amarillo"
        case .sage: "Salvia"
        case .sky: "Celeste"
        case .blush: "Rosa"
        case .lavender: "Lavanda"
        case .charcoal: "Grafito"
        case .chalkboard: "Pizarra"
        case .navy: "Azul noche"
        case .black: "Negro"
        }
    }

    var color: UIColor {
        switch self {
        case .white: .white
        case .ivory: UIColor(red: 0.98, green: 0.97, blue: 0.94, alpha: 1)
        case .sand: UIColor(red: 0.95, green: 0.92, blue: 0.85, alpha: 1)
        case .blueprint: UIColor(red: 0.95, green: 0.95, blue: 0.97, alpha: 1)
        case .kraft: UIColor(red: 0.85, green: 0.76, blue: 0.62, alpha: 1)
        case .legal: UIColor(red: 0.99, green: 0.96, blue: 0.78, alpha: 1)
        case .sage: UIColor(red: 0.90, green: 0.93, blue: 0.88, alpha: 1)
        case .sky: UIColor(red: 0.90, green: 0.94, blue: 0.98, alpha: 1)
        case .blush: UIColor(red: 0.98, green: 0.92, blue: 0.92, alpha: 1)
        case .lavender: UIColor(red: 0.94, green: 0.92, blue: 0.98, alpha: 1)
        case .charcoal: UIColor(red: 0.11, green: 0.11, blue: 0.12, alpha: 1)
        case .chalkboard: UIColor(red: 0.16, green: 0.23, blue: 0.20, alpha: 1)
        case .navy: UIColor(red: 0.10, green: 0.13, blue: 0.21, alpha: 1)
        case .black: UIColor(white: 0.03, alpha: 1)
        }
    }

    var isDark: Bool {
        switch self {
        case .charcoal, .chalkboard, .navy, .black: true
        default: false
        }
    }

    /// A darker shade of the paper itself, so lines on tinted paper look printed on it.
    private func tintedLine(darkness: CGFloat, alpha: CGFloat) -> UIColor {
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 1
        color.getRed(&r, green: &g, blue: &b, alpha: &a)
        return UIColor(red: r * darkness, green: g * darkness, blue: b * darkness, alpha: alpha)
    }

    /// Adapts high-contrast monochrome ink (black <-> white) when switching between light and dark papers.
    static func adaptedInkColor(_ color: UIColor, from oldPaper: Paper, to newPaper: Paper) -> UIColor? {
        guard oldPaper.isDark != newPaper.isDark else { return nil }
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 1
        let resolved = color.resolvedColor(with: UITraitCollection(userInterfaceStyle: .light))
        if !resolved.getRed(&r, green: &g, blue: &b, alpha: &a) {
            var w: CGFloat = 0
            guard resolved.getWhite(&w, alpha: &a) else { return nil }
            r = w; g = w; b = w
        }
        let luminance = 0.2126 * r + 0.7152 * g + 0.0722 * b
        if !oldPaper.isDark && newPaper.isDark && luminance < 0.24 {
            return UIColor(white: 0.96, alpha: a)
        }
        if oldPaper.isDark && !newPaper.isDark && luminance > 0.78 {
            return UIColor(white: 0.11, alpha: a)
        }
        return nil
    }

    static func adaptDrawing(_ drawing: PKDrawing, from oldPaper: Paper, to newPaper: Paper) -> PKDrawing {
        guard oldPaper.isDark != newPaper.isDark, !drawing.strokes.isEmpty else { return drawing }
        var changed = false
        let updatedStrokes = drawing.strokes.map { stroke -> PKStroke in
            guard let newColor = adaptedInkColor(stroke.ink.color, from: oldPaper, to: newPaper) else {
                return stroke
            }
            changed = true
            let newInk = PKInk(stroke.ink.inkType, color: newColor)
            return PKStroke(ink: newInk, path: stroke.path, transform: stroke.transform, mask: stroke.mask)
        }
        return changed ? PKDrawing(strokes: updatedStrokes) : drawing
    }

    func lineColor(opacity: Double) -> UIColor {
        let alpha = CGFloat(min(1, max(0.05, opacity)))
        switch self {
        case .white:
            return UIColor(white: 0.52, alpha: alpha * 0.48)
        case .ivory:
            return UIColor(red: 0.50, green: 0.46, blue: 0.40, alpha: alpha * 0.48)
        case .blueprint:
            return UIColor(white: 0.45, alpha: alpha * 0.48)
        case .charcoal, .navy, .black:
            return UIColor(white: 0.85, alpha: alpha * 0.35)
        case .chalkboard:
            return UIColor(red: 0.85, green: 0.92, blue: 0.88, alpha: alpha * 0.32)
        case .legal:
            return UIColor(red: 0.38, green: 0.55, blue: 0.78, alpha: alpha * 0.55)
        default:
            return tintedLine(darkness: 0.55, alpha: alpha * 0.5)
        }
    }

    func accentLineColor(opacity: Double) -> UIColor {
        let alpha = CGFloat(min(1, max(0.05, opacity)))
        switch self {
        case .white:
            return UIColor(white: 0.38, alpha: alpha * 0.58)
        case .ivory:
            return UIColor(red: 0.45, green: 0.40, blue: 0.34, alpha: alpha * 0.58)
        case .blueprint:
            return UIColor(white: 0.35, alpha: alpha * 0.58)
        case .charcoal, .navy, .black:
            return UIColor(white: 0.92, alpha: alpha * 0.48)
        case .chalkboard:
            return UIColor(red: 0.90, green: 0.96, blue: 0.92, alpha: alpha * 0.45)
        case .legal:
            return UIColor(red: 0.85, green: 0.25, blue: 0.25, alpha: alpha * 0.6)
        default:
            return tintedLine(darkness: 0.45, alpha: alpha * 0.6)
        }
    }
}

enum PaperPattern: String, CaseIterable, Identifiable, Codable {
    case blank
    case ruledNarrow
    case ruled
    case ruledWide
    case gridSmall
    case grid
    case gridLarge
    case dots
    case cornell
    case music
    case isometric

    var id: Self { self }

    var title: String {
        switch self {
        case .blank: "Liso"
        case .ruledNarrow: "Renglón fino"
        case .ruled: "Renglones"
        case .ruledWide: "Renglón ancho"
        case .gridSmall: "Cuadrícula chica"
        case .grid: "Cuadrícula"
        case .gridLarge: "Cuadrícula grande"
        case .dots: "Puntos"
        case .cornell: "Cornell"
        case .music: "Pentagrama"
        case .isometric: "Isométrica"
        }
    }

    var symbol: String {
        switch self {
        case .blank: "rectangle"
        case .ruledNarrow, .ruled, .ruledWide: "line.3.horizontal"
        case .gridSmall, .grid, .gridLarge: "grid"
        case .dots: "circle.grid.3x3"
        case .cornell: "rectangle.split.2x2"
        case .music: "music.note.list"
        case .isometric: "hexagon"
        }
    }

    var baseSpacing: CGFloat {
        switch self {
        case .blank: 32
        case .ruledNarrow: 24
        case .ruled: 34
        case .ruledWide: 46
        case .gridSmall: 20
        case .grid: 30
        case .gridLarge: 44
        case .dots: 28
        case .cornell: 32
        case .music: 11
        case .isometric: 34
        }
    }
}

/// The feel of the paper surface, drawn under the lines.
enum PaperTexture: String, CaseIterable, Identifiable, Codable {
    case none, grain, recycled, linen, watercolor, fibers

    var id: Self { self }

    var title: String {
        switch self {
        case .none: "Lisa"
        case .grain: "Grano fino"
        case .recycled: "Reciclado"
        case .linen: "Lino"
        case .watercolor: "Acuarela"
        case .fibers: "Fibras"
        }
    }
}

struct PaperSettings: Codable, Equatable {
    var pattern: PaperPattern = .blank
    var spacingScale: Double = 1.0
    var lineOpacity: Double = 0.75
    var texture: PaperTexture = .none
    var textureStrength: Double = 0.7

    static let `default` = PaperSettings()
}

extension PaperSettings {
    init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        pattern = (try? values.decode(PaperPattern.self, forKey: .pattern)) ?? .blank
        spacingScale = (try? values.decode(Double.self, forKey: .spacingScale)) ?? 1
        lineOpacity = (try? values.decode(Double.self, forKey: .lineOpacity)) ?? 0.75
        texture = (try? values.decode(PaperTexture.self, forKey: .texture)) ?? .none
        textureStrength = (try? values.decode(Double.self, forKey: .textureStrength)) ?? 0.7
    }
}

/// Paints paper textures from a small seamless tile. The tile repeats from the canvas origin, so
/// the texture stays put while scrolling and lines up wherever a region of the paper is redrawn.
enum PaperTextureRenderer {
    static let tileSize: CGFloat = 192
    private static let tileScale = 2
    private static var cache: [String: CGImage] = [:]
    private static let lock = NSLock()

    static func draw(_ texture: PaperTexture, paper: Paper, strength: Double, in rect: CGRect, context: CGContext) {
        guard texture != .none, strength > 0.01, !rect.isEmpty, let tile = tile(for: texture, dark: paper.isDark) else { return }
        context.saveGState()
        context.clip(to: rect)
        context.setAlpha(CGFloat(min(1, max(0, strength))))
        context.interpolationQuality = .medium
        context.draw(tile, in: CGRect(x: 0, y: 0, width: tileSize, height: tileSize), byTiling: true)
        context.restoreGState()
    }

    private static func tile(for texture: PaperTexture, dark: Bool) -> CGImage? {
        let key = "\(texture.rawValue)-\(dark)"
        lock.lock()
        defer { lock.unlock() }
        if let cached = cache[key] { return cached }
        let image = makeTile(texture, dark: dark)
        cache[key] = image
        return image
    }

    private static func makeTile(_ texture: PaperTexture, dark: Bool) -> CGImage? {
        let px = Int(tileSize) * tileScale
        guard let ctx = CGContext(
            data: nil, width: px, height: px, bitsPerComponent: 8, bytesPerRow: px * 4,
            space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else { return nil }

        var rng = SeededGenerator(seed: seed(for: texture))
        // Light papers get warm dark specks; dark papers get pale ones.
        let ink: (r: Double, g: Double, b: Double) = dark ? (0.95, 0.95, 0.92) : (0.24, 0.19, 0.13)

        // Per-pixel grain: mostly faint, now and then a darker speck.
        let grain: Double
        switch texture {
        case .grain: grain = 0.16
        case .recycled: grain = 0.13
        case .watercolor: grain = 0.10
        case .fibers: grain = 0.07
        case .linen: grain = 0.06
        case .none: grain = 0
        }
        if let data = ctx.data {
            let buffer = data.bindMemory(to: UInt8.self, capacity: px * px * 4)
            for i in 0..<(px * px) {
                let alpha = pow(rng.nextUnit(), 3) * grain
                buffer[i * 4] = UInt8(ink.r * alpha * 255)
                buffer[i * 4 + 1] = UInt8(ink.g * alpha * 255)
                buffer[i * 4 + 2] = UInt8(ink.b * alpha * 255)
                buffer[i * 4 + 3] = UInt8(alpha * 255)
            }
        }

        ctx.scaleBy(x: CGFloat(tileScale), y: CGFloat(tileScale))
        let size = tileSize
        func color(_ alpha: Double) -> CGColor {
            UIColor(red: ink.r, green: ink.g, blue: ink.b, alpha: alpha).cgColor
        }
        // Draws a shape at every wrapped position so it continues across the tile's edges.
        func wrapped(_ body: (CGFloat, CGFloat) -> Void) {
            for dx in [-size, 0, size] {
                for dy in [-size, 0, size] { body(dx, dy) }
            }
        }
        func fiber(length: ClosedRange<Double>, width: ClosedRange<Double>, alpha: ClosedRange<Double>) {
            let x = rng.next(in: 0...Double(size)), y = rng.next(in: 0...Double(size))
            let angle = rng.next(in: 0...(2 * .pi))
            let len = rng.next(in: length)
            let bend = rng.next(in: -0.35...0.35) * len
            let end = CGPoint(x: x + cos(angle) * len, y: y + sin(angle) * len)
            let control = CGPoint(x: (x + end.x) / 2 - sin(angle) * bend, y: (y + end.y) / 2 + cos(angle) * bend)
            ctx.setStrokeColor(color(rng.next(in: alpha)))
            ctx.setLineWidth(rng.next(in: width))
            ctx.setLineCap(.round)
            wrapped { dx, dy in
                ctx.move(to: CGPoint(x: x + dx, y: y + dy))
                ctx.addQuadCurve(to: CGPoint(x: end.x + dx, y: end.y + dy),
                                 control: CGPoint(x: control.x + dx, y: control.y + dy))
                ctx.strokePath()
            }
        }
        func speck(radius: ClosedRange<Double>, alpha: ClosedRange<Double>) {
            let x = rng.next(in: 0...Double(size)), y = rng.next(in: 0...Double(size))
            let r = rng.next(in: radius)
            let squash = rng.next(in: 0.6...1.0)
            ctx.setFillColor(color(rng.next(in: alpha)))
            wrapped { dx, dy in
                ctx.fillEllipse(in: CGRect(x: x + dx - r, y: y + dy - r * squash, width: r * 2, height: r * 2 * squash))
            }
        }

        switch texture {
        case .none:
            break
        case .grain:
            for _ in 0..<160 { speck(radius: 0.25...0.6, alpha: 0.08...0.2) }
        case .recycled:
            for _ in 0..<90 { speck(radius: 0.3...1.2, alpha: 0.12...0.4) }
            for _ in 0..<45 { fiber(length: 2...8, width: 0.3...0.6, alpha: 0.12...0.3) }
        case .fibers:
            for _ in 0..<170 { fiber(length: 6...24, width: 0.25...0.7, alpha: 0.05...0.15) }
        case .watercolor:
            // Soft pooled washes plus the pits of cold-pressed paper.
            for _ in 0..<38 {
                let x = rng.next(in: 0...Double(size)), y = rng.next(in: 0...Double(size))
                let r = rng.next(in: 8...30)
                let a = rng.next(in: 0.03...0.07)
                guard let gradient = CGGradient(
                    colorsSpace: CGColorSpaceCreateDeviceRGB(),
                    colors: [color(a), color(0)] as CFArray, locations: [0, 1]
                ) else { continue }
                wrapped { dx, dy in
                    let center = CGPoint(x: x + dx, y: y + dy)
                    ctx.drawRadialGradient(gradient, startCenter: center, startRadius: 0,
                                           endCenter: center, endRadius: r, options: [])
                }
            }
            for _ in 0..<260 { speck(radius: 0.4...1.1, alpha: 0.04...0.1) }
        case .linen:
            // Crossed threads of uneven weight; 128 threads fit the tile exactly.
            let step = size / 128
            for axis in 0..<2 {
                for i in 0..<128 {
                    let p = CGFloat(i) * step + step / 2
                    ctx.setStrokeColor(color(rng.next(in: 0.015...0.075)))
                    ctx.setLineWidth(rng.next(in: 0.5...0.9))
                    if axis == 0 {
                        ctx.move(to: CGPoint(x: 0, y: p)); ctx.addLine(to: CGPoint(x: size, y: p))
                    } else {
                        ctx.move(to: CGPoint(x: p, y: 0)); ctx.addLine(to: CGPoint(x: p, y: size))
                    }
                    ctx.strokePath()
                }
            }
            // Slubs: short thicker bits of thread.
            for _ in 0..<40 {
                let horizontal = rng.nextUnit() < 0.5
                let x = rng.next(in: 0...Double(size)), y = rng.next(in: 0...Double(size))
                let len = rng.next(in: 4...12)
                ctx.setStrokeColor(color(rng.next(in: 0.05...0.11)))
                ctx.setLineWidth(rng.next(in: 0.8...1.4))
                ctx.setLineCap(.round)
                wrapped { dx, dy in
                    ctx.move(to: CGPoint(x: x + dx, y: y + dy))
                    ctx.addLine(to: horizontal ? CGPoint(x: x + dx + len, y: y + dy) : CGPoint(x: x + dx, y: y + dy + len))
                    ctx.strokePath()
                }
            }
        }
        return ctx.makeImage()
    }

    private static func seed(for texture: PaperTexture) -> UInt64 {
        switch texture {
        case .none: 1
        case .grain: 0x9E37_79B9
        case .recycled: 0x85EB_CA6B
        case .linen: 0xC2B2_AE35
        case .watercolor: 0x27D4_EB2F
        case .fibers: 0x1656_67B1
        }
    }
}

/// Small deterministic random generator (SplitMix64), so a texture looks the same every launch.
struct SeededGenerator {
    private var state: UInt64

    init(seed: UInt64) { state = seed }

    mutating func nextUInt64() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }

    mutating func nextUnit() -> Double {
        Double(nextUInt64() >> 11) / Double(1 << 53)
    }

    mutating func next(in range: ClosedRange<Double>) -> Double {
        range.lowerBound + nextUnit() * (range.upperBound - range.lowerBound)
    }
}

/// CoreGraphics renderer for paper patterns (lines, grids, dots, Cornell, music, isometric).
enum PaperRenderer {
    static func draw(
        pattern: PaperPattern,
        paper: Paper,
        settings: PaperSettings,
        in rect: CGRect,
        bounds: CGRect,
        context: CGContext
    ) {
        PaperTextureRenderer.draw(settings.texture, paper: paper, strength: settings.textureStrength,
                                  in: rect, context: context)
        guard pattern != .blank else { return }
        let spacing = max(10, pattern.baseSpacing * CGFloat(settings.spacingScale))
        let lineColor = paper.lineColor(opacity: settings.lineOpacity)
        let accentColor = paper.accentLineColor(opacity: settings.lineOpacity)

        context.saveGState()
        context.setStrokeColor(lineColor.cgColor)
        context.setFillColor(lineColor.cgColor)
        context.setLineWidth(1.0)

        switch pattern {
        case .blank:
            break

        case .ruledNarrow, .ruled, .ruledWide:
            let topMargin: CGFloat = bounds.height < 120 ? max(8, spacing * 0.8) : 56
            drawHorizontalLines(spacing: spacing, topMargin: topMargin, in: rect, bounds: bounds, context: context)
            // Subtle vertical margin line like classic ruled notebooks
            let marginX: CGFloat = bounds.height < 120 ? 14 : 72
            if marginX >= rect.minX - 2 && marginX <= rect.maxX + 2 {
                context.saveGState()
                context.setStrokeColor(accentColor.cgColor)
                context.setLineWidth(bounds.height < 120 ? 0.8 : 1.2)
                context.move(to: CGPoint(x: marginX, y: rect.minY))
                context.addLine(to: CGPoint(x: marginX, y: rect.maxY))
                context.strokePath()
                context.restoreGState()
            }

        case .gridSmall, .grid, .gridLarge:
            drawGrid(spacing: spacing, majorEvery: 5, lineColor: lineColor, accentColor: paper.lineColor(opacity: min(1.0, settings.lineOpacity * 1.65)), in: rect, bounds: bounds, context: context)

        case .dots:
            let radius: CGFloat = max(1.1, min(2.0, spacing * 0.055))
            let offset = spacing * 0.5
            let firstCol = max(0, Int(floor((rect.minX - offset) / spacing)))
            let lastCol = Int(ceil((rect.maxX - offset) / spacing))
            let firstRow = max(0, Int(floor((rect.minY - offset) / spacing)))
            let lastRow = Int(ceil((rect.maxY - offset) / spacing))
            for row in firstRow...max(firstRow, lastRow) {
                let y = offset + CGFloat(row) * spacing
                guard y <= bounds.height else { continue }
                for col in firstCol...max(firstCol, lastCol) {
                    let x = offset + CGFloat(col) * spacing
                    guard x <= bounds.width else { continue }
                    let dotRect = CGRect(x: x - radius, y: y - radius, width: radius * 2, height: radius * 2)
                    context.fillEllipse(in: dotRect)
                }
            }

        case .cornell:
            let headerY: CGFloat = 96
            let cueX: CGFloat = max(160, bounds.width * 0.27)
            let summaryY: CGFloat = max(headerY + spacing * 6, bounds.height - 150)

            // Ruled lines inside main notes area
            let startY = max(headerY + spacing, ceil(rect.minY / spacing) * spacing)
            var y = startY
            while y <= min(summaryY - spacing * 0.5, rect.maxY) {
                context.move(to: CGPoint(x: max(cueX, rect.minX), y: y))
                context.addLine(to: CGPoint(x: rect.maxX, y: y))
                y += spacing
            }
            context.strokePath()

            // Structural Cornell dividers
            context.saveGState()
            context.setStrokeColor(accentColor.cgColor)
            context.setLineWidth(1.6)
            // Header line
            context.move(to: CGPoint(x: rect.minX, y: headerY))
            context.addLine(to: CGPoint(x: rect.maxX, y: headerY))
            // Left cue column divider
            context.move(to: CGPoint(x: cueX, y: headerY))
            context.addLine(to: CGPoint(x: cueX, y: summaryY))
            // Bottom summary divider
            context.move(to: CGPoint(x: rect.minX, y: summaryY))
            context.addLine(to: CGPoint(x: rect.maxX, y: summaryY))
            context.strokePath()
            context.restoreGState()

        case .music:
            let lineGap = spacing
            let staffHeight = lineGap * 4
            let staffSpacing = staffHeight + lineGap * 5
            let leftMargin: CGFloat = 48
            let rightMargin = max(leftMargin + 100, bounds.width - 48)
            var staffTop: CGFloat = 72
            while staffTop <= rect.maxY {
                if staffTop + staffHeight >= rect.minY {
                    for i in 0..<5 {
                        let y = staffTop + CGFloat(i) * lineGap
                        context.move(to: CGPoint(x: max(leftMargin, rect.minX), y: y))
                        context.addLine(to: CGPoint(x: min(rightMargin, rect.maxX), y: y))
                    }
                }
                staffTop += staffSpacing
            }
            context.strokePath()

        case .isometric:
            let dx = spacing
            let dy = spacing * sqrt(3) / 2
            let startY = floor(rect.minY / dy) * dy
            // Horizontal lines
            var y = startY
            while y <= rect.maxY + dy {
                context.move(to: CGPoint(x: rect.minX, y: y))
                context.addLine(to: CGPoint(x: rect.maxX, y: y))
                y += dy
            }
            // +60 and -60 degree diagonals
            let slope = sqrt(3) as CGFloat
            let height = bounds.height
            let minIntercept = rect.minX - rect.maxY / slope - dx * 2
            let maxIntercept = rect.maxX - rect.minY / slope + dx * 2
            var x0 = floor(minIntercept / dx) * dx
            while x0 <= maxIntercept {
                context.move(to: CGPoint(x: x0, y: 0))
                context.addLine(to: CGPoint(x: x0 + height / slope, y: height))
                x0 += dx
            }
            let minInterceptNeg = rect.minX + rect.minY / slope - dx * 2
            let maxInterceptNeg = rect.maxX + rect.maxY / slope + dx * 2
            var x1 = floor(minInterceptNeg / dx) * dx
            while x1 <= maxInterceptNeg {
                context.move(to: CGPoint(x: x1, y: 0))
                context.addLine(to: CGPoint(x: x1 - height / slope, y: height))
                x1 += dx
            }
            context.strokePath()
        }

        context.restoreGState()
    }

    private static func drawHorizontalLines(
        spacing: CGFloat,
        topMargin: CGFloat,
        in rect: CGRect,
        bounds: CGRect,
        context: CGContext
    ) {
        let firstIndex = max(0, Int(floor((rect.minY - topMargin) / spacing)))
        let lastIndex = Int(ceil((rect.maxY - topMargin) / spacing))
        for idx in firstIndex...max(firstIndex, lastIndex) {
            let y = topMargin + CGFloat(idx) * spacing
            if y <= bounds.height {
                context.move(to: CGPoint(x: rect.minX, y: y))
                context.addLine(to: CGPoint(x: rect.maxX, y: y))
            }
        }
        context.strokePath()
    }

    private static func drawGrid(
        spacing: CGFloat,
        majorEvery: Int,
        lineColor: UIColor,
        accentColor: UIColor,
        in rect: CGRect,
        bounds: CGRect,
        context: CGContext
    ) {
        let firstCol = max(0, Int(floor(rect.minX / spacing)))
        let lastCol = Int(ceil(rect.maxX / spacing))
        let firstRow = max(0, Int(floor(rect.minY / spacing)))
        let lastRow = Int(ceil(rect.maxY / spacing))

        // Minor lines
        context.setStrokeColor(lineColor.cgColor)
        context.setLineWidth(0.75)
        for col in firstCol...max(firstCol, lastCol) where col % majorEvery != 0 {
            let x = CGFloat(col) * spacing
            context.move(to: CGPoint(x: x, y: rect.minY))
            context.addLine(to: CGPoint(x: x, y: rect.maxY))
        }
        for row in firstRow...max(firstRow, lastRow) where row % majorEvery != 0 {
            let y = CGFloat(row) * spacing
            context.move(to: CGPoint(x: rect.minX, y: y))
            context.addLine(to: CGPoint(x: rect.maxX, y: y))
        }
        context.strokePath()

        // Major lines every N cells
        context.setStrokeColor(accentColor.cgColor)
        context.setLineWidth(1.1)
        for col in firstCol...max(firstCol, lastCol) where col % majorEvery == 0 {
            let x = CGFloat(col) * spacing
            context.move(to: CGPoint(x: x, y: rect.minY))
            context.addLine(to: CGPoint(x: x, y: rect.maxY))
        }
        for row in firstRow...max(firstRow, lastRow) where row % majorEvery == 0 {
            let y = CGFloat(row) * spacing
            context.move(to: CGPoint(x: rect.minX, y: y))
            context.addLine(to: CGPoint(x: rect.maxX, y: y))
        }
        context.strokePath()
    }
}

final class PaperPatternView: UIView {
    var paper: Paper = .white { didSet { if oldValue != paper { setNeedsDisplay() } } }
    var settings: PaperSettings = .default { didSet { if oldValue != settings { setNeedsDisplay() } } }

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
        guard let context = UIGraphicsGetCurrentContext() else { return }
        PaperRenderer.draw(
            pattern: settings.pattern,
            paper: paper,
            settings: settings,
            in: rect,
            bounds: bounds,
            context: context
        )
    }
}

struct PaperPatternPreview: View {
    let paper: Paper
    let pattern: PaperPattern
    var texture: PaperTexture = .none
    var textureStrength: Double = 0.7

    var body: some View {
        Canvas { context, size in
            let rect = CGRect(origin: .zero, size: size)
            context.fill(Path(rect), with: .color(Color(uiColor: paper.color)))
            let previewSettings = PaperSettings(pattern: pattern, spacingScale: 0.45, lineOpacity: 0.95,
                                                texture: texture, textureStrength: textureStrength)
            context.withCGContext { cgContext in
                PaperRenderer.draw(
                    pattern: pattern,
                    paper: paper,
                    settings: previewSettings,
                    in: rect,
                    bounds: rect,
                    context: cgContext
                )
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 8))
    }
}
