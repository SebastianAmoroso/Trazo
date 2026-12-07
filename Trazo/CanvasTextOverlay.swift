import SwiftUI

struct CanvasTextOverlay: View {
    @Binding var notes: [CanvasTextNote]
    let paper: Paper
    let contentOffset: CGPoint
    let zoomScale: CGFloat
    let onCommit: () -> Void

    @State private var editingNoteID: UUID?
    @FocusState private var focusedNoteID: UUID?

    var body: some View {
        ZStack(alignment: .topLeading) {
            // Iterate values and bind by id, not `ForEach($notes)`: index-based bindings crash
            // when a note is deleted while its TextField is still focused or being dragged.
            ForEach(notes) { note in
                let screenX = note.x * zoomScale - contentOffset.x
                let screenY = note.y * zoomScale - contentOffset.y
                NoteCard(
                    note: binding(for: note),
                    paper: paper,
                    zoomScale: zoomScale,
                    isEditing: editingNoteID == note.id,
                    focusedNoteID: $focusedNoteID,
                    onTapEdit: {
                        editingNoteID = note.id
                        focusedNoteID = note.id
                    },
                    onDone: {
                        editingNoteID = nil
                        focusedNoteID = nil
                        onCommit()
                    },
                    onDelete: {
                        editingNoteID = nil
                        focusedNoteID = nil
                        notes.removeAll { $0.id == note.id }
                        onCommit()
                    },
                    onDragEnd: { dx, dy in
                        guard let index = notes.firstIndex(where: { $0.id == note.id }) else { return }
                        notes[index].x = max(16, notes[index].x + dx / zoomScale)
                        notes[index].y = max(16, notes[index].y + dy / zoomScale)
                        onCommit()
                    }
                )
                .position(
                    x: screenX + (note.width * zoomScale) / 2,
                    y: screenY + 36 * zoomScale
                )
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    /// A binding that looks the note up by id on every access, so it stays valid
    /// (and harmless) after the note is removed or the array is reordered.
    private func binding(for note: CanvasTextNote) -> Binding<CanvasTextNote> {
        Binding(
            get: { notes.first(where: { $0.id == note.id }) ?? note },
            set: { updated in
                guard let index = notes.firstIndex(where: { $0.id == note.id }) else { return }
                notes[index] = updated
            }
        )
    }
}

private struct NoteCard: View {
    @Binding var note: CanvasTextNote
    let paper: Paper
    let zoomScale: CGFloat
    let isEditing: Bool
    var focusedNoteID: FocusState<UUID?>.Binding
    let onTapEdit: () -> Void
    let onDone: () -> Void
    let onDelete: () -> Void
    let onDragEnd: (CGFloat, CGFloat) -> Void

    @State private var dragOffset: CGSize = .zero
    @State private var widthDelta: CGFloat = 0

    var body: some View {
        let effectiveWidth = max(120, note.width + widthDelta)
        VStack(alignment: .leading, spacing: 4) {
            if isEditing {
                HStack(spacing: 6) {
                    Image(systemName: "line.3.horizontal")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                    Button {
                        note.fontSize = max(12, note.fontSize - 2)
                    } label: {
                        Text("A-")
                            .font(.caption2.weight(.semibold))
                    }
                    Button {
                        note.fontSize = min(48, note.fontSize + 2)
                    } label: {
                        Text("A+")
                            .font(.caption2.weight(.semibold))
                    }
                    Spacer()
                    Button(role: .destructive, action: onDelete) {
                        Image(systemName: "trash")
                            .font(.caption)
                    }
                    Button("Listo", action: onDone)
                        .font(.caption.weight(.semibold))
                }
                .padding(.horizontal, 6)
                .padding(.top, 4)

                TextField("Escribe aquí...", text: $note.text, axis: .vertical)
                    .font(.system(size: note.fontSize * zoomScale))
                    .foregroundStyle(paper.isDark ? Color.white : Color.black)
                    .focused(focusedNoteID, equals: note.id)
                    .padding(6)
            } else {
                Text(note.text.isEmpty ? "Toca para editar" : note.text)
                    .font(.system(size: note.fontSize * zoomScale))
                    .foregroundStyle(paper.isDark ? Color.white : Color.black)
                    .padding(6)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .onTapGesture(count: 2, perform: onTapEdit)
                    .onTapGesture(perform: onTapEdit)
            }
        }
        .frame(width: effectiveWidth * zoomScale)
        .background(
            RoundedRectangle(cornerRadius: 8)
                .fill(isEditing ? Color(uiColor: paper.color).opacity(0.92) : .clear)
        )
        .overlay {
            RoundedRectangle(cornerRadius: 8)
                .strokeBorder(isEditing ? TrazoTheme.accentColor : Color.gray.opacity(0.28), style: StrokeStyle(lineWidth: 1, dash: isEditing ? [] : [4, 3]))
        }
        .overlay(alignment: .trailing) {
            if isEditing {
                Capsule()
                    .fill(TrazoTheme.accentColor)
                    .frame(width: 6, height: 24)
                    .offset(x: 3)
                    .gesture(
                        DragGesture()
                            .onChanged { value in
                                widthDelta = value.translation.width / zoomScale
                            }
                            .onEnded { value in
                                note.width = max(120, note.width + value.translation.width / zoomScale)
                                widthDelta = 0
                            }
                    )
            }
        }
        .offset(dragOffset)
        .gesture(
            DragGesture()
                .onChanged { value in
                    dragOffset = value.translation
                }
                .onEnded { value in
                    onDragEnd(value.translation.width, value.translation.height)
                    dragOffset = .zero
                }
        )
    }
}
