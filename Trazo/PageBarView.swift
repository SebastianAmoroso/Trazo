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
