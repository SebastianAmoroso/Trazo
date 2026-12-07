import SwiftUI
import PencilKit

struct NotebookThumbnail: View {
    let notebook: Notebook
    let store: NotebookStore
    var cornerRadius: CGFloat = 12
    @State private var ink: UIImage?

    var body: some View {
        Group {
            if let coverHex = notebook.coverColorHex, let coverColor = UIColor(hex: coverHex) {
                coverPreview(color: Color(uiColor: coverColor))
                    .overlay(alignment: .topTrailing) {
                        paperAndInk
                            .frame(width: 28, height: 34)
                            .clipShape(RoundedRectangle(cornerRadius: 4))
                            .padding(4)
                    }
            } else {
                paperAndInk
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: cornerRadius))
        .overlay {
            RoundedRectangle(cornerRadius: cornerRadius)
                .strokeBorder(.primary.opacity(0.14), lineWidth: 1)
        }
        .shadow(color: .black.opacity(0.08), radius: 5, y: 2)
        .accessibilityHidden(true)
        .task(id: notebook.id) {
            let preview = await store.inkThumbnail(for: notebook.id)
            if !Task.isCancelled { ink = preview }
        }
    }

    private var paperAndInk: some View {
        let settings = notebook.paperSettings ?? .default
        return PaperPatternPreview(paper: notebook.paper ?? .white, pattern: settings.pattern,
                                   texture: settings.texture, textureStrength: settings.textureStrength)
            .overlay {
                if let bitmap = ink?.cgImage {
                    Image(decorative: bitmap, scale: ink?.scale ?? 1)
                        .resizable()
                        .scaledToFit()
                }
            }
    }

    private func coverPreview(color: Color) -> some View {
        ZStack(alignment: .leading) {
            LinearGradient(
                colors: [color, color.opacity(0.84)],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
            // Subtle notebook spine
            Rectangle()
                .fill(.black.opacity(0.16))
                .frame(width: 10)
            Rectangle()
                .fill(.white.opacity(0.20))
                .frame(width: 1.5)
                .padding(.leading, 10)

            VStack(alignment: .leading, spacing: 6) {
                Spacer()
                Text(notebook.title)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.white)
                    .lineLimit(2)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 5)
                    .background(.black.opacity(0.22), in: RoundedRectangle(cornerRadius: 6))
            }
            .padding(12)
            .padding(.leading, 8)
        }
    }
}

struct PageThumbnailView: View {
    let notebookID: UUID
    let pageID: UUID
    let paper: Paper
    let pattern: PaperPattern
    let store: NotebookStore
    @State private var ink: UIImage?

    var body: some View {
        PaperPatternPreview(paper: paper, pattern: pattern)
            .overlay {
                if let bitmap = ink?.cgImage {
                    Image(decorative: bitmap, scale: ink?.scale ?? 1)
                        .resizable()
                        .scaledToFit()
                }
            }
            .frame(width: 38, height: 48)
            .clipShape(RoundedRectangle(cornerRadius: 6))
            .overlay {
                RoundedRectangle(cornerRadius: 6)
                    .strokeBorder(.primary.opacity(0.16), lineWidth: 1)
            }
            .accessibilityHidden(true)
            .task(id: pageID) {
                let preview = await store.pageInkThumbnail(for: notebookID, pageID: pageID)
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
            format.preferredRange = .standard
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
