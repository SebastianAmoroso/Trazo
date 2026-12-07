import Foundation
import PencilKit
import Vision
import UIKit

enum HandwritingSearch {
    /// Recognizes handwritten text from a list of visible drawings using Vision.
    static func recognizeText(in drawings: [PKDrawing]) async -> String {
        let nonEmpty = drawings.filter { !$0.strokes.isEmpty }
        guard !nonEmpty.isEmpty else { return "" }

        var union = CGRect.null
        for d in nonEmpty {
            union = union.union(d.bounds)
        }
        guard !union.isNull, union.width.isFinite, union.height.isFinite,
              union.width > 4, union.height > 4 else { return "" }

        let renderRect = union.insetBy(dx: -24, dy: -24)
        let maxDim: CGFloat = 1800
        let scale = min(2.0, maxDim / max(renderRect.width, renderRect.height))
        let renderer = UIGraphicsImageRenderer(size: renderRect.size, format: {
            let f = UIGraphicsImageRendererFormat()
            f.scale = scale
            return f
        }())

        let image = renderer.image { ctx in
            UIColor.white.setFill()
            ctx.fill(CGRect(origin: .zero, size: renderRect.size))
            for d in nonEmpty {
                let ink = d.image(from: renderRect, scale: scale)
                ink.draw(in: CGRect(origin: .zero, size: renderRect.size))
            }
        }

        guard let cgImage = image.cgImage else { return "" }

        return await Task.detached(priority: .utility) {
            let request = VNRecognizeTextRequest()
            request.recognitionLevel = .accurate
            request.usesLanguageCorrection = true
            request.recognitionLanguages = ["es-ES", "en-US"]
            let handler = VNImageRequestHandler(cgImage: cgImage, options: [:])
            try? handler.perform([request])
            let strings = request.results?.compactMap { $0.topCandidates(1).first?.string } ?? []
            return strings.joined(separator: " ")
        }.value
    }
}
