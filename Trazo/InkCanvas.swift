import SwiftUI
import PencilKit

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

    func makeCoordinator() -> Coordinator {
        Coordinator(controls: controls, drawingChanged: drawingChanged, viewportChanged: viewportChanged)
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
        canvas.drawing = drawings[activeLayerID] ?? PKDrawing()
        container.syncPaper(paper, settings: paperSettings)
        container.syncLayers(layers, drawings: drawings, activeLayerID: activeLayerID)
        canvas.delegate = context.coordinator
        canvas.onTwoFingerTap = { [weak controls] in controls?.undo() }
        canvas.onThreeFingerTap = { [weak controls] in controls?.redo() }
        controls.canvas = canvas
        return container
    }

    func updateUIView(_ container: CanvasContainerView, context: Context) {
        let canvas = container.canvas
        container.syncPaper(paper, settings: paperSettings)

        let coordinator = context.coordinator
        coordinator.viewportChanged = viewportChanged

        if coordinator.activeLayerID != activeLayerID {
            coordinator.isSwitchingLayer = true
            coordinator.activeLayerID = activeLayerID
            canvas.drawing = drawings[activeLayerID] ?? PKDrawing()
            canvas.undoManager?.removeAllActions()
            Task { @MainActor [weak controls] in controls?.refreshHistory() }
            coordinator.isSwitchingLayer = false
        }

        container.syncLayers(layers, drawings: drawings, activeLayerID: activeLayerID)
        container.syncPaperViewport()

        if coordinator.lastResetZoomTrigger != controls.resetZoomTrigger {
            coordinator.lastResetZoomTrigger = controls.resetZoomTrigger
            canvas.setZoomScale(1.0, animated: true)
        }

        let activeLayer = layers.first(where: { $0.id == activeLayerID })
        let activeVisible = activeLayer?.isVisible ?? true
        let activeOpacity = CGFloat(activeLayer?.opacity ?? 1.0)
        canvas.isHidden = !activeVisible
        canvas.alpha = activeOpacity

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
            canvas.isDrawingEnabled = activeVisible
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
        var activeLayerID: UUID = UUID()
        var isSwitchingLayer = false
        var lastResetZoomTrigger = 0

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
            viewportChanged: ((CGPoint, CGFloat) -> Void)?
        ) {
            self.controls = controls
            self.drawingChanged = drawingChanged
            self.viewportChanged = viewportChanged
        }

        func canvasViewDrawingDidChange(_ canvasView: PKCanvasView) {
            guard !isSwitchingLayer else { return }
            drawingChanged(activeLayerID, canvasView.drawing)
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
    private let paperPatternView = PaperPatternView()
    private let belowLayersContainer = UIView()
    let canvas = WritingSurface()
    private let aboveLayersContainer = UIView()

    private var layerImageViews: [UUID: UIImageView] = [:]
    private var lastLayerSnapshots: [UUID: (strokeCount: Int, bounds: CGRect)] = [:]

    override init(frame: CGRect) {
        super.init(frame: frame)
        clipsToBounds = true
        paperPatternView.isUserInteractionEnabled = false
        belowLayersContainer.isUserInteractionEnabled = false
        aboveLayersContainer.isUserInteractionEnabled = false
        addSubview(paperPatternView)
        addSubview(belowLayersContainer)
        addSubview(canvas)
        addSubview(aboveLayersContainer)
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
        backgroundColor = paper.color
        paperPatternView.paper = paper
        paperPatternView.settings = settings
    }

    func syncPaperViewport() {
        let zoom = max(0.5, canvas.zoomScale)
        let pageSize = CGSize(
            width: max(840, bounds.width / zoom),
            height: max(1_200, bounds.height / zoom)
        )
        let unscaledBounds = CGRect(origin: .zero, size: pageSize)
        let scaleTransform = CGAffineTransform(scaleX: zoom, y: zoom)
        let scaledSize = CGSize(width: pageSize.width * zoom, height: pageSize.height * zoom)
        let centerPoint = CGPoint(
            x: scaledSize.width / 2 - canvas.contentOffset.x,
            y: scaledSize.height / 2 - canvas.contentOffset.y
        )

        for view in [paperPatternView, belowLayersContainer, aboveLayersContainer] {
            if view.bounds != unscaledBounds {
                view.bounds = unscaledBounds
                if view === paperPatternView {
                    paperPatternView.setNeedsDisplay()
                }
            }
            if view.transform != scaleTransform {
                view.transform = scaleTransform
            }
            if view.center != centerPoint {
                view.center = centerPoint
            }
        }
    }

    func syncLayers(_ layers: [CanvasLayer], drawings: [UUID: PKDrawing], activeLayerID: UUID) {
        let activeIndex = layers.firstIndex(where: { $0.id == activeLayerID }) ?? 0
        let zoom = max(0.5, canvas.zoomScale)
        let pageRect = CGRect(
            origin: .zero,
            size: CGSize(width: max(840, bounds.width / zoom), height: max(1_200, bounds.height / zoom))
        )

        let validIDs = Set(layers.map(\.id))
        for (id, view) in layerImageViews where !validIDs.contains(id) || id == activeLayerID {
            view.removeFromSuperview()
            layerImageViews[id] = nil
            lastLayerSnapshots[id] = nil
        }

        belowLayersContainer.subviews.forEach { $0.removeFromSuperview() }
        aboveLayersContainer.subviews.forEach { $0.removeFromSuperview() }

        for (index, layer) in layers.enumerated().reversed() where layer.id != activeLayerID {
            let imageView = layerImageViews[layer.id] ?? {
                let iv = UIImageView(frame: pageRect)
                iv.contentMode = .topLeft
                iv.isUserInteractionEnabled = false
                layerImageViews[layer.id] = iv
                return iv
            }()
            imageView.frame = pageRect
            imageView.isHidden = !layer.isVisible
            imageView.alpha = CGFloat(layer.opacity)

            let drawing = drawings[layer.id] ?? PKDrawing()
            let strokeCount = drawing.strokes.count
            let drawingBounds = drawing.bounds
            let prev = lastLayerSnapshots[layer.id]
            if prev?.strokeCount != strokeCount || prev?.bounds != drawingBounds || imageView.image == nil {
                if drawing.strokes.isEmpty {
                    imageView.image = nil
                } else {
                    imageView.image = drawing.image(from: pageRect, scale: UIScreen.main.scale)
                }
                lastLayerSnapshots[layer.id] = (strokeCount, drawingBounds)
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

    var onTwoFingerTap: (() -> Void)?
    var onThreeFingerTap: (() -> Void)?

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

    override func layoutSubviews() {
        super.layoutSubviews()
        let zoom = max(0.5, zoomScale)
        let pageSize = CGSize(
            width: max(840, bounds.width / zoom),
            height: max(1_200, bounds.height / zoom)
        )
        let scaledContentSize = CGSize(width: pageSize.width * zoom, height: pageSize.height * zoom)
        if contentSize != scaledContentSize {
            contentSize = scaledContentSize
        }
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
