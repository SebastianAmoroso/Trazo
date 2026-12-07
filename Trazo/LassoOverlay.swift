import SwiftUI
import PencilKit

struct LassoOverlay: View {
    @ObservedObject var controls: CanvasControls
    let activeDrawing: PKDrawing
    let contentOffset: CGPoint
    let zoomScale: CGFloat

    @State private var lassoPoints: [CGPoint] = []
    @State private var dragOffset: CGSize = .zero
    @State private var dragPreview: UIImage?
    @Environment(\.displayScale) private var displayScale

    private var selectedStrokes: [PKStroke] {
        let strokes = activeDrawing.strokes
        return controls.selectedLassoIndices.compactMap { idx in
            (idx >= 0 && idx < strokes.count) ? strokes[idx] : nil
        }
    }

    private var selectionCanvasRect: CGRect? {
        let strokes = selectedStrokes
        guard !strokes.isEmpty else { return nil }
        var union = strokes[0].renderBounds
        for stroke in strokes.dropFirst() {
            union = union.union(stroke.renderBounds)
        }
        return union.insetBy(dx: -8, dy: -8)
    }

    private func screenRect(for canvasRect: CGRect) -> CGRect {
        CGRect(
            x: canvasRect.origin.x * zoomScale - contentOffset.x,
            y: canvasRect.origin.y * zoomScale - contentOffset.y,
            width: canvasRect.width * zoomScale,
            height: canvasRect.height * zoomScale
        )
    }

    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .topLeading) {
                // Gesture capture layer for drawing a lasso loop (or tapping outside to clear)
                Color.clear
                    .contentShape(Rectangle())
                    .gesture(
                        DragGesture(minimumDistance: 2)
                            .onChanged { value in
                                if lassoPoints.isEmpty {
                                    controls.selectedLassoIndices = []
                                    lassoPoints = [value.startLocation, value.location]
                                } else {
                                    lassoPoints.append(value.location)
                                }
                            }
                            .onEnded { _ in
                                selectStrokesInsideLasso()
                                lassoPoints = []
                            }
                    )
                    .onTapGesture {
                        controls.selectedLassoIndices = []
                    }

                // Active lasso loop path while drawing
                if lassoPoints.count > 1 {
                    Path { path in
                        path.move(to: lassoPoints[0])
                        for pt in lassoPoints.dropFirst() {
                            path.addLine(to: pt)
                        }
                        path.closeSubpath()
                    }
                    .fill(TrazoTheme.accentColor.opacity(0.08))

                    Path { path in
                        path.move(to: lassoPoints[0])
                        for pt in lassoPoints.dropFirst() {
                            path.addLine(to: pt)
                        }
                        path.closeSubpath()
                    }
                    .stroke(
                        TrazoTheme.accentColor,
                        style: StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round, dash: [6, 5])
                    )
                }

                // Selection bounding box + drag to move + Apple-style action bar
                if let canvasRect = selectionCanvasRect {
                    let rect = screenRect(for: canvasRect)
                    let isDragging = dragOffset != .zero

                    if isDragging, let dragPreview, let bitmap = dragPreview.cgImage {
                        Image(decorative: bitmap, scale: dragPreview.scale)
                            .resizable()
                            .frame(width: rect.width, height: rect.height)
                            .opacity(0.85)
                            .position(x: rect.midX + dragOffset.width, y: rect.midY + dragOffset.height)
                            .allowsHitTesting(false)
                    }

                    // Selection box (drag inside to move)
                    RoundedRectangle(cornerRadius: 6)
                        .fill(TrazoTheme.accentColor.opacity(0.04))
                        .overlay {
                            RoundedRectangle(cornerRadius: 6)
                                .strokeBorder(
                                    TrazoTheme.accentColor,
                                    style: StrokeStyle(lineWidth: 1.5, dash: [5, 4])
                                )
                        }
                        .frame(width: max(28, rect.width), height: max(28, rect.height))
                        .position(x: rect.midX + dragOffset.width, y: rect.midY + dragOffset.height)
                        .gesture(
                            DragGesture(minimumDistance: 2)
                                .onChanged { value in
                                    if dragPreview == nil {
                                        dragPreview = PKDrawing(strokes: selectedStrokes)
                                            .image(from: canvasRect, scale: displayScale)
                                    }
                                    dragOffset = value.translation
                                }
                                .onEnded { value in
                                    let dx = value.translation.width / zoomScale
                                    let dy = value.translation.height / zoomScale
                                    dragOffset = .zero
                                    dragPreview = nil
                                    controls.moveLassoSelection(dx: dx, dy: dy)
                                }
                        )

                    if !isDragging {
                        selectionActionBar(for: rect, in: geo.size)
                    }
                }
            }
        }
    }

    @ViewBuilder
    private func selectionActionBar(for rect: CGRect, in bounds: CGSize) -> some View {
        let barY = rect.minY > 74 ? rect.minY - 32 : min(bounds.height - 36, rect.maxY + 32)
        let barX = min(max(145, rect.midX), max(145, bounds.width - 145))

        HStack(spacing: 8) {
            ForEach(Array(controls.recentColors.prefix(5).enumerated()), id: \.offset) { _, color in
                Button {
                    controls.recolorLassoSelection(color)
                } label: {
                    Circle()
                        .fill(Color(uiColor: color))
                        .frame(width: 22, height: 22)
                        .overlay {
                            Circle().strokeBorder(.primary.opacity(0.22), lineWidth: 1)
                        }
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Cambiar color de selección")
            }

            ColorPicker("Color de selección", selection: Binding(
                get: { Color(uiColor: controls.inkColor) },
                set: { controls.recolorLassoSelection(UIColor($0)) }
            ), supportsOpacity: false)
            .labelsHidden()
            .frame(width: 24, height: 24)

            Divider()
                .frame(height: 18)

            Button {
                controls.duplicateLassoSelection()
            } label: {
                Image(systemName: "plus.square.on.square")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(.primary)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Duplicar selección")

            Button(role: .destructive) {
                controls.deleteLassoSelection()
            } label: {
                Image(systemName: "trash")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(.red)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Eliminar selección")
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 7)
        .trazoGlass(Capsule())
        .position(x: barX, y: barY)
    }

    private func selectStrokesInsideLasso() {
        guard lassoPoints.count > 2 else { return }
        let path = CGMutablePath()
        let firstCanvas = toCanvas(lassoPoints[0])
        path.move(to: firstCanvas)
        for pt in lassoPoints.dropFirst() {
            path.addLine(to: toCanvas(pt))
        }
        path.closeSubpath()

        let polygonBounds = path.boundingBox
        var matched: [Int] = []
        for (idx, stroke) in activeDrawing.strokes.enumerated() {
            guard stroke.renderBounds.intersects(polygonBounds) else { continue }
            if strokeIntersectsPath(stroke, path: path) {
                matched.append(idx)
            }
        }
        controls.selectedLassoIndices = matched
    }

    private func strokeIntersectsPath(_ stroke: PKStroke, path: CGPath) -> Bool {
        if path.contains(CGPoint(x: stroke.renderBounds.midX, y: stroke.renderBounds.midY)) {
            return true
        }
        let step = max(1, stroke.path.count / 16)
        var i = 0
        while i < stroke.path.count {
            let pt = stroke.path[i].location.applying(stroke.transform)
            if path.contains(pt) {
                return true
            }
            i += step
        }
        return false
    }

    private func toCanvas(_ screenPoint: CGPoint) -> CGPoint {
        CGPoint(
            x: (screenPoint.x + contentOffset.x) / zoomScale,
            y: (screenPoint.y + contentOffset.y) / zoomScale
        )
    }
}
