import SwiftUI
import UIKit
import PencilKit

enum Paper: String, CaseIterable, Identifiable, Codable {
    case white, ivory, blueprint, charcoal

    var id: Self { self }

    var title: String {
        switch self {
        case .white: "Blanco"
        case .ivory: "Crema"
        case .blueprint: "Gris"
        case .charcoal: "Grafito"
        }
    }

    var color: UIColor {
        switch self {
        case .white: .white
        case .ivory: UIColor(red: 0.98, green: 0.97, blue: 0.94, alpha: 1)
        case .blueprint: UIColor(red: 0.95, green: 0.95, blue: 0.97, alpha: 1)
        case .charcoal: UIColor(red: 0.11, green: 0.11, blue: 0.12, alpha: 1)
        }
    }

    var isDark: Bool {
        self == .charcoal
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
        case .charcoal:
            return UIColor(white: 0.85, alpha: alpha * 0.35)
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
        case .charcoal:
            return UIColor(white: 0.92, alpha: alpha * 0.48)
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

struct PaperSettings: Codable, Equatable {
    var pattern: PaperPattern = .blank
    var spacingScale: Double = 1.0
    var lineOpacity: Double = 0.75

    static let `default` = PaperSettings()
}

extension PaperSettings {
    init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        pattern = (try? values.decode(PaperPattern.self, forKey: .pattern)) ?? .blank
        spacingScale = (try? values.decode(Double.self, forKey: .spacingScale)) ?? 1
        lineOpacity = (try? values.decode(Double.self, forKey: .lineOpacity)) ?? 0.75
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

    var body: some View {
        Canvas { context, size in
            let rect = CGRect(origin: .zero, size: size)
            context.fill(Path(rect), with: .color(Color(uiColor: paper.color)))
            let previewSettings = PaperSettings(pattern: pattern, spacingScale: 0.45, lineOpacity: 0.95)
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
