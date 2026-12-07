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

struct FavoriteBrush: Identifiable, Codable, Equatable {
    var id: UUID = UUID()
    var presetRaw: String
    var colorHex: String
    var width: Double
    var opacity: Double

    var preset: BrushPreset {
        BrushPreset(rawValue: presetRaw) ?? .ballpoint
    }

    var color: UIColor {
        UIColor(hex: colorHex) ?? UIColor(white: 0.11, alpha: 1)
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
    @Published var stabilization: Double = 0.0
    @Published var symmetryMode: SymmetryMode = .none
    @Published var zoomScale: CGFloat = 1.0
    @Published private(set) var resetZoomTrigger: Int = 0
    @Published private(set) var canUndo = false
    @Published private(set) var canRedo = false
    @Published private(set) var gestureFeedback: String?
    @Published private(set) var favoriteBrushes: [FavoriteBrush] = []
    @Published var selectedLassoIndices: [Int] = []
    var isApplyingProgrammaticDrawing = false
    var activeHistoryLayerID: UUID = UUID()
    private var undoStacks: [UUID: [PKDrawing]] = [:]
    private var redoStacks: [UUID: [PKDrawing]] = [:]
    private static let maxHistorySteps = 60
    private var feedbackTask: Task<Void, Never>?
    private static let favoritesKey = "trazo.favoriteBrushes"

    weak var canvas: PKCanvasView?

    init() {
        loadFavorites()
    }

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
        if mode == .lasso, !selectedLassoIndices.isEmpty {
            recolorLassoSelection(resolved)
        } else {
            mode = .ink
        }
    }

    func saveCurrentBrushAsFavorite() {
        let hex = inkColor.hexString
        let roundedW = (width * 10).rounded() / 10
        let roundedO = (opacity * 100).rounded() / 100
        if favoriteBrushes.contains(where: {
            $0.presetRaw == brush.rawValue
                && $0.colorHex == hex
                && abs($0.width - roundedW) < 0.05
                && abs($0.opacity - roundedO) < 0.01
        }) {
            showFeedback("Ya está en favoritos")
            return
        }
        let item = FavoriteBrush(presetRaw: brush.rawValue, colorHex: hex, width: roundedW, opacity: roundedO)
        if favoriteBrushes.count >= 6 {
            favoriteBrushes.removeLast()
        }
        favoriteBrushes.insert(item, at: 0)
        persistFavorites()
        showFeedback("Pincel guardado")
    }

    func applyFavorite(_ fav: FavoriteBrush) {
        let preset = fav.preset
        brush = preset
        let range = preset.widthRange
        width = min(range.upperBound, max(range.lowerBound, fav.width))
        opacity = min(1.0, max(0.1, fav.opacity))
        selectColor(fav.color)
        showFeedback(preset.name)
    }

    func removeFavorite(_ id: UUID) {
        favoriteBrushes.removeAll { $0.id == id }
        persistFavorites()
    }

    private func loadFavorites() {
        if let data = UserDefaults.standard.data(forKey: Self.favoritesKey),
           let decoded = try? JSONDecoder().decode([FavoriteBrush].self, from: data),
           !decoded.isEmpty {
            favoriteBrushes = decoded
            return
        }
        favoriteBrushes = [
            FavoriteBrush(presetRaw: BrushPreset.ballpoint.rawValue, colorHex: "#1C1C1C", width: 2.2, opacity: 1.0),
            FavoriteBrush(presetRaw: BrushPreset.fine.rawValue, colorHex: "#2563EB", width: 1.8, opacity: 1.0),
            FavoriteBrush(presetRaw: BrushPreset.graphite.rawValue, colorHex: "#4B5563", width: 4.8, opacity: 0.9),
            FavoriteBrush(presetRaw: BrushPreset.highlighter.rawValue, colorHex: "#F59E0B", width: 28.0, opacity: 0.38)
        ]
    }

    private func persistFavorites() {
        if let data = try? JSONEncoder().encode(favoriteBrushes) {
            UserDefaults.standard.set(data, forKey: Self.favoritesKey)
        }
    }

    func toggle(_ requested: Mode) {
        if mode == requested {
            mode = .ink
            selectedLassoIndices = []
        } else {
            mode = requested
            if requested != .lasso {
                selectedLassoIndices = []
            }
        }
    }

    func recolorLassoSelection(_ color: UIColor) {
        guard let canvas, !selectedLassoIndices.isEmpty else { return }
        let previous = canvas.drawing
        var strokes = previous.strokes
        var changed = false
        for idx in selectedLassoIndices where idx >= 0 && idx < strokes.count {
            let stroke = strokes[idx]
            let alpha = stroke.ink.color.cgColor.alpha
            let newInk = PKInk(stroke.ink.inkType, color: color.withAlphaComponent(alpha))
            strokes[idx] = PKStroke(ink: newInk, path: stroke.path, transform: stroke.transform, mask: stroke.mask)
            changed = true
        }
        guard changed else { return }
        applyDrawingWithUndo(PKDrawing(strokes: strokes), previous: previous, on: canvas, actionName: "Cambiar color")
        showFeedback("Color actualizado")
    }

    func moveLassoSelection(dx: CGFloat, dy: CGFloat) {
        guard let canvas, !selectedLassoIndices.isEmpty, abs(dx) > 0.5 || abs(dy) > 0.5 else { return }
        let previous = canvas.drawing
        var strokes = previous.strokes
        let translation = CGAffineTransform(translationX: dx, y: dy)
        var changed = false
        for idx in selectedLassoIndices where idx >= 0 && idx < strokes.count {
            let stroke = strokes[idx]
            strokes[idx] = PKStroke(
                ink: stroke.ink,
                path: stroke.path,
                transform: stroke.transform.concatenating(translation),
                mask: stroke.mask
            )
            changed = true
        }
        guard changed else { return }
        applyDrawingWithUndo(PKDrawing(strokes: strokes), previous: previous, on: canvas, actionName: "Mover selección")
    }

    func duplicateLassoSelection() {
        guard let canvas, !selectedLassoIndices.isEmpty else { return }
        let previous = canvas.drawing
        var strokes = previous.strokes
        let offset = CGAffineTransform(translationX: 24, y: 24)
        var newIndices: [Int] = []
        for idx in selectedLassoIndices where idx >= 0 && idx < strokes.count {
            let stroke = strokes[idx]
            let copy = PKStroke(
                ink: stroke.ink,
                path: stroke.path,
                transform: stroke.transform.concatenating(offset),
                mask: stroke.mask
            )
            newIndices.append(strokes.count)
            strokes.append(copy)
        }
        guard !newIndices.isEmpty else { return }
        selectedLassoIndices = newIndices
        applyDrawingWithUndo(PKDrawing(strokes: strokes), previous: previous, on: canvas, actionName: "Duplicar selección")
        showFeedback("Duplicado")
    }

    func deleteLassoSelection() {
        guard let canvas, !selectedLassoIndices.isEmpty else { return }
        let previous = canvas.drawing
        let indexSet = Set(selectedLassoIndices)
        let remaining = previous.strokes.enumerated().compactMap { indexSet.contains($0.offset) ? nil : $0.element }
        selectedLassoIndices = []
        applyDrawingWithUndo(PKDrawing(strokes: remaining), previous: previous, on: canvas, actionName: "Eliminar selección")
        showFeedback("Eliminado")
    }

    func resetZoom() {
        resetZoomTrigger += 1
    }

    func recordHistoryStep(previous: PKDrawing, for layerID: UUID) {
        var stack = undoStacks[layerID] ?? []
        stack.append(previous)
        if stack.count > Self.maxHistorySteps {
            stack.removeFirst(stack.count - Self.maxHistorySteps)
        }
        undoStacks[layerID] = stack
        redoStacks[layerID] = []
        refreshHistory()
    }

    /// The Apple palette's undo button undid a change natively: keep our history in step
    /// instead of recording the undo as a new change.
    func noteNativeUndo(previous: PKDrawing, for layerID: UUID) {
        if var stack = undoStacks[layerID], !stack.isEmpty {
            stack.removeLast()
            undoStacks[layerID] = stack
        }
        redoStacks[layerID, default: []].append(previous)
        refreshHistory()
    }

    func noteNativeRedo(previous: PKDrawing, for layerID: UUID) {
        if var stack = redoStacks[layerID], !stack.isEmpty {
            stack.removeLast()
            redoStacks[layerID] = stack
        }
        undoStacks[layerID, default: []].append(previous)
        refreshHistory()
    }

    func clearHistory(for layerID: UUID) {
        undoStacks[layerID] = []
        redoStacks[layerID] = []
        refreshHistory()
    }

    func undo() {
        guard let canvas else { return }
        if var stack = undoStacks[activeHistoryLayerID], let previous = stack.popLast() {
            undoStacks[activeHistoryLayerID] = stack
            var redoStack = redoStacks[activeHistoryLayerID] ?? []
            redoStack.append(canvas.drawing)
            redoStacks[activeHistoryLayerID] = redoStack

            applyProgrammaticDrawing(previous, on: canvas)
            refreshHistory()
            showFeedback("Deshacer")
            return
        }
        guard canvas.undoManager?.canUndo == true else { return }
        canvas.undoManager?.undo()
        refreshHistory()
        showFeedback("Deshacer")
    }

    func redo() {
        guard let canvas else { return }
        if var stack = redoStacks[activeHistoryLayerID], let next = stack.popLast() {
            redoStacks[activeHistoryLayerID] = stack
            var undoStack = undoStacks[activeHistoryLayerID] ?? []
            undoStack.append(canvas.drawing)
            undoStacks[activeHistoryLayerID] = undoStack

            applyProgrammaticDrawing(next, on: canvas)
            refreshHistory()
            showFeedback("Rehacer")
            return
        }
        guard canvas.undoManager?.canRedo == true else { return }
        canvas.undoManager?.redo()
        refreshHistory()
        showFeedback("Rehacer")
    }

    private func applyProgrammaticDrawing(_ drawing: PKDrawing, on canvas: PKCanvasView) {
        isApplyingProgrammaticDrawing = true
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        UIView.performWithoutAnimation {
            // A fresh drawing, not the saved copy: PencilKit merges a drawing it already knows with
            // its own (newer) version, which brought undone strokes back on the next stroke.
            canvas.drawing = PKDrawing(strokes: drawing.strokes)
        }
        CATransaction.commit()
        canvas.undoManager?.removeAllActions()
        canvas.delegate?.canvasViewDrawingDidChange?(canvas)
        isApplyingProgrammaticDrawing = false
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
        let hasStackUndo = !(undoStacks[activeHistoryLayerID]?.isEmpty ?? true)
        let hasStackRedo = !(redoStacks[activeHistoryLayerID]?.isEmpty ?? true)
        let undo = hasStackUndo || (canvas?.undoManager?.canUndo ?? false)
        let redo = hasStackRedo || (canvas?.undoManager?.canRedo ?? false)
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

    func applyDrawingWithUndo(
        _ next: PKDrawing,
        previous: PKDrawing,
        on canvas: PKCanvasView,
        actionName: String
    ) {
        recordHistoryStep(previous: previous, for: activeHistoryLayerID)
        applyProgrammaticDrawing(next, on: canvas)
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
