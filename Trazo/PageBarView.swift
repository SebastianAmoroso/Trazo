import SwiftUI

struct PageBarView: View {
    let notebookID: UUID
    let paper: Paper
    let pattern: PaperPattern
    let store: NotebookStore
    let pages: [NotebookPage]
    let activePageID: UUID
    let onSelect: (UUID) -> Void
    let onAdd: () -> Void
    var onResize: (() -> Void)? = nil
    let onDuplicate: (UUID) -> Void
    var onToggleBookmark: ((UUID) -> Void)? = nil
    var onMove: ((UUID, Int) -> Void)? = nil
    let onDelete: (UUID) -> Void
    let onClose: () -> Void

    @State private var onlyBookmarked = false

    private var hasBookmarks: Bool {
        pages.contains { $0.isBookmarked == true }
    }

    private var displayedPages: [(offset: Int, element: NotebookPage)] {
        let enumerated = Array(pages.enumerated())
        if onlyBookmarked && hasBookmarks {
            return enumerated.filter { $0.element.isBookmarked == true }
        }
        return enumerated
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Páginas (\(pages.count))")
                    .font(.subheadline.weight(.semibold))
                Spacer()
                if hasBookmarks {
                    Button {
                        onlyBookmarked.toggle()
                    } label: {
                        Image(systemName: onlyBookmarked ? "bookmark.fill" : "bookmark")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(onlyBookmarked ? TrazoTheme.accentColor : .secondary)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Filtrar páginas marcadas")
                }
                Button(action: onAdd) {
                    Label("Nueva página", systemImage: "plus")
                        .font(.caption.weight(.semibold))
                }
                Button(action: onClose) {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundStyle(.secondary)
                        .font(.title3)
                }
                .buttonStyle(.plain)
            }

            if let onResize {
                Button(action: onResize) {
                    Label("Ajustar altura de la hoja", systemImage: "arrow.up.and.down")
                }
                .accessibilityHint("Muestra el tirador para ajustar la altura")
            }

            ScrollView {
                LazyVStack(spacing: 6) {
                    ForEach(displayedPages, id: \.element.id) { idx, page in
                        let isSelected = page.id == activePageID
                        let isBookmarked = page.isBookmarked == true
                        HStack(spacing: 8) {
                            Button {
                                onSelect(page.id)
                                onClose()
                            } label: {
                                HStack(spacing: 10) {
                                    PageThumbnailView(
                                        notebookID: notebookID,
                                        pageID: page.id,
                                        paper: paper,
                                        pattern: pattern,
                                        store: store
                                    )
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text("Página \(idx + 1)")
                                            .font(.subheadline.weight(isSelected ? .semibold : .regular))
                                            .foregroundStyle(.primary)
                                        if isSelected {
                                            Text("Actual")
                                                .font(.caption2)
                                                .foregroundStyle(TrazoTheme.accentColor)
                                        }
                                    }
                                    Spacer()
                                }
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)

                            if let onToggleBookmark {
                                Button {
                                    onToggleBookmark(page.id)
                                } label: {
                                    Image(systemName: isBookmarked ? "bookmark.fill" : "bookmark")
                                        .font(.caption)
                                        .foregroundStyle(isBookmarked ? TrazoTheme.accentColor : .secondary)
                                        .frame(width: 28, height: 28)
                                        .contentShape(Rectangle())
                                }
                                .buttonStyle(.plain)
                                .accessibilityLabel(isBookmarked ? "Quitar marcador" : "Marcar página")
                            }

                            Menu {
                                if let onMove {
                                    if idx > 0 {
                                        Button {
                                            onMove(page.id, -1)
                                        } label: {
                                            Label("Mover arriba", systemImage: "arrow.up")
                                        }
                                    }
                                    if idx < pages.count - 1 {
                                        Button {
                                            onMove(page.id, 1)
                                        } label: {
                                            Label("Mover abajo", systemImage: "arrow.down")
                                        }
                                    }
                                }
                                Button {
                                    onDuplicate(page.id)
                                } label: {
                                    Label("Duplicar página", systemImage: "plus.square.on.square")
                                }
                                if pages.count > 1 {
                                    Button(role: .destructive) {
                                        onDelete(page.id)
                                    } label: {
                                        Label("Eliminar página", systemImage: "trash")
                                    }
                                }
                            } label: {
                                Image(systemName: "ellipsis.circle")
                                    .foregroundStyle(.secondary)
                                    .frame(width: 30, height: 30)
                                    .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                        }
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(
                            isSelected ? TrazoTheme.accentColor.opacity(0.14) : Color.primary.opacity(0.04),
                            in: RoundedRectangle(cornerRadius: 10)
                        )
                        .overlay {
                            RoundedRectangle(cornerRadius: 10)
                                .strokeBorder(isSelected ? TrazoTheme.accentColor : .clear, lineWidth: 1.5)
                        }
                    }
                }
            }
            .frame(height: pages.count <= 4 ? nil : 240)
        }
        .padding(14)
        .frame(minWidth: 260, idealWidth: 295, maxWidth: 320)
    }
}

struct PageResizeOverlay: View {
    @Binding var height: CGFloat
    let minimumHeight: CGFloat
    let viewportOffset: CGPoint
    let zoom: CGFloat
    let onDragEnd: () -> Void
    let onCancel: () -> Void
    let onConfirm: () -> Void

    @State private var dragOrigin: CGFloat?
    @GestureState private var isDragging = false

    private var formattedHeight: String {
        Double(height).formatted(.number.precision(.fractionLength(0)))
    }

    var body: some View {
        GeometryReader { viewport in
            let viewportWidth = viewport.size.width
            let left = min(viewportWidth, max(0, -viewportOffset.x))
            let right = max(0, min(viewportWidth, CanvasLayout.pageSize.width * zoom - viewportOffset.x))
            let edgeY = height * zoom - viewportOffset.y
            let handleY = min(max(24, edgeY), max(24, viewport.size.height - 24))
            let handleX = min(max(56, (left + right) / 2), max(56, viewportWidth - 56))

            if edgeY >= 0 && edgeY <= viewport.size.height && right > left {
                Rectangle()
                    .fill(TrazoTheme.accentColor.opacity(0.7))
                    .frame(width: right - left, height: 1)
                    .position(x: (left + right) / 2, y: edgeY)
                    .allowsHitTesting(false)
            }

            HStack(spacing: 7) {
                Image(systemName: "arrow.up.and.down")
                Image(systemName: "line.3.horizontal")
            }
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(TrazoTheme.accentColor)
            .frame(width: 104, height: 44)
            .trazoGlass(Capsule(), surface: .control)
            .contentShape(Capsule())
            .scaleEffect(isDragging ? 1.06 : 1)
            .gesture(drag)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Altura de la hoja")
            .accessibilityValue("\(formattedHeight) puntos")
            .accessibilityAdjustableAction { direction in
                switch direction {
                case .increment: height += 48
                case .decrement: height = max(minimumHeight, height - 48)
                @unknown default: return
                }
                onDragEnd()
            }
            .position(x: handleX, y: handleY)

            HStack(spacing: 16) {
                Button("Cancelar", action: onCancel)
                    .foregroundStyle(.secondary)
                Text("\(formattedHeight) pt")
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(.secondary)
                    .accessibilityIdentifier("pageResizeHeight")
                Button("Listo", action: onConfirm)
                    .fontWeight(.semibold)
            }
            .buttonStyle(.plain)
            .padding(.horizontal, 16)
            .frame(height: 44)
            .trazoGlass(Capsule())
            .frame(maxWidth: .infinity)
            .padding(.top, 12)
        }
        .onChange(of: isDragging) { dragging in
            if !dragging { dragOrigin = nil }
        }
    }

    private var drag: some Gesture {
        DragGesture(minimumDistance: 2, coordinateSpace: .global)
            .updating($isDragging) { _, active, _ in active = true }
            .onChanged { change in
                if dragOrigin == nil { dragOrigin = height }
                guard let dragOrigin else { return }
                height = max(minimumHeight, dragOrigin + change.translation.height / zoom)
            }
            .onEnded { _ in
                dragOrigin = nil
                onDragEnd()
            }
    }
}
