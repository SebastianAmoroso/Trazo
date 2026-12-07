import SwiftUI
import PencilKit
import UIKit

/// How much room the writing surface gives: a sheet that grows as you write, fixed-size pages,
/// or an infinite canvas that extends in every direction.
enum CanvasLayoutMode: String, Codable, CaseIterable, Identifiable {
    case sheet
    case pages
    case infinite

    var id: Self { self }

    var title: String {
        switch self {
        case .sheet: "Hoja continua"
        case .pages: "Páginas"
        case .infinite: "Lienzo infinito"
        }
    }

    var summary: String {
        switch self {
        case .sheet: "La hoja crece hacia abajo mientras escribes. Desliza con dos dedos para seguir."
        case .pages: "Añade, cambia o extiende las hojas desde el botón Páginas."
        case .infinite: "Espacio libre en todas las direcciones, como una pizarra. Muévete con dos dedos."
        }
    }

    var symbol: String {
        switch self {
        case .sheet: "scroll"
        case .pages: "doc.on.doc"
        case .infinite: "arrow.up.and.down.and.arrow.left.and.right"
        }
    }

    static let defaultsKey = "defaultCanvasMode"

    static var defaultForNewNotebooks: CanvasLayoutMode {
        UserDefaults.standard.string(forKey: defaultsKey).flatMap(CanvasLayoutMode.init(rawValue:)) ?? .sheet
    }
}

struct CanvasLayout: Equatable {
    var mode: CanvasLayoutMode = .sheet
    /// Bottom-right corner of everything on the page (ink, notes, images), in canvas points.
    var contentExtent: CGSize = .zero
    var pageHeight = CanvasLayout.pageSize.height

    /// A4 proportions at the width the app has always used for a page.
    static let pageSize = CGSize(width: 840, height: 1188)
    static let sheetMinimum = CGSize(width: 840, height: 1200)
    /// Where the infinite canvas keeps its content, leaving this much room above and to the left.
    static let infiniteOrigin = CGPoint(x: 20_000, y: 20_000)

    var pagedSize: CGSize {
        CGSize(width: Self.pageSize.width, height: pageHeight)
    }

    /// Size of the scrollable area in canvas points (before zoom).
    func contentSize(viewport: CGSize, zoom: CGFloat) -> CGSize {
        let visible = CGSize(width: viewport.width / zoom, height: viewport.height / zoom)
        switch mode {
        case .sheet:
            // Always leave most of a screen of blank paper below the last line.
            return CGSize(
                width: max(Self.sheetMinimum.width, visible.width, contentExtent.width + 40),
                height: max(Self.sheetMinimum.height, visible.height, contentExtent.height + visible.height * 0.75)
            )
        case .pages:
            return pagedSize
        case .infinite:
            return CGSize(
                width: max(Self.infiniteOrigin.x * 2, contentExtent.width + visible.width),
                height: max(Self.infiniteOrigin.y * 2, contentExtent.height + visible.height)
            )
        }
    }

    /// Scrollable desk in screen points. The extra bottom space clears the floating toolbar.
    static let edgeClearance = UIEdgeInsets(top: 96, left: 96, bottom: 144, right: 96)

    /// Preserve room to move in every direction, even when the whole page fits on screen.
    func contentInset(viewport: CGSize, zoom: CGFloat) -> UIEdgeInsets {
        guard mode != .infinite else { return .zero }
        let size = contentSize(viewport: viewport, zoom: zoom)
        let horizontal = max(0, (viewport.width - size.width * zoom) / 2)
        let vertical = max(0, (viewport.height - size.height * zoom) / 2)
        let extra = Self.edgeClearance
        return UIEdgeInsets(top: vertical + extra.top, left: horizontal + extra.left,
                            bottom: vertical + extra.bottom, right: horizontal + extra.right)
    }
}

/// Everything placed on a page, for sizing the canvas and shifting content between modes.
enum CanvasContent {
    @MainActor
    static func minimumPageHeight(drawings: some Sequence<PKDrawing>, notes: [CanvasTextNote],
                                  media: [CanvasMediaItem], tapes: [StudyTapeItem]) -> CGFloat {
        let content = bounds(drawings: drawings, notes: [], media: media)
        var bottom = CanvasLayout.pageSize.height
        if !content.isNull && content.maxY.isFinite { bottom = max(bottom, content.maxY) }

        if !notes.isEmpty {
            let label = UILabel()
            for note in notes {
                let textHeight = CanvasTextNoteView.measureText(of: note, with: label)
                let noteBottom = note.y + CanvasTextNoteView.topInset + textHeight + 2 * CanvasTextNoteView.padding
                if noteBottom.isFinite { bottom = max(bottom, noteBottom) }
            }
        }
        for tape in tapes {
            let tapeBottom = tape.y + tape.height
            if tapeBottom.isFinite { bottom = max(bottom, tapeBottom) }
        }
        return ceil(bottom)
    }

    static func bounds(drawings: some Sequence<PKDrawing>, notes: [CanvasTextNote], media: [CanvasMediaItem]) -> CGRect {
        var rect = CGRect.null
        for drawing in drawings where !drawing.strokes.isEmpty {
            let b = drawing.bounds
            if b.width.isFinite, b.height.isFinite, !b.isEmpty { rect = rect.union(b) }
        }
        for note in notes {
            rect = rect.union(CGRect(x: note.x, y: note.y, width: note.width, height: note.fontSize * 3))
        }
        for item in media {
            rect = rect.union(CGRect(x: item.x, y: item.y, width: item.width, height: item.height))
        }
        return rect
    }

    /// The shift that moves a page from `current` to the origin `mode` wants. Leaving the infinite
    /// canvas never pushes content off the top or left edge of the sheet.
    static func shift(from current: CGPoint, to mode: CanvasLayoutMode, contentBounds: CGRect) -> CGVector {
        let target = mode == .infinite ? CanvasLayout.infiniteOrigin : .zero
        var dx = target.x - current.x
        var dy = target.y - current.y
        if !contentBounds.isNull {
            let margin: CGFloat = 24
            dx = max(dx, margin - contentBounds.minX)
            dy = max(dy, margin - contentBounds.minY)
        }
        return CGVector(dx: dx, dy: dy)
    }
}

enum CanvasDeskAppearance: String, CaseIterable, Identifiable {
    case automatic, dark, custom

    var id: Self { self }

    var title: String {
        switch self {
        case .automatic: "Automático"
        case .dark: "Oscuro"
        case .custom: "Personalizado"
        }
    }

    static let defaultCustomHex = "#24262C"
    private static let lightColor = UIColor(red: 0.87, green: 0.88, blue: 0.90, alpha: 1)
    private static let darkColor = UIColor(white: 0.05, alpha: 1)

    func color(for paper: Paper, scheme: ColorScheme, customHex: String) -> UIColor {
        switch self {
        case .automatic: paper.isDark || scheme == .dark ? Self.darkColor : Self.lightColor
        case .dark: Self.darkColor
        case .custom: UIColor(hex: customHex) ?? Self.darkColor
        }
    }
}

/// Paints the page or sheet and the desk visible around it.
enum CanvasPaperPainter {
    /// `context` draws in canvas points; `visible` is the region to cover.
    static func paint(
        visible: CGRect,
        layout: CanvasLayout,
        canvasSize: CGSize,
        paper: Paper,
        settings: PaperSettings,
        deskColor: UIColor,
        context: CGContext
    ) {
        switch layout.mode {
        case .pages, .sheet:
            context.setFillColor(deskColor.cgColor)
            context.fill(visible)
            let page = CGRect(origin: .zero, size: canvasSize)
            let visiblePaper = visible.intersection(page)
            guard !visiblePaper.isEmpty else { return }
            context.saveGState()
            if layout.mode == .pages {
                context.setShadow(offset: CGSize(width: 0, height: 2), blur: 12,
                                  color: UIColor.black.withAlphaComponent(paper.isDark ? 0.6 : 0.16).cgColor)
            }
            context.setFillColor(paper.color.cgColor)
            context.fill(page)
            context.restoreGState()
            context.saveGState()
            context.clip(to: page)
            PaperRenderer.draw(pattern: settings.pattern, paper: paper, settings: settings,
                               in: visiblePaper, bounds: page, context: context)
            context.restoreGState()
        case .infinite:
            context.setFillColor(paper.color.cgColor)
            context.fill(visible)
            PaperRenderer.draw(pattern: settings.pattern, paper: paper, settings: settings,
                               in: visible, bounds: CGRect(origin: .zero, size: canvasSize), context: context)
        }
    }
}

/// Screen-sized view that paints only the paper currently on screen, so a canvas thousands of
/// points tall never needs a backing store of that size.
final class CanvasPaperView: UIView {
    private var paper: Paper = .white
    private var settings: PaperSettings = .default
    private var deskColor: UIColor = .clear
    private var layout = CanvasLayout()
    private var canvasSize: CGSize = .zero
    private var contentOffset: CGPoint = .zero
    private var zoom: CGFloat = 1

    override init(frame: CGRect) {
        super.init(frame: frame)
        isOpaque = true
        isUserInteractionEnabled = false
        contentMode = .redraw
        layer.drawsAsynchronously = true
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func update(paper: Paper, settings: PaperSettings, deskColor: UIColor, layout: CanvasLayout,
                canvasSize: CGSize, contentOffset: CGPoint, zoom: CGFloat) {
        guard paper != self.paper || settings != self.settings || deskColor != self.deskColor || layout != self.layout
                || canvasSize != self.canvasSize || contentOffset != self.contentOffset || zoom != self.zoom
        else { return }
        self.paper = paper
        self.settings = settings
        self.deskColor = deskColor
        self.layout = layout
        self.canvasSize = canvasSize
        self.contentOffset = contentOffset
        self.zoom = zoom
        setNeedsDisplay()
    }

    override func draw(_ rect: CGRect) {
        guard let context = UIGraphicsGetCurrentContext(), zoom > 0 else { return }
        context.translateBy(x: -contentOffset.x, y: -contentOffset.y)
        context.scaleBy(x: zoom, y: zoom)
        let visible = CGRect(
            x: (rect.minX + contentOffset.x) / zoom,
            y: (rect.minY + contentOffset.y) / zoom,
            width: rect.width / zoom,
            height: rect.height / zoom
        )
        CanvasPaperPainter.paint(visible: visible, layout: layout, canvasSize: canvasSize,
                                 paper: paper, settings: settings, deskColor: deskColor, context: context)
    }
}
