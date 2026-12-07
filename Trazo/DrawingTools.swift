import SwiftUI
import PencilKit

enum EraserKind: String, CaseIterable, Identifiable {
    case vector = "Objeto"
    case bitmap = "Píxel"

    var id: Self { self }
}

enum ShapeKind: String, CaseIterable, Identifiable {
    case line = "Línea"
    case arrow = "Flecha"
    case rectangle = "Rectángulo"
    case ellipse = "Círculo"
    case triangle = "Triángulo"

    var id: Self { self }

    var symbol: String {
        switch self {
        case .line: "line.diagonal"
        case .arrow: "arrow.up.right"
        case .rectangle: "rectangle"
        case .ellipse: "circle"
        case .triangle: "triangle"
        }
    }
}

@MainActor
final class CanvasControls: ObservableObject {
    enum Mode: Equatable {
        case ink, eraser, lasso, eyedropper, fill, laser
        #if !targetEnvironment(macCatalyst)
        case native
        #endif
    }

    #if targetEnvironment(macCatalyst)
    @Published private(set) var mode: Mode = .ink
    #else
    @Published private(set) var mode: Mode = .native
    @Published private(set) var showsNativePalette = true

    func showAppleTools() {
        showsNativePalette = true
        mode = .native
    }

    func toggleApplePalette() {
        showsNativePalette.toggle()
    }
    #endif

    @Published private(set) var brush: BrushPreset = .ballpoint
    @Published private(set) var inkColor: UIColor = UIColor(white: 0.11, alpha: 1)
    @Published private(set) var recentColors: [UIColor] = [
        UIColor(white: 0.11, alpha: 1),
        UIColor.systemBlue,
        UIColor(white: 0.45, alpha: 1),
        UIColor.systemRed,
        UIColor.systemGreen,
        .white
    ]
    @Published var width = Double(BrushPreset.ballpoint.width)
    @Published var opacity = BrushPreset.ballpoint.opacity
    @Published var eraserKind: EraserKind = .vector
    @Published var eraserWidth: Double = 16.0
    @Published var ruler = false
    @Published var quickShapeEnabled = true
    @Published var symmetryMode: SymmetryMode = .none
    @Published var zoomScale: CGFloat = 1.0
    @Published private(set) var resetZoomTrigger: Int = 0
    @Published private(set) var canUndo = false
    @Published private(set) var canRedo = false
    @Published private(set) var gestureFeedback: String?
    private var feedbackTask: Task<Void, Never>?

    weak var canvas: PKCanvasView?

    var widthRange: ClosedRange<Double> {
        brush.widthRange
    }

    var tool: any PKTool {
        switch mode {
        case .eraser:
            switch eraserKind {
            case .vector:
                return PKEraserTool(.vector)
            case .bitmap:
                if #available(iOS 16.4, *) {
                    return PKEraserTool(.bitmap, width: eraserWidth)
                } else {
                    return PKEraserTool(.bitmap)
                }
            }
        case .lasso:
            return PKLassoTool()
        default:
            let range = widthRange
            let clampedWidth = min(range.upperBound, max(range.lowerBound, width))
            return PKInkingTool(brush.ink, color: inkColor.withAlphaComponent(opacity), width: clampedWidth)
        }
    }

    func useTrazoBrush() {
        mode = .ink
    }

    func select(_ preset: BrushPreset) {
        brush = preset
        width = preset.width
        opacity = preset.opacity
        mode = .ink
    }

    func selectColor(_ color: UIColor) {
        let resolved = color.resolvedColor(with: UITraitCollection(userInterfaceStyle: .light))
            .withAlphaComponent(1)
        inkColor = resolved
        if !recentColors.contains(where: { $0.isEqual(resolved) }) {
            recentColors = [resolved] + recentColors.prefix(5)
        }
        mode = .ink
    }

    func toggle(_ requested: Mode) {
        mode = mode == requested ? .ink : requested
    }

    func resetZoom() {
        resetZoomTrigger += 1
    }

    func undo() {
        guard canvas?.undoManager?.canUndo == true else { return }
        canvas?.undoManager?.undo()
        refreshHistory()
        showFeedback("Deshacer")
    }

    func redo() {
        guard canvas?.undoManager?.canRedo == true else { return }
        canvas?.undoManager?.redo()
        refreshHistory()
        showFeedback("Rehacer")
    }

    func showFeedback(_ message: String) {
        gestureFeedback = message
        feedbackTask?.cancel()
        feedbackTask = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(900))
            guard !Task.isCancelled else { return }
            self?.gestureFeedback = nil
        }
    }

    func refreshHistory() {
        let undo = canvas?.undoManager?.canUndo ?? false
        let redo = canvas?.undoManager?.canRedo ?? false
        if canUndo != undo { canUndo = undo }
        if canRedo != redo { canRedo = redo }
    }

    /// Inserts a crisp geometric PKStroke shape into the active canvas with Undo support.
    func insertShape(_ kind: ShapeKind) {
        guard let canvas else { return }
        let visibleCenter: CGPoint
        let zoom = max(0.5, canvas.zoomScale)
        let visibleRect = CGRect(
            x: canvas.contentOffset.x / zoom,
            y: canvas.contentOffset.y / zoom,
            width: canvas.bounds.width / zoom,
            height: canvas.bounds.height / zoom
        )
        visibleCenter = CGPoint(x: visibleRect.midX, y: visibleRect.midY)

        let strokeWidth = CGFloat(min(widthRange.upperBound, max(widthRange.lowerBound, width)))
        let ink = PKInk(brush.ink, color: inkColor.withAlphaComponent(opacity))
        let points = shapePoints(for: kind, center: visibleCenter, radius: 75)
        let strokePoints = points.enumerated().map { idx, pt in
            PKStrokePoint(
                location: pt,
                timeOffset: TimeInterval(idx) * 0.01,
                size: CGSize(width: strokeWidth, height: strokeWidth),
                opacity: CGFloat(opacity),
                force: 1.0,
                azimuth: 0,
                altitude: .pi / 2
            )
        }
        let path = PKStrokePath(controlPoints: strokePoints, creationDate: Date())
        let stroke = PKStroke(ink: ink, path: path)

        let previousDrawing = canvas.drawing
        var updatedDrawing = previousDrawing
        updatedDrawing.strokes.append(stroke)
        applyDrawingWithUndo(updatedDrawing, previous: previousDrawing, on: canvas, actionName: kind.rawValue)
    }

    /// Removes every stroke from the active layer as a single undoable action.
    func clearActiveLayer() {
        guard let canvas, !canvas.drawing.strokes.isEmpty else { return }
        applyDrawingWithUndo(PKDrawing(), previous: canvas.drawing, on: canvas, actionName: "Limpiar capa")
    }

    private func applyDrawingWithUndo(
        _ next: PKDrawing,
        previous: PKDrawing,
        on canvas: PKCanvasView,
        actionName: String
    ) {
        canvas.drawing = next
        canvas.undoManager?.registerUndo(withTarget: canvas) { [weak self] target in
            let current = target.drawing
            target.drawing = previous
            target.delegate?.canvasViewDrawingDidChange?(target)
            target.undoManager?.registerUndo(withTarget: target) { redoTarget in
                self?.applyDrawingWithUndo(current, previous: previous, on: redoTarget, actionName: actionName)
            }
        }
        canvas.undoManager?.setActionName(actionName)
        canvas.delegate?.canvasViewDrawingDidChange?(canvas)
        refreshHistory()
    }

    private func shapePoints(for kind: ShapeKind, center: CGPoint, radius: CGFloat) -> [CGPoint] {
        switch kind {
        case .line:
            return interpolateSegment(
                from: CGPoint(x: center.x - radius, y: center.y + radius * 0.5),
                to: CGPoint(x: center.x + radius, y: center.y - radius * 0.5),
                steps: 24
            )
        case .arrow:
            let start = CGPoint(x: center.x - radius, y: center.y + radius * 0.5)
            let tip = CGPoint(x: center.x + radius, y: center.y - radius * 0.5)
            let angle = atan2(tip.y - start.y, tip.x - start.x)
            let headLen: CGFloat = 24
            let wing1 = CGPoint(
                x: tip.x - headLen * cos(angle - .pi / 6),
                y: tip.y - headLen * sin(angle - .pi / 6)
            )
            let wing2 = CGPoint(
                x: tip.x - headLen * cos(angle + .pi / 6),
                y: tip.y - headLen * sin(angle + .pi / 6)
            )
            return interpolateSegment(from: start, to: tip, steps: 20)
                + interpolateSegment(from: tip, to: wing1, steps: 8)
                + interpolateSegment(from: wing1, to: tip, steps: 6)
                + interpolateSegment(from: tip, to: wing2, steps: 8)
        case .rectangle:
            let tl = CGPoint(x: center.x - radius, y: center.y - radius * 0.72)
            let tr = CGPoint(x: center.x + radius, y: center.y - radius * 0.72)
            let br = CGPoint(x: center.x + radius, y: center.y + radius * 0.72)
            let bl = CGPoint(x: center.x - radius, y: center.y + radius * 0.72)
            return interpolateSegment(from: tl, to: tr, steps: 16)
                + interpolateSegment(from: tr, to: br, steps: 14)
                + interpolateSegment(from: br, to: bl, steps: 16)
                + interpolateSegment(from: bl, to: tl, steps: 14)
        case .ellipse:
            let steps = 48
            return (0...steps).map { i in
                let theta = (CGFloat(i) / CGFloat(steps)) * .pi * 2
                return CGPoint(x: center.x + cos(theta) * radius, y: center.y + sin(theta) * radius)
            }
        case .triangle:
            let top = CGPoint(x: center.x, y: center.y - radius * 0.85)
            let br = CGPoint(x: center.x + radius * 0.9, y: center.y + radius * 0.75)
            let bl = CGPoint(x: center.x - radius * 0.9, y: center.y + radius * 0.75)
            return interpolateSegment(from: top, to: br, steps: 16)
                + interpolateSegment(from: br, to: bl, steps: 16)
                + interpolateSegment(from: bl, to: top, steps: 16)
        }
    }

    private func interpolateSegment(from a: CGPoint, to b: CGPoint, steps: Int) -> [CGPoint] {
        (0...steps).map { i in
            let t = CGFloat(i) / CGFloat(steps)
            return CGPoint(x: a.x + (b.x - a.x) * t, y: a.y + (b.y - a.y) * t)
        }
    }
}
