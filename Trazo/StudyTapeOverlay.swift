import SwiftUI

struct StudyTapeOverlay: View {
    @Binding var tapes: [StudyTapeItem]
    let contentOffset: CGPoint
    let zoomScale: CGFloat
    let onCommit: () -> Void

    var body: some View {
        ZStack(alignment: .topLeading) {
            ForEach(tapes) { tape in
                let screenX = tape.x * zoomScale - contentOffset.x
                let screenY = tape.y * zoomScale - contentOffset.y
                let w = max(60, tape.width) * zoomScale
                let h = max(24, tape.height) * zoomScale

                StudyTapeCard(
                    tape: tape,
                    width: w,
                    height: h,
                    onToggleReveal: {
                        guard let idx = tapes.firstIndex(where: { $0.id == tape.id }) else { return }
                        tapes[idx].isRevealed = !(tapes[idx].isRevealed ?? false)
                        onCommit()
                    },
                    onMoveEnd: { dx, dy in
                        guard let idx = tapes.firstIndex(where: { $0.id == tape.id }) else { return }
                        tapes[idx].x = max(16, tapes[idx].x + dx / zoomScale)
                        tapes[idx].y = max(16, tapes[idx].y + dy / zoomScale)
                        onCommit()
                    },
                    onResizeEnd: { dw, dh in
                        guard let idx = tapes.firstIndex(where: { $0.id == tape.id }) else { return }
                        tapes[idx].width = max(60, tapes[idx].width + dw / zoomScale)
                        tapes[idx].height = max(24, tapes[idx].height + dh / zoomScale)
                        onCommit()
                    },
                    onColorChange: { hex in
                        guard let idx = tapes.firstIndex(where: { $0.id == tape.id }) else { return }
                        tapes[idx].colorHex = hex
                        onCommit()
                    },
                    onDelete: {
                        tapes.removeAll { $0.id == tape.id }
                        onCommit()
                    }
                )
                .position(x: screenX + w / 2, y: screenY + h / 2)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }
}

private struct StudyTapeCard: View {
    let tape: StudyTapeItem
    let width: CGFloat
    let height: CGFloat
    let onToggleReveal: () -> Void
    let onMoveEnd: (CGFloat, CGFloat) -> Void
    let onResizeEnd: (CGFloat, CGFloat) -> Void
    let onColorChange: (String) -> Void
    let onDelete: () -> Void

    @State private var dragOffset: CGSize = .zero
    @State private var resizeDelta: CGSize = .zero

    private var isRevealed: Bool { tape.isRevealed == true }

    private var tapeColor: Color {
        Color(uiColor: UIColor(hex: tape.colorHex) ?? UIColor(red: 0.85, green: 0.47, blue: 0.02, alpha: 1))
    }

    var body: some View {
        let displayW = max(50, width + resizeDelta.width)
        let displayH = max(22, height + resizeDelta.height)

        ZStack(alignment: .bottomTrailing) {
            RoundedRectangle(cornerRadius: 6)
                .fill(tapeColor.opacity(isRevealed ? 0.16 : 0.94))
                .overlay {
                    if !isRevealed {
                        Image(systemName: "eye.slash")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.white.opacity(0.88))
                    }
                }
                .overlay {
                    RoundedRectangle(cornerRadius: 6)
                        .strokeBorder(
                            tapeColor.opacity(isRevealed ? 0.7 : 0.35),
                            style: StrokeStyle(lineWidth: 1.2, dash: isRevealed ? [5, 3] : [])
                        )
                }

            // Resize corner handle
            Image(systemName: "arrow.up.left.and.arrow.down.right")
                .font(.system(size: 9, weight: .bold))
                .foregroundStyle(isRevealed ? tapeColor : .white.opacity(0.85))
                .padding(4)
                .contentShape(Rectangle())
                .gesture(
                    DragGesture(minimumDistance: 2)
                        .onChanged { value in
                            resizeDelta = value.translation
                        }
                        .onEnded { value in
                            resizeDelta = .zero
                            onResizeEnd(value.translation.width, value.translation.height)
                        }
                )
        }
        .frame(width: displayW, height: displayH)
        .offset(dragOffset)
        .onTapGesture {
            onToggleReveal()
        }
        .gesture(
            DragGesture(minimumDistance: 5)
                .onChanged { value in
                    dragOffset = value.translation
                }
                .onEnded { value in
                    dragOffset = .zero
                    onMoveEnd(value.translation.width, value.translation.height)
                }
        )
        .contextMenu {
            Button {
                onToggleReveal()
            } label: {
                Label(isRevealed ? "Ocultar" : "Revelar", systemImage: isRevealed ? "eye.slash" : "eye")
            }
            Menu("Color de cinta") {
                Button("Ámbar") { onColorChange("#D97706") }
                Button("Terracota") { onColorChange("#B45309") }
                Button("Pizarra") { onColorChange("#475569") }
                Button("Borgoña") { onColorChange("#9F1239") }
            }
            Divider()
            Button(role: .destructive) {
                onDelete()
            } label: {
                Label("Eliminar cinta", systemImage: "trash")
            }
        }
        .accessibilityLabel(isRevealed ? "Cinta de estudio revelada" : "Cinta de estudio oculta")
    }
}
