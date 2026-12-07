import SwiftUI

/// The editor only exists for the selected note. The canvas renders and hit-tests
/// the other notes alongside the scroll and zoom updates.
struct CanvasTextOverlay: View {
    @Binding var notes: [CanvasTextNote]
    @Binding var editingNoteID: UUID?
    let paper: Paper
    let contentOffset: CGPoint
    let zoomScale: CGFloat
    let onCommit: () -> Void

    var body: some View {
        ZStack(alignment: .topLeading) {
            if let note = notes.first(where: { $0.id == editingNoteID }) {
                let screenY = (note.y + CanvasTextNoteView.topInset) * zoomScale - contentOffset.y
                NoteEditor(
                    note: binding(for: note),
                    paper: paper,
                    zoomScale: zoomScale,
                    toolbarAbove: screenY >= 36,
                    onDone: {
                        editingNoteID = nil
                        onCommit()
                    },
                    onDelete: {
                        editingNoteID = nil
                        notes.removeAll { $0.id == note.id }
                        onCommit()
                    },
                    onCommit: onCommit
                )
                .id(note.id)
                .fixedSize(horizontal: false, vertical: true)
                .offset(x: note.x * zoomScale - contentOffset.x, y: screenY)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    /// Keep bindings valid when a note is removed or a page changes.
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

private struct NoteEditor: View {
    @Binding var note: CanvasTextNote
    let paper: Paper
    let zoomScale: CGFloat
    let toolbarAbove: Bool
    let onDone: () -> Void
    let onDelete: () -> Void
    let onCommit: () -> Void

    @FocusState private var textFocused: Bool
    @GestureState private var dragOffset: CGSize = .zero
    @GestureState private var widthDelta: CGFloat = 0

    private var minimumWidth: CGFloat { CanvasTextNoteView.minimumWidth }

    var body: some View {
        TextField("Escribe aquí...", text: $note.text, axis: .vertical)
            .font(.system(size: note.fontSize * zoomScale))
            .foregroundStyle(paper.isDark ? Color.white : Color.black)
            .focused($textFocused)
            .padding(CanvasTextNoteView.padding * zoomScale)
            .frame(width: max(minimumWidth, note.width + widthDelta) * zoomScale)
            .background(Color(uiColor: paper.color).opacity(0.92), in: RoundedRectangle(cornerRadius: 8))
            .overlay {
                RoundedRectangle(cornerRadius: 8)
                    .strokeBorder(TrazoTheme.accentColor, lineWidth: 1)
            }
            .overlay(alignment: .trailing) {
                Capsule()
                    .fill(TrazoTheme.accentColor)
                    .frame(width: 6, height: 24)
                    .frame(width: 24, height: 44)
                    .contentShape(Rectangle())
                    .offset(x: 6)
                    .gesture(
                        DragGesture(coordinateSpace: .global)
                            .updating($widthDelta) { change, delta, _ in
                                delta = change.translation.width / zoomScale
                            }
                            .onEnded { change in
                                note.width = max(minimumWidth, note.width + change.translation.width / zoomScale)
                                onCommit()
                            }
                    )
            }
            .overlay(alignment: toolbarAbove ? .topLeading : .bottomLeading) {
                toolbar
                    .alignmentGuide(.top) { $0[.bottom] + 4 }
                    .alignmentGuide(.bottom) { $0[.top] - 4 }
            }
            .offset(dragOffset)
            .onAppear { textFocused = true }
    }

    private var toolbar: some View {
        HStack(spacing: 6) {
            Image(systemName: "line.3.horizontal")
                .font(.caption2)
                .foregroundStyle(.secondary)
                .frame(minWidth: 28, minHeight: 24)
                .contentShape(Rectangle())
                .accessibilityLabel("Mover nota de texto")
                .gesture(moveNote)
            Button { note.fontSize = max(12, note.fontSize - 2) } label: {
                Text("A-").font(.caption2.weight(.semibold))
            }
            Button { note.fontSize = min(48, note.fontSize + 2) } label: {
                Text("A+").font(.caption2.weight(.semibold))
            }
            Button(role: .destructive, action: onDelete) {
                Image(systemName: "trash").font(.caption)
            }
            Button("Listo", action: onDone)
                .font(.caption.weight(.semibold))
        }
        .fixedSize()
        .padding(.horizontal, 6)
        .padding(.vertical, 4)
        .background(Color(uiColor: paper.color), in: RoundedRectangle(cornerRadius: 8))
    }

    private var moveNote: some Gesture {
        DragGesture(coordinateSpace: .global)
            .updating($dragOffset) { change, offset, _ in
                let point = position(after: change.translation)
                offset = CGSize(width: (point.x - note.x) * zoomScale, height: (point.y - note.y) * zoomScale)
            }
            .onEnded { change in
                let point = position(after: change.translation)
                note.x = point.x
                note.y = point.y
                onCommit()
            }
    }

    private func position(after translation: CGSize) -> CGPoint {
        CGPoint(x: max(16, note.x + translation.width / zoomScale),
                y: max(16, note.y + translation.height / zoomScale))
    }
}
