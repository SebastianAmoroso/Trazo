import SwiftUI
import PencilKit

enum CanvasHistoryGesture: Int, CaseIterable {
    case undo = 2
    case redo = 3
}

/// Asks the canvas to reload the active layer's drawing (after content was moved between
/// canvas modes) and optionally reposition the viewport.
struct CanvasReload: Equatable {
    enum ScrollTarget: Equatable {
        case paperStart
        case point(CGPoint)
    }

    var token = 0
    var scrollTo: ScrollTarget?
}

struct InkCanvas: UIViewRepresentable {
    let layers: [CanvasLayer]
    let drawings: [UUID: PKDrawing]
    let activeLayerID: UUID
    let controls: CanvasControls
    let paper: Paper
    let paperSettings: PaperSettings
    let deskColor: UIColor
    let drawWithFinger: Bool
    let drawingChanged: (UUID, PKDrawing) -> Void
    var viewportChanged: ((CGPoint, CGFloat) -> Void)? = nil
    var onCanvasTap: ((CGPoint) -> Void)? = nil
    var layout = CanvasLayout()
    var reload = CanvasReload()
    /// Text notes drawn in UIKit so they move in the same frame as the ink.
    var textNotes: [CanvasTextNote] = []
    var editingTextNoteID: UUID?
    var onSelectTextNote: ((UUID) -> Void)?

    func makeCoordinator() -> Coordinator {
        Coordinator(controls: controls, drawingChanged: drawingChanged, viewportChanged: viewportChanged, onCanvasTap: onCanvasTap)
    }

    func makeUIView(context: Context) -> CanvasContainerView {
        let container = CanvasContainerView()
        let canvas = container.canvas
        canvas.accessibilityIdentifier = "writingCanvas"
        canvas.isOpaque = false
        canvas.backgroundColor = .clear
        canvas.overrideUserInterfaceStyle = .light
        canvas.contentInsetAdjustmentBehavior = .never
        canvas.minimumZoomScale = 0.5
        canvas.maximumZoomScale = 5.0
        if #available(iOS 17.0, *) {
            canvas.maximumSupportedContentVersion = .latest
        }

        context.coordinator.container = container
        context.coordinator.activeLayerID = activeLayerID
        controls.activeHistoryLayerID = activeLayerID
        let initialDrawing = drawings[activeLayerID] ?? PKDrawing()
        context.coordinator.lastStrokeCount = initialDrawing.strokes.count
        context.coordinator.lastCommittedDrawing = initialDrawing
        canvas.drawing = initialDrawing
        container.layout = layout
        container.syncPaper(paper, settings: paperSettings, deskColor: deskColor)
        container.syncSymmetry(controls.symmetryMode)
        container.syncLayers(layers, drawings: drawings, activeLayerID: activeLayerID)
        container.syncTextNotes(textNotes, editing: editingTextNoteID, isDark: paper.isDark)
        canvas.onTextNoteTap = onSelectTextNote
        canvas.delegate = context.coordinator
        canvas.onHistoryTap = { [weak coordinator = context.coordinator] gesture in
            coordinator?.performHistoryGesture(gesture)
        }
        canvas.isUsingDrawingTool = { [weak coordinator = context.coordinator] in
            coordinator?.isUsingTool ?? false
        }
        canvas.onSingleTap = { [weak coordinator = context.coordinator] point in
            coordinator?.onCanvasTap?(point)
        }
        controls.canvas = canvas
        return container
    }

    func updateUIView(_ container: CanvasContainerView, context: Context) {
        let canvas = container.canvas
        container.layout = layout
        container.syncPaper(paper, settings: paperSettings, deskColor: deskColor)
        container.syncSymmetry(controls.symmetryMode)

        canvas.onTextNoteTap = onSelectTextNote
        let coordinator = context.coordinator
        coordinator.viewportChanged = viewportChanged
        coordinator.onCanvasTap = onCanvasTap

        if coordinator.activeLayerID != activeLayerID {
            coordinator.isSwitchingLayer = true
            coordinator.activeLayerID = activeLayerID
            controls.activeHistoryLayerID = activeLayerID
            let nextDrawing = drawings[activeLayerID] ?? PKDrawing()
            coordinator.lastStrokeCount = nextDrawing.strokes.count
            coordinator.lastCommittedDrawing = nextDrawing
            canvas.drawing = PKDrawing(strokes: nextDrawing.strokes)
            canvas.undoManager?.removeAllActions()
            Task { @MainActor [weak controls] in controls?.refreshHistory() }
            coordinator.isSwitchingLayer = false
        }

        if coordinator.lastReloadToken != reload.token {
            coordinator.lastReloadToken = reload.token
            coordinator.isSwitchingLayer = true
            let reloaded = drawings[activeLayerID] ?? PKDrawing()
            coordinator.lastStrokeCount = reloaded.strokes.count
            coordinator.lastCommittedDrawing = reloaded
            canvas.drawing = PKDrawing(strokes: reloaded.strokes)
            canvas.undoManager?.removeAllActions()
            Task { @MainActor [weak controls] in controls?.refreshHistory() }
            coordinator.isSwitchingLayer = false
            if let target = reload.scrollTo {
                // Wait for the new content size before scrolling.
                DispatchQueue.main.async { [weak canvas] in
                    switch target {
                    case .paperStart: canvas?.scrollToPaperStart()
                    case .point(let point): canvas?.scroll(toCanvasPoint: point)
                    }
                }
            }
        }

        container.syncLayers(layers, drawings: drawings, activeLayerID: activeLayerID)
        container.syncTextNotes(textNotes, editing: editingTextNoteID, isDark: paper.isDark)
        container.syncPaperViewport()

        if coordinator.lastResetZoomTrigger != controls.resetZoomTrigger {
            coordinator.lastResetZoomTrigger = controls.resetZoomTrigger
            canvas.setZoomScale(1.0, animated: true)
        }

        let activeLayer = layers.first(where: { $0.id == activeLayerID })
        let activeVisible = activeLayer?.isVisible ?? true
        let activeLocked = activeLayer?.isLocked ?? false
        let activeOpacity = CGFloat(activeLayer?.opacity ?? 1.0)
        canvas.isHidden = !activeVisible
        canvas.alpha = activeOpacity
        canvas.allowsSingleTapCapture = (controls.mode == .eyedropper || controls.mode == .fill)
        if #available(iOS 18.0, *) {
            let drawingEnabled = activeVisible && !activeLocked && controls.mode != .eyedropper
                && controls.mode != .fill && controls.mode != .laser && controls.mode != .lasso
            if canvas.isDrawingEnabled != drawingEnabled {
                canvas.isDrawingEnabled = drawingEnabled
            }
        }

        #if targetEnvironment(macCatalyst)
        let drawingPolicy: PKCanvasViewDrawingPolicy = .anyInput
        #else
        let drawingPolicy: PKCanvasViewDrawingPolicy = drawWithFinger ? .anyInput : .pencilOnly
        #endif
        if canvas.drawingPolicy != drawingPolicy {
            canvas.drawingPolicy = drawingPolicy
        }

        #if !targetEnvironment(macCatalyst)
        if controls.mode == .native {
            canvas.useNativePalette(controls.showsNativePalette ? coordinator.palette : nil)
            return
        }
        canvas.useNativePalette(nil)
        #endif
        let currentTool = canvas.tool
        let nextTool = controls.tool
        switch (currentTool, nextTool) {
        case let (current as PKInkingTool, next as PKInkingTool) where current == next:
            break
        case let (current as PKEraserTool, next as PKEraserTool) where current == next:
            break
        case (is PKLassoTool, is PKLassoTool):
            break
        default:
            canvas.tool = nextTool
        }
        if canvas.isRulerActive != controls.ruler {
            canvas.isRulerActive = controls.ruler
        }
    }

    static func dismantleUIView(_ container: CanvasContainerView, coordinator: Coordinator) {
        #if !targetEnvironment(macCatalyst)
        container.canvas.useNativePalette(nil)
        #endif
        container.canvas.delegate = nil
    }

    final class Coordinator: NSObject, PKCanvasViewDelegate {
        weak var container: CanvasContainerView?
        weak var controls: CanvasControls?
        let drawingChanged: (UUID, PKDrawing) -> Void
        var viewportChanged: ((CGPoint, CGFloat) -> Void)?
        var onCanvasTap: ((CGPoint) -> Void)?
        var activeLayerID: UUID = UUID()
        var isSwitchingLayer = false
        var lastResetZoomTrigger = 0
        var lastReloadToken = 0
        var lastStrokeCount = 0
        var lastCommittedDrawing = PKDrawing()
        private(set) var isUsingTool = false

        #if !targetEnvironment(macCatalyst)
        lazy var palette: PKToolPicker = {
            let picker: PKToolPicker
            if #available(iOS 26.0, *) {
                var items = PKToolPicker.defaultToolItems
                let includedInks = items.compactMap { ($0 as? PKToolPickerInkingItem)?.inkingTool.inkType }
                let extraItems = BrushPreset.available
                    .filter { $0.family == .specialty && !includedInks.contains($0.ink) }
                    .map { PKToolPickerInkingItem(type: $0.ink) }
                let firstUtility = items.firstIndex { !($0 is PKToolPickerInkingItem) } ?? items.endIndex
                items.insert(contentsOf: extraItems, at: firstUtility)
                picker = PKToolPicker(toolItems: items)
            } else {
                picker = PKToolPicker()
            }
            // Keep the selector and PencilKit rendering in the same color space
            // regardless of the system appearance or the color of the paper.
            picker.overrideUserInterfaceStyle = .light
            picker.colorUserInterfaceStyle = .light
            picker.stateAutosaveName = "TrazoPalette"
            return picker
        }()
        #endif

        init(
            controls: CanvasControls,
            drawingChanged: @escaping (UUID, PKDrawing) -> Void,
            viewportChanged: ((CGPoint, CGFloat) -> Void)?,
            onCanvasTap: ((CGPoint) -> Void)?
        ) {
            self.controls = controls
            self.drawingChanged = drawingChanged
            self.viewportChanged = viewportChanged
            self.onCanvasTap = onCanvasTap
        }

        func canvasViewDidBeginUsingTool(_ canvasView: PKCanvasView) {
            isUsingTool = true
        }

        func canvasViewDidEndUsingTool(_ canvasView: PKCanvasView) {
            isUsingTool = false
        }

        func performHistoryGesture(_ gesture: CanvasHistoryGesture) {
            guard !isUsingTool, !isSwitchingLayer else { return }
            switch gesture {
            case .undo: controls?.undo()
            case .redo: controls?.redo()
            }
        }

        func canvasViewDrawingDidChange(_ canvasView: PKCanvasView) {
            guard !isSwitchingLayer else { return }
            var currentDrawing = canvasView.drawing
            let newCount = currentDrawing.strokes.count
            let isUndoing = canvasView.undoManager?.isUndoing == true
            let isRedoing = canvasView.undoManager?.isRedoing == true

            // The previous stroke can finish while the Pencil is already drawing the next one.
            // Save that ink as received and avoid replacing the drawing beneath the active tool.
            if !isUsingTool, !isUndoing, !isRedoing, controls?.isApplyingProgrammaticDrawing != true,
               newCount == lastStrokeCount + 1,
               let lastStroke = currentDrawing.strokes.last {
                var modified = false
                var primaryStroke = lastStroke

                // QuickShape auto-snap for large geometric strokes
                if controls?.quickShapeEnabled == true, controls?.mode == .ink,
                   lastStroke.renderBounds.width > 55 || lastStroke.renderBounds.height > 55,
                   let snapped = QuickShapeEngine.snap(lastStroke) {
                    primaryStroke = snapped
                    currentDrawing.strokes[newCount - 1] = snapped
                    modified = true
                    Task { @MainActor [weak controls] in controls?.showFeedback("QuickShape") }
                } else if let stab = controls?.stabilization, stab > 0.02,
                          controls?.mode == .ink || {
                              #if !targetEnvironment(macCatalyst)
                              return controls?.mode == .native
                              #else
                              return false
                              #endif
                          }(),
                          let stabilized = StrokeStabilizer.stabilize(lastStroke, amount: stab) {
                    primaryStroke = stabilized
                    currentDrawing.strokes[newCount - 1] = stabilized
                    modified = true
                }

                // Symmetry mirroring
                if let mode = controls?.symmetryMode, mode != .none, controls?.mode == .ink {
                    let zoom = max(0.5, canvasView.zoomScale)
                    let pageSize = CGSize(
                        width: max(840, canvasView.bounds.width / zoom),
                        height: max(1_200, canvasView.bounds.height / zoom)
                    )
                    let mirrors = SymmetryEngine.mirroredStrokes(for: primaryStroke, mode: mode, canvasSize: pageSize)
                    if !mirrors.isEmpty {
                        currentDrawing.strokes.append(contentsOf: mirrors)
                        modified = true
                    }
                }

                if modified {
                    isSwitchingLayer = true
                    CATransaction.begin()
                    CATransaction.setDisableActions(true)
                    currentDrawing = PKDrawing(strokes: currentDrawing.strokes)
                    UIView.performWithoutAnimation {
                        canvasView.drawing = currentDrawing
                    }
                    CATransaction.commit()
                    isSwitchingLayer = false
                }
            }

            let changed = currentDrawing.strokes.count != lastCommittedDrawing.strokes.count
                || currentDrawing.bounds != lastCommittedDrawing.bounds
            if controls?.isApplyingProgrammaticDrawing != true, changed {
                if isUndoing {
                    controls?.noteNativeUndo(previous: lastCommittedDrawing, for: activeLayerID)
                } else if isRedoing {
                    controls?.noteNativeRedo(previous: lastCommittedDrawing, for: activeLayerID)
                } else {
                    controls?.recordHistoryStep(previous: lastCommittedDrawing, for: activeLayerID)
                }
            }
            lastCommittedDrawing = currentDrawing
            lastStrokeCount = currentDrawing.strokes.count
            drawingChanged(activeLayerID, currentDrawing)
            // The undo manager registers some changes after the drawing delegate call.
            Task { @MainActor [weak controls] in controls?.refreshHistory() }
        }

        func scrollViewDidZoom(_ scrollView: UIScrollView) {
            let zoom = scrollView.zoomScale
            container?.syncPaperViewport()
            Task { @MainActor [weak controls] in
                controls?.zoomScale = zoom
            }
            viewportChanged?(scrollView.contentOffset, zoom)
        }

        func scrollViewDidScroll(_ scrollView: UIScrollView) {
            container?.syncPaperViewport()
            viewportChanged?(scrollView.contentOffset, scrollView.zoomScale)
        }
    }
}

/// Hosts the paper color, pattern view, and inactive layer containers strictly outside
/// PKCanvasView so PencilKit's internal subviews are never reordered or duplicated.
final class CanvasContainerView: UIView {
    private let paperView = CanvasPaperView()
    private let belowLayersContainer = UIView()
    let canvas = WritingSurface()
    private let aboveLayersContainer = UIView()
    private let textNotesContainer = UIView()
    private let symmetryGuideView = SymmetryGuideView()
    private var textNoteViews: [UUID: CanvasTextNoteView] = [:]

    private var layerImageViews: [UUID: UIImageView] = [:]
    private var lastLayerSnapshots: [UUID: (strokeCount: Int, bounds: CGRect, scale: CGFloat)] = [:]
    private var paper: Paper = .white
    private var paperSettings: PaperSettings = .default
    private var deskColor: UIColor = .clear

    var layout = CanvasLayout() {
        didSet {
            guard layout != oldValue else { return }
            canvas.layout = layout
            syncPaperViewport()
        }
    }

    override init(frame: CGRect) {
        super.init(frame: frame)
        clipsToBounds = true
        // The real content insets give the user room to move past the paper edges.
        canvas.bounces = false
        canvas.bouncesZoom = false
        belowLayersContainer.isUserInteractionEnabled = false
        aboveLayersContainer.isUserInteractionEnabled = false
        textNotesContainer.isUserInteractionEnabled = false
        textNotesContainer.layer.anchorPoint = .zero
        canvas.textNoteAtPoint = { [weak self] point in
            self?.textNote(at: point)
        }
        canvas.onViewportLayout = { [weak self] in
            self?.syncPaperViewport()
        }
        symmetryGuideView.isUserInteractionEnabled = false
        addSubview(paperView)
        addSubview(belowLayersContainer)
        addSubview(canvas)
        addSubview(aboveLayersContainer)
        addSubview(textNotesContainer)
        addSubview(symmetryGuideView)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        if canvas.frame != bounds {
            canvas.frame = bounds
        }
        syncPaperViewport()
    }

    func syncPaper(_ paper: Paper, settings: PaperSettings, deskColor: UIColor) {
        backgroundColor = layout.mode == .infinite ? paper.color : deskColor
        self.paper = paper
        paperSettings = settings
        self.deskColor = deskColor
        syncPaperViewport()
    }

    func syncSymmetry(_ mode: SymmetryMode) {
        symmetryGuideView.mode = mode
    }

    func syncPaperViewport() {
        let zoom = canvas.zoomScale
        let offset = canvas.contentOffset
        let canvasSize = layout.contentSize(viewport: bounds.size, zoom: zoom)
        if paperView.frame != bounds {
            paperView.frame = bounds
        }
        paperView.update(paper: paper, settings: paperSettings, deskColor: deskColor, layout: layout, canvasSize: canvasSize,
                         contentOffset: offset, zoom: zoom)

        let scaleTransform = CGAffineTransform(scaleX: zoom, y: zoom)
        // Layer snapshots span the whole canvas; they hold no pixels of their own, so size is free.
        let layerBounds = CGRect(origin: .zero, size: canvasSize)
        // The symmetry guides draw their own pixels, so they keep to one screen-sized page.
        let guideBounds = CGRect(origin: .zero, size: CGSize(
            width: max(840, bounds.width / zoom), height: max(1_200, bounds.height / zoom)))

        syncTextNoteViewport(zoom: zoom, offset: offset)
        for (view, unscaledBounds) in [(belowLayersContainer, layerBounds), (aboveLayersContainer, layerBounds),
                                       (symmetryGuideView as UIView, guideBounds)] {
            if view.bounds != unscaledBounds {
                view.bounds = unscaledBounds
                if view === symmetryGuideView {
                    view.setNeedsDisplay()
                }
            }
            if view.transform != scaleTransform {
                view.transform = scaleTransform
            }
            let center = CGPoint(
                x: unscaledBounds.width * zoom / 2 - offset.x,
                y: unscaledBounds.height * zoom / 2 - offset.y
            )
            if view.center != center {
                view.center = center
            }
        }
    }

    private func syncTextNoteViewport(zoom: CGFloat, offset: CGPoint) {
        guard !textNoteViews.isEmpty else { return }
        let transform = CGAffineTransform(scaleX: zoom, y: zoom)
        let position = CGPoint(x: -offset.x, y: -offset.y)
        let bounds = CGRect(origin: .zero, size: canvas.bounds.size)
        guard textNotesContainer.transform != transform || textNotesContainer.layer.position != position
                || textNotesContainer.bounds != bounds else { return }
        // Apply the same geometry used for the paper in this UIKit update.
        UIView.performWithoutAnimation {
            textNotesContainer.bounds = bounds
            textNotesContainer.transform = transform
            textNotesContainer.layer.position = position
        }
    }

    func syncTextNotes(_ notes: [CanvasTextNote], editing: UUID?, isDark: Bool) {
        let ids = Set(notes.map(\.id))
        for (id, view) in textNoteViews where !ids.contains(id) {
            view.removeFromSuperview()
            textNoteViews[id] = nil
        }
        for note in notes {
            let view = textNoteViews[note.id] ?? {
                let view = CanvasTextNoteView()
                view.onActivate = { [weak canvas] id in canvas?.onTextNoteTap?(id) }
                textNotesContainer.addSubview(view)
                textNoteViews[note.id] = view
                return view
            }()
            view.configure(note, isDark: isDark)
            view.isHidden = editing == note.id
        }
        syncTextNoteViewport(zoom: canvas.zoomScale, offset: canvas.contentOffset)
    }

    private func textNote(at point: CGPoint) -> UUID? {
        for view in textNotesContainer.subviews.reversed() {
            guard let note = view as? CanvasTextNoteView, !note.isHidden,
                  note.bounds.contains(note.convert(point, from: canvas)) else { continue }
            return note.noteID
        }
        return nil
    }

    func syncLayers(_ layers: [CanvasLayer], drawings: [UUID: PKDrawing], activeLayerID: UUID) {
        let activeIndex = layers.firstIndex(where: { $0.id == activeLayerID }) ?? 0

        let visibleLayers = layers.filter { $0.isVisible && $0.opacity > 0 && $0.id != activeLayerID }
        let validIDs = Set(visibleLayers.map(\.id))
        let pixelBudget = 3_000_000 / CGFloat(max(1, visibleLayers.count))
        for (id, view) in layerImageViews where !validIDs.contains(id) || id == activeLayerID {
            view.removeFromSuperview()
            layerImageViews[id] = nil
            lastLayerSnapshots[id] = nil
        }

        belowLayersContainer.subviews.forEach { $0.removeFromSuperview() }
        aboveLayersContainer.subviews.forEach { $0.removeFromSuperview() }

        for (index, layer) in layers.enumerated().reversed() where validIDs.contains(layer.id) {
            let imageView = layerImageViews[layer.id] ?? {
                let iv = UIImageView()
                iv.contentMode = .scaleToFill
                iv.isUserInteractionEnabled = false
                layerImageViews[layer.id] = iv
                return iv
            }()
            imageView.isHidden = !layer.isVisible
            imageView.alpha = CGFloat(layer.opacity)
            imageView.layer.compositingFilter = layer.blendMode.caCompositingFilterName

            let drawing = drawings[layer.id] ?? PKDrawing()
            let strokeCount = drawing.strokes.count
            let drawingBounds = drawing.bounds
            let rect = drawingBounds.insetBy(dx: -4, dy: -4).integral
            let scale: CGFloat
            if !rect.isEmpty && !rect.isNull && rect.width.isFinite && rect.height.isFinite {
                scale = min(window?.screen.scale ?? traitCollection.displayScale,
                            sqrt(pixelBudget / max(1, rect.width * rect.height)),
                            2048 / max(rect.width, rect.height))
            } else {
                scale = 0
            }

            let prev = lastLayerSnapshots[layer.id]
            if prev?.strokeCount != strokeCount || prev?.bounds != drawingBounds || prev?.scale != scale {
                if strokeCount > 0, scale > 0 {
                    imageView.image = drawing.image(from: rect, scale: scale)
                    imageView.frame = rect
                } else {
                    imageView.image = nil
                    imageView.frame = .zero
                }
                lastLayerSnapshots[layer.id] = (strokeCount, drawingBounds, scale)
            }

            if index > activeIndex {
                belowLayersContainer.addSubview(imageView)
            } else {
                aboveLayersContainer.addSubview(imageView)
            }
        }
    }
}

/// UIKit rendering of a text note (not editing), laid out in canvas points inside
/// a container that shares the ink layers' zoom transform. Must match the look and
/// geometry of `NoteCard` in CanvasTextOverlay.swift.
final class CanvasTextNoteView: UIView {
    static let topInset: CGFloat = 20
    static let padding: CGFloat = 6
    static let minimumWidth: CGFloat = 120

    private let label = UILabel()
    private let border = CAShapeLayer()
    private var configuredNote: CanvasTextNote?
    private var darkPaper = false

    var noteID: UUID? { configuredNote?.id }
    var onActivate: ((UUID) -> Void)?

    override init(frame: CGRect) {
        super.init(frame: frame)
        isUserInteractionEnabled = false
        isAccessibilityElement = true
        accessibilityTraits = .button
        label.numberOfLines = 0
        addSubview(label)
        border.fillColor = UIColor.clear.cgColor
        border.strokeColor = UIColor.gray.withAlphaComponent(0.28).cgColor
        border.lineWidth = 1
        border.lineDashPattern = [4, 3]
        layer.addSublayer(border)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func configure(_ note: CanvasTextNote, isDark: Bool) {
        guard configuredNote != note || darkPaper != isDark else { return }
        configuredNote = note
        darkPaper = isDark
        let textHeight = Self.measureText(of: note, with: label)
        accessibilityLabel = label.text
        label.textColor = isDark ? .white : .black
        let width = max(Self.minimumWidth, note.width)
        let textWidth = width - Self.padding * 2
        let newFrame = CGRect(x: note.x, y: note.y + Self.topInset,
                              width: width, height: textHeight + Self.padding * 2)
        if frame != newFrame { frame = newFrame }
        label.frame = CGRect(x: Self.padding, y: Self.padding, width: textWidth, height: textHeight)
        let rect = bounds.insetBy(dx: 0.5, dy: 0.5)
        border.path = UIBezierPath(roundedRect: rect, cornerRadius: 8).cgPath
    }

    static func measureText(of note: CanvasTextNote, with label: UILabel) -> CGFloat {
        label.numberOfLines = 0
        label.text = note.text.isEmpty ? "Toca para editar" : note.text
        label.font = .systemFont(ofSize: note.fontSize)
        let textWidth = max(minimumWidth, note.width) - padding * 2
        return ceil(label.sizeThatFits(CGSize(width: textWidth, height: .greatestFiniteMagnitude)).height)
    }

    override func accessibilityActivate() -> Bool {
        guard let noteID, let onActivate else { return false }
        onActivate(noteID)
        return true
    }
}

final class WritingSurface: PKCanvasView, UIGestureRecognizerDelegate {
    private var historyTaps: [UITapGestureRecognizer] = []
    private var singleTapRecognizer: UITapGestureRecognizer?
    private var textNoteTapRecognizer: UITapGestureRecognizer?

    var onSingleTap: ((CGPoint) -> Void)?
    var onHistoryTap: ((CanvasHistoryGesture) -> Void)?
    var isUsingDrawingTool: (() -> Bool)?
    var textNoteAtPoint: ((CGPoint) -> UUID?)?
    var onTextNoteTap: ((UUID) -> Void)?
    var onViewportLayout: (() -> Void)?
    var allowsSingleTapCapture = false {
        didSet {
            if allowsSingleTapCapture != oldValue {
                singleTapRecognizer?.isEnabled = allowsSingleTapCapture
            }
        }
    }

    override var editingInteractionConfiguration: UIEditingInteractionConfiguration {
        .none
    }

    override init(frame: CGRect) {
        super.init(frame: frame)
        setupGestures()
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
        setupGestures()
    }

    private func setupGestures() {
        for action in CanvasHistoryGesture.allCases {
            let tap = UITapGestureRecognizer(target: self, action: #selector(handleHistoryTap(_:)))
            tap.name = "Trazo.historyTap.\(action.rawValue)"
            tap.numberOfTouchesRequired = action.rawValue
            tap.allowedTouchTypes = [NSNumber(value: UITouch.TouchType.direct.rawValue)]
            tap.delegate = self
            tap.require(toFail: panGestureRecognizer)
            if let pinchGestureRecognizer { tap.require(toFail: pinchGestureRecognizer) }
            addGestureRecognizer(tap)
            // With finger drawing enabled, reserve a recognized history tap before ink starts.
            drawingGestureRecognizer.require(toFail: tap)
            historyTaps.append(tap)
        }
        if let undoTap = historyTaps.first, let redoTap = historyTaps.last {
            undoTap.require(toFail: redoTap)
        }

        let singleTap = UITapGestureRecognizer(target: self, action: #selector(handleSingleTap(_:)))
        singleTap.numberOfTouchesRequired = 1
        singleTap.numberOfTapsRequired = 1
        singleTap.isEnabled = false
        addGestureRecognizer(singleTap)
        singleTapRecognizer = singleTap

        let textNoteTap = UITapGestureRecognizer(target: self, action: #selector(handleTextNoteTap(_:)))
        textNoteTap.name = "Trazo.textNoteTap"
        // Finger or pointer taps edit text. The Pencil remains a drawing tool over notes.
        textNoteTap.allowedTouchTypes = [UITouch.TouchType.direct, .indirectPointer].map { NSNumber(value: $0.rawValue) }
        textNoteTap.delegate = self
        for tap in historyTaps {
            singleTap.require(toFail: tap)
            textNoteTap.require(toFail: tap)
        }
        addGestureRecognizer(textNoteTap)
        drawingGestureRecognizer.require(toFail: textNoteTap)
        textNoteTapRecognizer = textNoteTap
    }

    @objc private func handleSingleTap(_ recognizer: UITapGestureRecognizer) {
        let pt = recognizer.location(in: self)
        let zoom = max(0.5, zoomScale)
        onSingleTap?(CGPoint(x: pt.x / zoom, y: pt.y / zoom))
    }

    @objc private func handleTextNoteTap(_ recognizer: UITapGestureRecognizer) {
        if let id = textNoteAtPoint?(recognizer.location(in: self)) {
            onTextNoteTap?(id)
        }
    }

    @objc private func handleHistoryTap(_ recognizer: UITapGestureRecognizer) {
        guard recognizer.state == .recognized, canRecognizeHistoryTap,
              let gesture = CanvasHistoryGesture(rawValue: recognizer.numberOfTouchesRequired) else { return }
        onHistoryTap?(gesture)
    }

    private var canRecognizeHistoryTap: Bool {
        !isDragging && !isDecelerating && !isZooming && isUsingDrawingTool?() != true
    }

    override func gestureRecognizerShouldBegin(_ gestureRecognizer: UIGestureRecognizer) -> Bool {
        guard historyTaps.contains(where: { $0 === gestureRecognizer }) else {
            return super.gestureRecognizerShouldBegin(gestureRecognizer)
        }
        return canRecognizeHistoryTap
    }

    func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldReceive touch: UITouch) -> Bool {
        if historyTaps.contains(where: { $0 === gestureRecognizer }) {
            return touch.type == .direct && canRecognizeHistoryTap
        }
        guard gestureRecognizer === textNoteTapRecognizer else { return true }
        return !allowsSingleTapCapture && textNoteAtPoint?(touch.location(in: self)) != nil
    }

    var layout = CanvasLayout() {
        didSet { if layout != oldValue { setNeedsLayout() } }
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        let zoom = zoomScale
        let pageSize = layout.contentSize(viewport: bounds.size, zoom: zoom)
        let scaledContentSize = CGSize(width: pageSize.width * zoom, height: pageSize.height * zoom)
        if contentSize != scaledContentSize {
            contentSize = scaledContentSize
        }
        let inset = layout.contentInset(viewport: bounds.size, zoom: zoom)
        if contentInset != inset {
            contentInset = inset
        }
        onViewportLayout?()
    }

    /// Scrolls so `point` (in canvas points) sits near the top-left of the screen.
    func scroll(toCanvasPoint point: CGPoint) {
        layoutIfNeeded()
        let zoom = zoomScale
        scroll(toOffset: CGPoint(x: point.x * zoom, y: point.y * zoom))
    }

    /// Show the start of the paper without opening at the end of the extra scroll range.
    func scrollToPaperStart() {
        layoutIfNeeded()
        scroll(toOffset: CGPoint(x: min(0, (contentSize.width - bounds.width) / 2),
                                 y: min(0, (contentSize.height - bounds.height) / 2)))
    }

    func revealPaperBottom(at height: CGFloat) {
        layoutIfNeeded()
        scroll(toOffset: CGPoint(x: contentOffset.x, y: height * zoomScale - bounds.height * 0.58))
    }

    private func scroll(toOffset offset: CGPoint) {
        let inset = adjustedContentInset
        let maxX = max(-inset.left, contentSize.width + inset.right - bounds.width)
        let maxY = max(-inset.top, contentSize.height + inset.bottom - bounds.height)
        let target = CGPoint(
            x: min(max(-inset.left, offset.x), maxX),
            y: min(max(-inset.top, offset.y), maxY)
        )
        setContentOffset(target, animated: false)
    }

    #if !targetEnvironment(macCatalyst)
    private weak var palette: PKToolPicker?
    private var isTextEditingElsewhere = false
    private var textEditingObservers: [NSObjectProtocol] = []

    override func didMoveToWindow() {
        super.didMoveToWindow()
        if window != nil {
            observeTextEditing()
        } else {
            textEditingObservers.forEach(NotificationCenter.default.removeObserver)
            textEditingObservers.removeAll()
        }
        if let palette, window != nil {
            palette.setVisible(true, forFirstResponder: self)
            becomeFirstResponder()
        }
    }

    /// The Apple palette is only shown while the canvas is first responder. Editing a text note
    /// (or any other text field) takes that away and nothing gives it back, so the palette
    /// vanished after a note was edited. Reclaim it once text editing ends and none started.
    private func observeTextEditing() {
        guard textEditingObservers.isEmpty else { return }
        let center = NotificationCenter.default
        let began: [Notification.Name] = [
            UITextField.textDidBeginEditingNotification, UITextView.textDidBeginEditingNotification
        ]
        let ended: [Notification.Name] = [
            UITextField.textDidEndEditingNotification, UITextView.textDidEndEditingNotification
        ]
        for name in began {
            textEditingObservers.append(center.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                self?.isTextEditingElsewhere = true
            })
        }
        for name in ended {
            textEditingObservers.append(center.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                self?.isTextEditingElsewhere = false
                // Wait a turn: moving from one note to another ends one edit and begins the next.
                DispatchQueue.main.async { self?.reclaimPaletteFocus() }
            })
        }
    }

    private func reclaimPaletteFocus() {
        guard let palette, window != nil, !isTextEditingElsewhere, !isFirstResponder else { return }
        palette.setVisible(true, forFirstResponder: self)
        becomeFirstResponder()
    }

    /// Called from `updateUIView`, i.e. while SwiftUI is updating its view graph. Changing the
    /// first responder there makes SwiftUI re-enter the graph, detect a cycle and spin forever
    /// (the app hangs and the system kills it), so responder changes wait for the next run loop.
    func useNativePalette(_ next: PKToolPicker?) {
        guard palette !== next else { return }
        if let palette {
            palette.setVisible(false, forFirstResponder: self)
            palette.removeObserver(self)
        }
        palette = next
        if let next {
            next.addObserver(self)
            if #available(iOS 18.0, *) {
                toolPickerSelectedToolItemDidChange(next)
            } else {
                tool = next.selectedTool
            }
            isRulerActive = next.isRulerActive
        }
        DispatchQueue.main.async { [weak self] in
            guard let self, self.palette === next else { return }
            if let next {
                guard self.window != nil else { return }
                next.setVisible(true, forFirstResponder: self)
                self.becomeFirstResponder()
            } else if self.isFirstResponder {
                self.resignFirstResponder()
            }
        }
    }
    #endif
}
