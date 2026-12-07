import SwiftUI
import PencilKit

struct NotebookThumbnail: View {
    let notebook: Notebook
    let store: NotebookStore
    @State private var ink: UIImage?

    var body: some View {
        PaperPatternPreview(paper: notebook.paper ?? .white, pattern: (notebook.paperSettings ?? .default).pattern)
            .overlay {
                if let ink {
                    Image(uiImage: ink)
                        .resizable()
                        .scaledToFit()
                }
            }
            .frame(width: 42, height: 50)
            .clipShape(RoundedRectangle(cornerRadius: 7))
            .overlay { RoundedRectangle(cornerRadius: 7).strokeBorder(.primary.opacity(0.16)) }
            .accessibilityHidden(true)
            .task(id: notebook.id) {
                let preview = await store.inkThumbnail(for: notebook.id)
                if !Task.isCancelled {
                    ink = preview
                }
            }
    }
}

struct ThumbnailLayer: Sendable {
    enum Content: Sendable {
        case drawing(PKDrawing)
        case file(URL)

        func load() -> PKDrawing? {
            switch self {
            case .drawing(let drawing):
                return drawing
            case .file(let url):
                guard let data = try? Data(contentsOf: url, options: .mappedIfSafe) else { return nil }
                return try? PKDrawing(data: data)
            }
        }
    }

    let content: Content
    var opacity: CGFloat = 1
}

@MainActor
final class NotebookThumbnails {
    private let cache = NSCache<NSUUID, UIImage>()
    private let renderer = NotebookThumbnailRenderer()
    private var revisions: [UUID: Int] = [:]

    init() {
        cache.countLimit = 32
        cache.totalCostLimit = 900_000
    }

    func invalidate(_ id: UUID) {
        revisions[id, default: 0] += 1
        cache.removeObject(forKey: id as NSUUID)
    }

    func image(for id: UUID, layers: [ThumbnailLayer]) async -> UIImage? {
        let key = id as NSUUID
        if let image = cache.object(forKey: key) {
            return image
        }

        let revision = revisions[id, default: 0]
        guard let image = await renderer.render(layers),
              !Task.isCancelled, revisions[id, default: 0] == revision else { return nil }

        if let backing = image.cgImage {
            cache.setObject(image, forKey: key, cost: backing.bytesPerRow * backing.height)
        }
        return image
    }
}

private actor NotebookThumbnailRenderer {
    private let size = CGSize(width: 42, height: 50)

    func render(_ layers: [ThumbnailLayer]) -> UIImage? {
        guard !Task.isCancelled else { return nil }
        return autoreleasepool {
            let drawings = layers.compactMap { layer -> (PKDrawing, CGFloat)? in
                guard layer.opacity > 0, let drawing = layer.content.load(),
                      !drawing.bounds.isEmpty else { return nil }
                return (drawing, layer.opacity)
            }
            let bounds = drawings.reduce(CGRect.null) { $0.union($1.0.bounds) }
            guard !bounds.isEmpty, bounds.width.isFinite, bounds.height.isFinite,
                  bounds.midX.isFinite, bounds.midY.isFinite, !Task.isCancelled else { return nil }

            let aspect = size.width / size.height
            let captureWidth = max(84, bounds.width * 1.17, bounds.height * 1.17 * aspect)
            let captureHeight = captureWidth / aspect
            let crop = CGRect(x: bounds.midX - captureWidth / 2, y: bounds.midY - captureHeight / 2,
                              width: captureWidth, height: captureHeight)

            let format = UIGraphicsImageRendererFormat()
            format.scale = 2
            format.opaque = false
            let bitmap = UIGraphicsImageRenderer(size: size, format: format)
            let destination = CGRect(origin: .zero, size: size)
            return bitmap.image { _ in
                // The writing surface uses light-mode ink colors even on dark paper.
                UITraitCollection(userInterfaceStyle: .light).performAsCurrent {
                    for (drawing, opacity) in drawings {
                        drawing.image(from: crop, scale: size.width * format.scale / crop.width)
                            .draw(in: destination, blendMode: .normal, alpha: opacity)
                    }
                }
            }
        }
    }
}
