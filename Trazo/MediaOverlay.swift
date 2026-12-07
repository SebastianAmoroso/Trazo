import SwiftUI
import PDFKit
import UIKit

enum PDFImporterHelper {
    static func renderPages(from url: URL, maxPages: Int = 8) -> [UIImage] {
        let accessed = url.startAccessingSecurityScopedResource()
        defer { if accessed { url.stopAccessingSecurityScopedResource() } }
        guard let document = PDFDocument(url: url) else { return [] }
        let count = min(document.pageCount, maxPages)
        var images: [UIImage] = []
        for i in 0..<count {
            guard let page = document.page(at: i) else { continue }
            let bounds = page.bounds(for: .mediaBox)
            let targetWidth: CGFloat = 760
            let scale = targetWidth / max(1, bounds.width)
            let size = CGSize(width: bounds.width * scale, height: bounds.height * scale)
            let renderer = UIGraphicsImageRenderer(size: size)
            let img = renderer.image { ctx in
                UIColor.white.setFill()
                ctx.fill(CGRect(origin: .zero, size: size))
                ctx.cgContext.translateBy(x: 0, y: size.height)
                ctx.cgContext.scaleBy(x: scale, y: -scale)
                page.draw(with: .mediaBox, to: ctx.cgContext)
            }
            images.append(img)
        }
        return images
    }
}

struct MediaOverlay: View {
    @Binding var items: [CanvasMediaItem]
    let store: NotebookStore
    let contentOffset: CGPoint
    let zoomScale: CGFloat
    let onCommit: () -> Void

    @State private var selectedID: UUID?

    var body: some View {
        ZStack(alignment: .topLeading) {
            ForEach($items) { $item in
                if let uiImage = store.loadMediaImage(item.filename) {
                    MediaCard(
                        item: $item,
                        image: uiImage,
                        contentOffset: contentOffset,
                        zoomScale: zoomScale,
                        isSelected: selectedID == item.id,
                        onSelect: { selectedID = selectedID == item.id ? nil : item.id },
                        onDelete: {
                            items.removeAll { $0.id == item.id }
                            onCommit()
                        },
                        onDragEnd: { dx, dy in
                            item.x = max(0, item.x + dx / zoomScale)
                            item.y = max(0, item.y + dy / zoomScale)
                            onCommit()
                        }
                    )
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .allowsHitTesting(!items.isEmpty)
    }
}

private struct MediaCard: View {
    @Binding var item: CanvasMediaItem
    let image: UIImage
    let contentOffset: CGPoint
    let zoomScale: CGFloat
    let isSelected: Bool
    let onSelect: () -> Void
    let onDelete: () -> Void
    let onDragEnd: (CGFloat, CGFloat) -> Void

    @State private var dragOffset: CGSize = .zero

    var body: some View {
        let w = item.width * zoomScale
        let h = item.height * zoomScale
        let screenX = item.x * zoomScale - contentOffset.x
        let screenY = item.y * zoomScale - contentOffset.y

        ZStack(alignment: .topTrailing) {
            Image(uiImage: image)
                .resizable()
                .scaledToFit()
                .frame(width: w, height: h)
                .opacity(item.opacity)
                .overlay {
                    if isSelected {
                        RoundedRectangle(cornerRadius: 6)
                            .strokeBorder(TrazoTheme.accentColor, style: StrokeStyle(lineWidth: 1.5, dash: [5, 3]))
                    }
                }
                .onTapGesture(perform: onSelect)

            if isSelected {
                Button(role: .destructive, action: onDelete) {
                    Image(systemName: "xmark.circle.fill")
                        .font(.title3)
                        .foregroundStyle(.white, .red)
                }
                .offset(x: 8, y: -8)
            }
        }
        .offset(dragOffset)
        .position(x: screenX + w / 2, y: screenY + h / 2)
        .gesture(
            DragGesture()
                .onChanged { value in
                    if isSelected { dragOffset = value.translation }
                }
                .onEnded { value in
                    if isSelected {
                        onDragEnd(value.translation.width, value.translation.height)
                        dragOffset = .zero
                    }
                }
        )
    }
}
