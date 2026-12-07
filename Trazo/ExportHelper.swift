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
        textNotes: [CanvasTextNote]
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
        return CGSize(width: ceil(maxX), height: ceil(maxY))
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
        size: CGSize? = nil
    ) -> UIImage {
        let size = size ?? canvasSize(layers: layers, drawings: drawings, textNotes: textNotes)
        let rect = CGRect(origin: .zero, size: size)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 2.0
        let renderer = UIGraphicsImageRenderer(size: size, format: format)

        return renderer.image { ctx in
            let cg = ctx.cgContext
            paper.color.setFill()
            cg.fill(rect)

            PaperRenderer.draw(
                pattern: settings.pattern,
                paper: paper,
                settings: settings,
                in: rect,
                bounds: rect,
                context: cg
            )

            // Draw layers from bottom to top (reversed since index 0 is top)
            for layer in layers.reversed() where layer.isVisible {
                guard let drawing = drawings[layer.id], !drawing.strokes.isEmpty else { continue }
                let img = drawing.image(from: rect, scale: 2.0)
                img.draw(in: rect, blendMode: .normal, alpha: CGFloat(layer.opacity))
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
        size: CGSize? = nil
    ) -> Data {
        let size = size ?? canvasSize(layers: layers, drawings: drawings, textNotes: textNotes)
        let rect = CGRect(origin: .zero, size: size)
        let renderer = UIGraphicsPDFRenderer(bounds: rect)
        return renderer.pdfData { ctx in
            ctx.beginPage()
            let image = renderImage(
                paper: paper,
                settings: settings,
                layers: layers,
                drawings: drawings,
                textNotes: textNotes,
                size: size
            )
            image.draw(in: rect)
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
}
