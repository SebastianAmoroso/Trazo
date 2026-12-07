import SwiftUI
import PencilKit

/// Asks the canvas to reload the active layer's drawing (after content was moved between
/// canvas modes) and optionally scroll to a point, given in canvas points.
struct CanvasReload: Equatable {
    var token = 0
    var scrollTo: CGPoint?
}

struct InkCanvas: UIViewRepresentable {
    let layers: [CanvasLayer]
    let drawings: [UUID: PKDrawing]
    let activeLayerID: UUID
    let controls: CanvasControls
    let paper: Paper
    let paperSettings: PaperSettings
    let drawWithFinger: Bool
    let drawingChanged: (UUID, PKDrawing) -> Void
    var viewportChanged: ((CGPoint, CGFloat) -> Void)? = nil
    var onCanvasTap: ((CGPoint) -> Void)? = nil
    var layout = CanvasLayout()
    var reload = CanvasReload()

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
        canvas.bouncesZoom = true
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
        container.syncPaper(paper, settings: paperSettings)
        container.syncSymmetry(controls.symmetryMode)
        container.syncLayers(layers, drawings: drawings, activeLayerID: activeLayerID)
        canvas.delegate = context.coordinator
        canvas.onTwoFingerTap = { [weak controls] in controls?.undo() }
        canvas.onThreeFingerTap = { [weak controls] in controls?.redo() }
        canvas.onSingleTap = { [weak coordinator = context.coordinator] point in
            coordinator?.onCanvasTap?(point)
        }
        controls.canvas = canvas
        return container
    }

    func updateUIView(_ container: CanvasContainerView, context: Context) {
        let canvas = container.canvas
        container.layout = layout
        container.syncPaper(paper, settings: paperSettings)
        container.syncSymmetry(controls.symmetryMode)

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
                DispatchQueue.main.async { [weak canvas] in canvas?.scroll(toCanvasPoint: target) }
            }
        }

        container.syncLayers(layers, drawings: drawings, activeLayerID: activeLayerID)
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

        #if targetEnvironment(macCatalyst)
        canvas.drawingPolicy = .anyInput
        #else
        canvas.drawingPolicy = drawWithFinger ? .anyInput : .pencilOnly
        if controls.mode == .native {
            canvas.useNativePalette(controls.showsNativePalette ? coordinator.palette : nil)
            return
        }
        canvas.useNativePalette(nil)
        #endif
        if #available(iOS 18.0, *) {
            canvas.isDrawingEnabled = activeVisible && !activeLocked && controls.mode != .eyedropper && controls.mode != .fill && controls.mode != .laser && controls.mode != .lasso
        }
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

        func canvasViewDrawingDidChange(_ canvasView: PKCanvasView) {
            guard !isSwitchingLayer else { return }
            var currentDrawing = canvasView.drawing
            let newCount = currentDrawing.strokes.count

            if controls?.isApplyingProgrammaticDrawing != true,
               newCount == lastStrokeCount + 1,
               let lastStroke = currentDrawing.strokes.last {
                var modified = false
                var primaryStroke = lastStroke
                let previousDrawing = PKDrawing(strokes: Array(currentDrawing.strokes.prefix(lastStrokeCount)))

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
                    let cover = canvasView.snapshotView(afterScreenUpdates: false)
                    if let cover {
                        cover.frame = canvasView.frame
                        cover.isUserInteractionEnabled = false
                        canvasView.superview?.insertSubview(cover, aboveSubview: canvasView)
                    }
                    isSwitchingLayer = true
                    CATransaction.begin()
                    CATransaction.setDisableActions(true)
                    currentDrawing = PKDrawing(strokes: currentDrawing.strokes)
                    UIView.performWithoutAnimation {
                        canvasView.drawing = currentDrawing
                    }
                    CATransaction.commit()
                    isSwitchingLayer = false
                    if let cover {
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.08) {
                            cover.removeFromSuperview()
                        }
                    }
                }
            }

            let changed = currentDrawing.strokes.count != lastCommittedDrawing.strokes.count
                || currentDrawing.bounds != lastCommittedDrawing.bounds
            if controls?.isApplyingProgrammaticDrawing != true, changed {
                if canvasView.undoManager?.isUndoing == true {
                    controls?.noteNativeUndo(previous: lastCommittedDrawing, for: activeLayerID)
                } else if canvasView.undoManager?.isRedoing == true {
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
    private let symmetryGuideView = SymmetryGuideView()

    private var layerImageViews: [UUID: UIImageView] = [:]
    private var lastLayerSnapshots: [UUID: (strokeCount: Int, bounds: CGRect, scale: CGFloat)] = [:]
    private var paper: Paper = .white
    private var paperSettings: PaperSettings = .default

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
        belowLayersContainer.isUserInteractionEnabled = false
        aboveLayersContainer.isUserInteractionEnabled = false
        symmetryGuideView.isUserInteractionEnabled = false
        addSubview(paperView)
        addSubview(belowLayersContainer)
        addSubview(canvas)
        addSubview(aboveLayersContainer)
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

    func syncPaper(_ paper: Paper, settings: PaperSettings) {
        backgroundColor = layout.mode == .pages ? CanvasPaperPainter.deskColor(for: paper) : paper.color
        self.paper = paper
        paperSettings = settings
        syncPaperViewport()
    }

    func syncSymmetry(_ mode: SymmetryMode) {
        symmetryGuideView.mode = mode
    }

    func syncPaperViewport() {
        let zoom = max(0.5, canvas.zoomScale)
        let canvasSize = layout.contentSize(viewport: bounds.size, zoom: zoom)
        if paperView.frame != bounds {
            paperView.frame = bounds
        }
        paperView.update(paper: paper, settings: paperSettings, layout: layout, canvasSize: canvasSize,
                         contentOffset: canvas.contentOffset, zoom: zoom)

        let scaleTransform = CGAffineTransform(scaleX: zoom, y: zoom)
        // Layer snapshots span the whole canvas; they hold no pixels of their own, so size is free.
        let layerBounds = CGRect(origin: .zero, size: canvasSize)
        // The symmetry guides draw their own pixels, so they keep to one screen-sized page.
        let guideBounds = CGRect(origin: .zero, size: CGSize(
            width: max(840, bounds.width / zoom), height: max(1_200, bounds.height / zoom)))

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
                x: unscaledBounds.width * zoom / 2 - canvas.contentOffset.x,
                y: unscaledBounds.height * zoom / 2 - canvas.contentOffset.y
            )
            if view.center != center {
                view.center = center
            }
        }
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

final class WritingSurface: PKCanvasView, UIGestureRecognizerDelegate {
    private var twoFingerTapRecognizer: UITapGestureRecognizer?
    private var threeFingerTapRecognizer: UITapGestureRecognizer?
    private var singleTapRecognizer: UITapGestureRecognizer?

    var onTwoFingerTap: (() -> Void)?
    var onThreeFingerTap: (() -> Void)?
    var onSingleTap: ((CGPoint) -> Void)?
    var allowsSingleTapCapture = false {
        didSet { singleTapRecognizer?.isEnabled = allowsSingleTapCapture }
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
        let threeFingerTap = UITapGestureRecognizer(target: self, action: #selector(handleThreeFingerTap))
        threeFingerTap.numberOfTouchesRequired = 3
        threeFingerTap.numberOfTapsRequired = 1
        threeFingerTap.allowedTouchTypes = [NSNumber(value: UITouch.TouchType.direct.rawValue)]
        threeFingerTap.cancelsTouchesInView = false
        threeFingerTap.delaysTouchesBegan = false
        threeFingerTap.delegate = self
        addGestureRecognizer(threeFingerTap)
        threeFingerTapRecognizer = threeFingerTap

        let twoFingerTap = UITapGestureRecognizer(target: self, action: #selector(handleTwoFingerTap))
        twoFingerTap.numberOfTouchesRequired = 2
        twoFingerTap.numberOfTapsRequired = 1
        twoFingerTap.allowedTouchTypes = [NSNumber(value: UITouch.TouchType.direct.rawValue)]
        twoFingerTap.cancelsTouchesInView = false
        twoFingerTap.delaysTouchesBegan = false
        twoFingerTap.require(toFail: threeFingerTap)
        twoFingerTap.delegate = self
        addGestureRecognizer(twoFingerTap)
        twoFingerTapRecognizer = twoFingerTap

        let singleTap = UITapGestureRecognizer(target: self, action: #selector(handleSingleTap(_:)))
        singleTap.numberOfTouchesRequired = 1
        singleTap.numberOfTapsRequired = 1
        singleTap.isEnabled = false
        addGestureRecognizer(singleTap)
        singleTapRecognizer = singleTap
    }

    @objc private func handleSingleTap(_ recognizer: UITapGestureRecognizer) {
        let pt = recognizer.location(in: self)
        let zoom = max(0.5, zoomScale)
        onSingleTap?(CGPoint(x: pt.x / zoom, y: pt.y / zoom))
    }

    func gestureRecognizer(
        _ gestureRecognizer: UIGestureRecognizer,
        shouldRecognizeSimultaneouslyWith otherGestureRecognizer: UIGestureRecognizer
    ) -> Bool {
        if gestureRecognizer === twoFingerTapRecognizer || gestureRecognizer === threeFingerTapRecognizer {
            return true
        }
        return false
    }

    @objc private func handleTwoFingerTap() {
        performAfterCancellingStroke(onTwoFingerTap)
    }

    @objc private func handleThreeFingerTap() {
        performAfterCancellingStroke(onThreeFingerTap)
    }

    /// With finger drawing on, the first finger of an undo/redo tap starts a live stroke.
    /// Undoing while PencilKit still holds that stroke leaves its stale rendering on screen,
    /// so the stroke is cancelled first and the action runs once PencilKit has settled.
    private func performAfterCancellingStroke(_ action: (() -> Void)?) {
        drawingGestureRecognizer.isEnabled = false
        drawingGestureRecognizer.isEnabled = true
        DispatchQueue.main.async { action?() }
    }

    var layout = CanvasLayout() {
        didSet { if layout != oldValue { setNeedsLayout() } }
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        let zoom = max(0.5, zoomScale)
        let pageSize = layout.contentSize(viewport: bounds.size, zoom: zoom)
        let scaledContentSize = CGSize(width: pageSize.width * zoom, height: pageSize.height * zoom)
        if contentSize != scaledContentSize {
            contentSize = scaledContentSize
        }
        let inset = layout.contentInset(viewport: bounds.size, zoom: zoom)
        if contentInset != inset {
            contentInset = inset
        }
    }

    /// Scrolls so `point` (in canvas points) sits near the top-left of the screen.
    func scroll(toCanvasPoint point: CGPoint) {
        layoutIfNeeded()
        let zoom = max(0.5, zoomScale)
        let maxX = max(-contentInset.left, contentSize.width + contentInset.right - bounds.width)
        let maxY = max(-contentInset.top, contentSize.height + contentInset.bottom - bounds.height)
        let target = CGPoint(
            x: min(max(-contentInset.left, point.x * zoom), maxX),
            y: min(max(-contentInset.top, point.y * zoom), maxY)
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
