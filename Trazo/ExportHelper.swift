import SwiftUI
import PencilKit
import UIKit

enum ExportHelper {
    static let defaultCanvasSize = CGSize(width: 840, height: 1200)
    private static let contentMargin: CGFloat = 40

    /// The page grows past the default size to include every visible stroke and note,
    /// so wide iPad canvases are not cropped on export.
    static func canvasSize(
        layers: [CanvasLayer],
        drawings: [UUID: PKDrawing],
        textNotes: [CanvasTextNote],
        mediaItems: [CanvasMediaItem] = []
    ) -> CGSize {
        var maxX = defaultCanvasSize.width
        var maxY = defaultCanvasSize.height
        for layer in layers where layer.isVisible {
            guard let drawing = drawings[layer.id], !drawing.strokes.isEmpty else { continue }
            maxX = max(maxX, drawing.bounds.maxX + contentMargin)
            maxY = max(maxY, drawing.bounds.maxY + contentMargin)
        }
        for note in textNotes {
            maxX = max(maxX, note.x + note.width + contentMargin)
            maxY = max(maxY, note.y + note.fontSize * 3 + contentMargin)
        }
        for item in mediaItems {
            maxX = max(maxX, item.x + item.width + contentMargin)
            maxY = max(maxY, item.y + item.height + contentMargin)
        }
        return CGSize(width: ceil(maxX), height: ceil(maxY))
    }

    /// The part of the canvas to export for a canvas mode: the page itself, the sheet from its top,
    /// or (on the infinite canvas) just the area around what was drawn.
    static func exportRect(
        layout: CanvasLayout,
        layers: [CanvasLayer],
        drawings: [UUID: PKDrawing],
        textNotes: [CanvasTextNote],
        mediaItems: [CanvasMediaItem]
    ) -> CGRect {
        switch layout.mode {
        case .pages:
            return CGRect(origin: .zero, size: CanvasLayout.pageSize)
        case .sheet:
            return CGRect(origin: .zero, size: canvasSize(layers: layers, drawings: drawings, textNotes: textNotes, mediaItems: mediaItems))
        case .infinite:
            let visible = layers.filter(\.isVisible).compactMap { drawings[$0.id] }
            let content = CanvasContent.bounds(drawings: visible, notes: textNotes, media: mediaItems)
            if content.isNull {
                return CGRect(origin: CanvasLayout.infiniteOrigin, size: defaultCanvasSize)
            }
            return content.insetBy(dx: -contentMargin, dy: -contentMargin).integral
        }
    }

    /// Writes the PDF to a fresh temporary folder under a name that is safe for the file system.
    static func writePDF(_ data: Data, title: String) throws -> URL {
        let invalid = CharacterSet(charactersIn: "/\\:?%*|\"<>").union(.newlines).union(.controlCharacters)
        var name = title.components(separatedBy: invalid).joined(separator: "-")
            .trimmingCharacters(in: .whitespaces.union(CharacterSet(charactersIn: ".")))
        if name.isEmpty { name = "Cuaderno" }
        let folder = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString, directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let url = folder.appending(path: "\(name.prefix(120)).pdf")
        try data.write(to: url, options: .atomic)
        return url
    }

    static func renderImage(
        paper: Paper,
        settings: PaperSettings,
        layers: [CanvasLayer],
        drawings: [UUID: PKDrawing],
        textNotes: [CanvasTextNote],
        mediaItems: [CanvasMediaItem] = [],
        loadMedia: ((String) -> UIImage?)? = nil,
        size: CGSize? = nil,
        region: CGRect? = nil,
        scale: CGFloat = 2.0
    ) -> UIImage {
        let rect = region ?? CGRect(origin: .zero, size: size ?? canvasSize(layers: layers, drawings: drawings, textNotes: textNotes, mediaItems: mediaItems))
        let format = UIGraphicsImageRendererFormat()
        // Keep very large exports within memory.
        format.preferredRange = .standard
        format.scale = min(scale, sqrt(4_000_000 / max(1, rect.width * rect.height)),
                           4096 / max(1, rect.width, rect.height))
        let renderer = UIGraphicsImageRenderer(size: rect.size, format: format)
        let imageScale = format.scale

        return renderer.image { ctx in
            let cg = ctx.cgContext
            cg.translateBy(x: -rect.minX, y: -rect.minY)
            paper.color.setFill()
            cg.fill(rect)

            PaperRenderer.draw(
                pattern: settings.pattern,
                paper: paper,
                settings: settings,
                in: rect,
                bounds: CGRect(x: 0, y: 0, width: rect.maxX, height: rect.maxY),
                context: cg
            )

            // Draw imported images / PDFs / ColorDrop fills
            if let loadMedia {
                for item in mediaItems {
                    guard let mediaImg = loadMedia(item.filename) else { continue }
                    let itemRect = CGRect(x: item.x, y: item.y, width: item.width, height: item.height)
                    mediaImg.draw(in: itemRect, blendMode: .normal, alpha: CGFloat(item.opacity))
                }
            }

            // Draw layers from bottom to top (reversed since index 0 is top)
            for layer in layers.reversed() where layer.isVisible {
                guard let drawing = drawings[layer.id], !drawing.strokes.isEmpty else { continue }
                let img = drawing.image(from: rect, scale: imageScale)
                img.draw(in: rect, blendMode: layer.blendMode.cgBlendMode, alpha: CGFloat(layer.opacity))
            }

            // Draw text notes
            for note in textNotes {
                let noteRect = CGRect(x: note.x, y: note.y, width: note.width, height: 400)
                let attrs: [NSAttributedString.Key: Any] = [
                    .font: UIFont.systemFont(ofSize: CGFloat(note.fontSize), weight: .regular),
                    .foregroundColor: UIColor(hex: note.colorHex) ?? (paper.isDark ? .white : .black)
                ]
                NSString(string: note.text).draw(with: noteRect, options: .usesLineFragmentOrigin, attributes: attrs, context: nil)
            }
        }
    }

    static func renderPDF(
        paper: Paper,
        settings: PaperSettings,
        layers: [CanvasLayer],
        drawings: [UUID: PKDrawing],
        textNotes: [CanvasTextNote],
        mediaItems: [CanvasMediaItem] = [],
        loadMedia: ((String) -> UIImage?)? = nil,
        size: CGSize? = nil,
        region: CGRect? = nil
    ) -> Data {
        let region = region ?? CGRect(origin: .zero, size: size ?? canvasSize(layers: layers, drawings: drawings, textNotes: textNotes, mediaItems: mediaItems))
        return renderPDF(
            pages: [PageContent(layers: layers, drawings: drawings, textNotes: textNotes, mediaItems: mediaItems, region: region)],
            paper: paper,
            settings: settings,
            loadMedia: loadMedia
        )
    }

    struct PageContent {
        var layers: [CanvasLayer]
        var drawings: [UUID: PKDrawing]
        var textNotes: [CanvasTextNote]
        var mediaItems: [CanvasMediaItem] = []
        var region: CGRect
    }

    /// One PDF page per entry, each sized to its own region.
    static func renderPDF(
        pages: [PageContent],
        paper: Paper,
        settings: PaperSettings,
        loadMedia: ((String) -> UIImage?)? = nil
    ) -> Data {
        let first = pages.first.map { CGRect(origin: .zero, size: $0.region.size) } ?? CGRect(origin: .zero, size: defaultCanvasSize)
        let renderer = UIGraphicsPDFRenderer(bounds: first)
        return renderer.pdfData { ctx in
            for page in pages {
                let bounds = CGRect(origin: .zero, size: page.region.size)
                ctx.beginPage(withBounds: bounds, pageInfo: [:])
                let image = renderImage(
                    paper: paper,
                    settings: settings,
                    layers: page.layers,
                    drawings: page.drawings,
                    textNotes: page.textNotes,
                    mediaItems: page.mediaItems,
                    loadMedia: loadMedia,
                    region: page.region
                )
                image.draw(in: bounds)
            }
        }
    }
}

struct ShareSheet: UIViewControllerRepresentable {
    let items: [Any]

    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: items, applicationActivities: nil)
    }

    func updateUIViewController(_ uiViewController: UIActivityViewController, context: Context) {}
}

extension UIColor {
    convenience init?(hex: String) {
        var cleaned = hex.trimmingCharacters(in: .whitespacesAndNewlines)
        if cleaned.hasPrefix("#") { cleaned.removeFirst() }
        guard cleaned.count == 6, let value = UInt64(cleaned, radix: 16) else { return nil }
        self.init(
            red: CGFloat((value & 0xFF0000) >> 16) / 255.0,
            green: CGFloat((value & 0x00FF00) >> 8) / 255.0,
            blue: CGFloat(value & 0x0000FF) / 255.0,
            alpha: 1.0
        )
    }

    var hexString: String {
        var r: CGFloat = 0
        var g: CGFloat = 0
        var b: CGFloat = 0
        var a: CGFloat = 0
        let srgb = resolvedColor(with: UITraitCollection(userInterfaceStyle: .light))
        if srgb.getRed(&r, green: &g, blue: &b, alpha: &a) {
            let ri = Int((max(0, min(1, r)) * 255).rounded())
            let gi = Int((max(0, min(1, g)) * 255).rounded())
            let bi = Int((max(0, min(1, b)) * 255).rounded())
            return String(format: "#%02X%02X%02X", ri, gi, bi)
        }
        return "#1C1C1C"
    }
}
