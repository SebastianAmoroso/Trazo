import SwiftUI

struct PageBarView: View {
    let pages: [NotebookPage]
    let activePageID: UUID
    let onSelect: (UUID) -> Void
    let onAdd: () -> Void
    let onDuplicate: (UUID) -> Void
    let onDelete: (UUID) -> Void
    let onClose: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Páginas (\(pages.count))")
                    .font(.subheadline.weight(.semibold))
                Spacer()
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
                    ForEach(Array(pages.enumerated()), id: \.element.id) { idx, page in
                        let isSelected = page.id == activePageID
                        HStack(spacing: 10) {
                            Image(systemName: isSelected ? "doc.fill" : "doc")
                                .foregroundStyle(isSelected ? TrazoTheme.accentColor : .secondary)
                            Text("Página \(idx + 1)")
                                .font(.subheadline.weight(isSelected ? .semibold : .regular))
                            Spacer()
                            Menu {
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
                                    .frame(width: 28, height: 28)
                            }
                        }
                        .padding(.horizontal, 10)
                        .padding(.vertical, 8)
                        .background(
                            isSelected ? TrazoTheme.accentColor.opacity(0.14) : Color.primary.opacity(0.04),
                            in: RoundedRectangle(cornerRadius: 10)
                        )
                        .overlay {
                            RoundedRectangle(cornerRadius: 10)
                                .strokeBorder(isSelected ? TrazoTheme.accentColor : .clear, lineWidth: 1.5)
                        }
                        .contentShape(Rectangle())
                        .onTapGesture {
                            onSelect(page.id)
                            onClose()
                        }
                    }
                }
            }
            .frame(height: pages.count <= 4 ? nil : 240)
        }
        .padding(14)
        .frame(minWidth: 250, idealWidth: 280, maxWidth: 300)
    }
}
