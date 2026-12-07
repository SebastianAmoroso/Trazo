import XCTest
import PencilKit
@testable import Trazo

final class TrazoUnitTests: XCTestCase {
    @MainActor
    func testExtendedSheetKeepsItsPageWidthInLayoutAndPDF() throws {
        let regular = CanvasLayout(mode: .pages)
        let extended = CanvasLayout(mode: .pages, pageHeight: 1637)
        let viewport = CGSize(width: 900, height: 800)
        let size = extended.contentSize(viewport: viewport, zoom: 2)
        XCTAssertEqual(size.width, CanvasLayout.pageSize.width)
        XCTAssertEqual(size.height, 1637)
        XCTAssertEqual(NotebookPage(pageExtensionCount: 1).height, CanvasLayout.pageSize.height * 1.5)

        let pages = [regular, extended].map { layout in
            ExportHelper.PageContent(layers: [], drawings: [:], textNotes: [],
                                     region: ExportHelper.exportRect(layout: layout, layers: [], drawings: [:],
                                                                     textNotes: [], mediaItems: []))
        }
        let data = ExportHelper.renderPDF(pages: pages, paper: .white, settings: .default)
        let provider = try XCTUnwrap(CGDataProvider(data: data as CFData))
        let pdf = try XCTUnwrap(CGPDFDocument(provider))
        XCTAssertEqual(pdf.numberOfPages, 2)
        XCTAssertEqual(pdf.page(at: 1)?.getBoxRect(.mediaBox).size, CanvasLayout.pageSize)
        XCTAssertEqual(pdf.page(at: 2)?.getBoxRect(.mediaBox).size, size)
    }

    @MainActor
    func testHistoryGesturesUseFingerTapsAndLeaveAnActiveStrokeAlone() throws {
        let canvas = WritingSurface()
        let controls = CanvasControls()
        controls.canvas = canvas
        let coordinator = InkCanvas.Coordinator(controls: controls, drawingChanged: { _, _ in },
                                                viewportChanged: nil, onCanvasTap: nil)
        controls.activeHistoryLayerID = coordinator.activeLayerID
        canvas.isUsingDrawingTool = { coordinator.isUsingTool }

        let undo = try XCTUnwrap(canvas.gestureRecognizers?.first { $0.name == "Trazo.historyTap.2" } as? UITapGestureRecognizer)
        let redo = try XCTUnwrap(canvas.gestureRecognizers?.first { $0.name == "Trazo.historyTap.3" } as? UITapGestureRecognizer)
        XCTAssertEqual(undo.numberOfTouchesRequired, 2)
        XCTAssertEqual(redo.numberOfTouchesRequired, 3)
        for tap in [undo, redo] {
            XCTAssertEqual(tap.numberOfTapsRequired, 1)
            XCTAssertEqual(tap.allowedTouchTypes, [NSNumber(value: UITouch.TouchType.direct.rawValue)])
            XCTAssertTrue(canvas.gestureRecognizerShouldBegin(tap))
        }

        let stroke = makeStroke(points: [CGPoint(x: 10, y: 12), CGPoint(x: 20, y: 23)])
        controls.recordHistoryStep(previous: PKDrawing(), for: coordinator.activeLayerID)
        canvas.drawing = PKDrawing(strokes: [stroke])
        coordinator.canvasViewDidBeginUsingTool(canvas)
        let drawingWasEnabled = canvas.drawingGestureRecognizer.isEnabled
        XCTAssertFalse(canvas.gestureRecognizerShouldBegin(undo))
        XCTAssertFalse(canvas.gestureRecognizerShouldBegin(redo))
        coordinator.performHistoryGesture(.undo)
        XCTAssertEqual(canvas.drawing.strokes.count, 1)
        XCTAssertEqual(canvas.drawingGestureRecognizer.isEnabled, drawingWasEnabled)

        coordinator.canvasViewDidEndUsingTool(canvas)
        coordinator.performHistoryGesture(.undo)
        XCTAssertEqual(canvas.drawing.strokes.count, 0)
        coordinator.performHistoryGesture(.redo)
        XCTAssertEqual(canvas.drawing.strokes.count, 1)
    }

    @MainActor
    func testCanvasBackgroundColorOnlyPaintsOutsideThePaper() throws {
        var settings = PaperSettings.default
        settings.pattern = .blank
        let custom = CanvasDeskAppearance.custom.color(for: .white, scheme: .light, customHex: "#112233")
        let dark = CanvasDeskAppearance.dark.color(for: .white, scheme: .light, customHex: "#112233")
        XCTAssertEqual(CanvasDeskAppearance.automatic.color(for: .white, scheme: .dark, customHex: ""), dark)
        XCTAssertNotEqual(CanvasDeskAppearance.automatic.color(for: .white, scheme: .light, customHex: ""), dark)

        var pixels = [UInt8](repeating: 0, count: 8)
        try pixels.withUnsafeMutableBytes { buffer in
            let colorSpace = try XCTUnwrap(CGColorSpace(name: CGColorSpace.sRGB))
            let context = try XCTUnwrap(CGContext(data: buffer.baseAddress, width: 2, height: 1,
                                                  bitsPerComponent: 8, bytesPerRow: 8, space: colorSpace,
                                                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
            CanvasPaperPainter.paint(visible: CGRect(x: 0, y: 0, width: 2, height: 1),
                                     layout: CanvasLayout(mode: .sheet), canvasSize: CGSize(width: 1, height: 1),
                                     paper: .white, settings: settings, deskColor: custom, context: context)
        }
        XCTAssertEqual(Array(pixels[0..<4]), [255, 255, 255, 255])
        XCTAssertEqual(Array(pixels[4..<8]), [17, 34, 51, 255])
    }

    @MainActor
    func testFinishedStrokeIsSavedWithoutReplacingInkUnderAnActiveTool() {
        let canvas = WritingSurface()
        let controls = CanvasControls()
        controls.canvas = canvas
        controls.useTrazoBrush()
        controls.quickShapeEnabled = false
        controls.symmetryMode = .quadrant
        var savedStrokeCounts: [Int] = []
        let coordinator = InkCanvas.Coordinator(controls: controls, drawingChanged: { _, drawing in
            savedStrokeCounts.append(drawing.strokes.count)
        }, viewportChanged: nil, onCanvasTap: nil)
        controls.activeHistoryLayerID = coordinator.activeLayerID

        let first = makeStroke(points: [CGPoint(x: 100, y: 100), CGPoint(x: 150, y: 150)])
        let second = makeStroke(points: [CGPoint(x: 170, y: 170), CGPoint(x: 200, y: 200)])
        coordinator.canvasViewDidBeginUsingTool(canvas)
        canvas.drawing = PKDrawing(strokes: [first])
        coordinator.canvasViewDrawingDidChange(canvas)
        XCTAssertEqual(canvas.drawing.strokes.count, 1)
        XCTAssertEqual(savedStrokeCounts, [1])

        coordinator.canvasViewDidEndUsingTool(canvas)
        canvas.drawing = PKDrawing(strokes: [first, second])
        coordinator.canvasViewDrawingDidChange(canvas)
        XCTAssertEqual(canvas.drawing.strokes.count, 5)
        XCTAssertEqual(savedStrokeCounts, [1, 5])

        controls.undo()
        XCTAssertEqual(canvas.drawing.strokes.count, 1)
        controls.redo()
        XCTAssertEqual(canvas.drawing.strokes.count, 5)
    }

    @MainActor
    func testTextNoteTapLeavesPencilTouchesForDrawing() throws {
        let canvas = WritingSurface()
        let tap = try XCTUnwrap(canvas.gestureRecognizers?.first { $0.name == "Trazo.textNoteTap" })
        XCTAssertTrue(tap.allowedTouchTypes.contains(NSNumber(value: UITouch.TouchType.direct.rawValue)))
        XCTAssertTrue(tap.allowedTouchTypes.contains(NSNumber(value: UITouch.TouchType.indirectPointer.rawValue)))
        XCTAssertFalse(tap.allowedTouchTypes.contains(NSNumber(value: UITouch.TouchType.pencil.rawValue)))
    }

    @MainActor
    func testPaperCanReachFourMarginsWithoutBouncing() throws {
        let container = CanvasContainerView(frame: CGRect(x: 0, y: 0, width: 900, height: 800))
        let canvas = container.canvas
        canvas.contentInsetAdjustmentBehavior = .never
        canvas.minimumZoomScale = 0.5
        canvas.maximumZoomScale = 5
        container.layoutIfNeeded()
        XCTAssertFalse(canvas.bounces)
        XCTAssertFalse(canvas.bouncesZoom)

        let note = CanvasTextNote(x: 32, y: 40)
        container.syncTextNotes([note], editing: nil, isDark: false)
        let noteView = try XCTUnwrap(container.subviews.lazy.flatMap(\.subviews)
            .compactMap { $0 as? CanvasTextNoteView }.first)

        for mode in [CanvasLayoutMode.sheet, .pages] {
            container.layout = CanvasLayout(mode: mode)
            for zoom in [0.5, 1, 2] {
                canvas.setZoomScale(zoom, animated: false)
                canvas.setNeedsLayout()
                canvas.layoutIfNeeded()

                let inset = canvas.contentInset
                XCTAssertGreaterThanOrEqual(inset.top, CanvasLayout.edgeClearance.top)
                XCTAssertGreaterThanOrEqual(inset.left, CanvasLayout.edgeClearance.left)
                XCTAssertGreaterThanOrEqual(inset.bottom, CanvasLayout.edgeClearance.bottom)
                XCTAssertGreaterThanOrEqual(inset.right, CanvasLayout.edgeClearance.right)

                let min = CGPoint(x: -inset.left, y: -inset.top)
                let max = CGPoint(x: canvas.contentSize.width + inset.right - canvas.bounds.width,
                                  y: canvas.contentSize.height + inset.bottom - canvas.bounds.height)
                XCTAssertGreaterThanOrEqual(max.x - min.x, CanvasLayout.edgeClearance.left + CanvasLayout.edgeClearance.right)
                XCTAssertGreaterThanOrEqual(max.y - min.y, CanvasLayout.edgeClearance.top + CanvasLayout.edgeClearance.bottom)

                for (target, expected) in [(CGPoint(x: -10_000, y: 10_000), CGPoint(x: min.x, y: max.y)),
                                           (CGPoint(x: 10_000, y: -10_000), CGPoint(x: max.x, y: min.y))] {
                    canvas.scroll(toCanvasPoint: target)
                    container.syncPaperViewport()
                    XCTAssertEqual(canvas.contentOffset.x, expected.x, accuracy: 0.01)
                    XCTAssertEqual(canvas.contentOffset.y, expected.y, accuracy: 0.01)
                    let point = noteView.convert(CGPoint.zero, to: container)
                    XCTAssertEqual(point.x + expected.x, note.x * zoom, accuracy: 0.01)
                    XCTAssertEqual(point.y + expected.y, (note.y + CanvasTextNoteView.topInset) * zoom, accuracy: 0.01)
                }
                canvas.scrollToPaperStart()
                let paperStart = CGPoint(x: Swift.min(0, (canvas.contentSize.width - canvas.bounds.width) / 2),
                                         y: Swift.min(0, (canvas.contentSize.height - canvas.bounds.height) / 2))
                XCTAssertEqual(canvas.contentOffset.x, paperStart.x, accuracy: 0.01)
                XCTAssertEqual(canvas.contentOffset.y, paperStart.y, accuracy: 0.01)
            }
        }
    }

    @MainActor
    func testTextNoteKeepsItsPagePositionThroughPanAndZoom() throws {
        let container = CanvasContainerView(frame: CGRect(x: 0, y: 0, width: 400, height: 500))
        let canvas = container.canvas
        canvas.minimumZoomScale = 0.25
        canvas.maximumZoomScale = 5
        container.layout = CanvasLayout(mode: .pages)
        container.layoutIfNeeded()

        let note = CanvasTextNote(x: 140, y: 160)
        container.syncTextNotes([note], editing: nil, isDark: false)
        let noteView = try XCTUnwrap(container.subviews.lazy.flatMap(\.subviews)
            .compactMap { $0 as? CanvasTextNoteView }.first)

        for (zoom, offset) in [(1.0, CGPoint(x: -40, y: 60)), (2.25, CGPoint(x: 190, y: 245)),
                               (0.4, CGPoint(x: -32, y: -20)), (1.0, CGPoint(x: 70, y: 30))] {
            canvas.setZoomScale(zoom, animated: false)
            canvas.setContentOffset(offset, animated: false)
            canvas.layoutIfNeeded()
            container.syncPaperViewport()

            let actual = noteView.convert(CGPoint.zero, to: container)
            let expected = CGPoint(x: note.x * canvas.zoomScale - canvas.contentOffset.x,
                                   y: (note.y + CanvasTextNoteView.topInset) * canvas.zoomScale - canvas.contentOffset.y)
            XCTAssertEqual(actual.x, expected.x, accuracy: 0.01)
            XCTAssertEqual(actual.y, expected.y, accuracy: 0.01)
            let tap = noteView.convert(CGPoint(x: 8, y: 8), to: canvas)
            XCTAssertEqual(canvas.textNoteAtPoint?(tap), note.id)
        }
    }

    private func makeStroke(points: [CGPoint], color: UIColor = .black, width: CGFloat = 3.0) -> PKStroke {
        let strokePoints = points.enumerated().map { idx, pt in
            PKStrokePoint(
                location: pt,
                timeOffset: TimeInterval(idx) * 0.01,
                size: CGSize(width: width, height: width),
                opacity: 1.0,
                force: 1.0,
                azimuth: 0,
                altitude: .pi / 2
            )
        }
        let ink = PKInk(.pen, color: color)
        return PKStroke(ink: ink, path: PKStrokePath(controlPoints: strokePoints, creationDate: Date()))
    }

    func testPaperContrastAdaptationPreservesColorsAndFlipsMonochrome() {
        let whiteStroke = makeStroke(points: [CGPoint(x: 10, y: 10), CGPoint(x: 80, y: 80)], color: .white)
        let blueStroke = makeStroke(points: [CGPoint(x: 20, y: 20), CGPoint(x: 90, y: 90)], color: .systemBlue)
        let drawing = PKDrawing(strokes: [whiteStroke, blueStroke])

        let adaptedToLight = Paper.adaptDrawing(drawing, from: .charcoal, to: .white)
        XCTAssertEqual(adaptedToLight.strokes.count, 2)

        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        adaptedToLight.strokes[0].ink.color.getRed(&r, green: &g, blue: &b, alpha: &a)
        XCTAssertLessThan(r, 0.25)

        var br: CGFloat = 0, bg: CGFloat = 0, bb: CGFloat = 0, ba: CGFloat = 0
        adaptedToLight.strokes[1].ink.color.getRed(&br, green: &bg, blue: &bb, alpha: &ba)
        XCTAssertGreaterThan(bb, 0.7)
    }

    func testQuickShapeSnapsStraightLine() {
        let pts = (0...12).map { i in
            CGPoint(x: CGFloat(i) * 12, y: 50 + (i % 2 == 0 ? 1.5 : -1.5))
        }
        let stroke = makeStroke(points: pts)
        let snapped = QuickShapeEngine.snap(stroke)
        XCTAssertNotNil(snapped)
    }

    func testStrokeStabilizerPreservesEndpoints() {
        let pts = (0..<22).map { CGPoint(x: $0 * 4, y: ($0 % 2 == 0) ? 3 : -3) }
        let stroke = makeStroke(points: pts)
        let stabilized = StrokeStabilizer.stabilize(stroke, amount: 0.75)
        XCTAssertNotNil(stabilized)
        XCTAssertEqual(stabilized?.path[0].location, pts.first)
        XCTAssertEqual(stabilized?.path[(stabilized?.path.count ?? 1) - 1].location, pts.last)
    }

    func testSymmetryGeneratesMirrors() {
        let stroke = makeStroke(points: [CGPoint(x: 100, y: 100), CGPoint(x: 150, y: 150)])
        let quad = SymmetryEngine.mirroredStrokes(for: stroke, mode: .quadrant, canvasSize: CGSize(width: 840, height: 1200))
        XCTAssertEqual(quad.count, 3)
        let radial = SymmetryEngine.mirroredStrokes(for: stroke, mode: .radial, canvasSize: CGSize(width: 840, height: 1200))
        XCTAssertEqual(radial.count, 7)
    }

    @MainActor
    func testCanvasControlsUndoRedoBeyondFourSteps() {
        let controls = CanvasControls()
        let canvas = PKCanvasView()
        let layerID = UUID()
        controls.canvas = canvas
        controls.activeHistoryLayerID = layerID

        var current = PKDrawing()
        for i in 0..<10 {
            let previous = current
            let stroke = makeStroke(points: [CGPoint(x: i * 10, y: 10), CGPoint(x: i * 10 + 5, y: 20)])
            current.strokes.append(stroke)
            canvas.drawing = current
            controls.recordHistoryStep(previous: previous, for: layerID)
        }

        XCTAssertEqual(canvas.drawing.strokes.count, 10)
        for step in stride(from: 9, through: 0, by: -1) {
            controls.undo()
            XCTAssertEqual(canvas.drawing.strokes.count, step)
        }
        XCTAssertFalse(controls.canUndo)
        XCTAssertTrue(controls.canRedo)

        for step in 1...10 {
            controls.redo()
            XCTAssertEqual(canvas.drawing.strokes.count, step)
        }
        XCTAssertFalse(controls.canRedo)
    }

    @MainActor
    func testUndoneStrokesStayUndoneWhenWritingAgain() {
        let controls = CanvasControls()
        let canvas = PKCanvasView()
        let layerID = UUID()
        controls.canvas = canvas
        controls.activeHistoryLayerID = layerID

        var current = PKDrawing()
        for i in 0..<5 {
            let previous = current
            current.strokes.append(makeStroke(points: [CGPoint(x: i * 12, y: 10), CGPoint(x: i * 12 + 6, y: 20)]))
            canvas.drawing = current
            controls.recordHistoryStep(previous: previous, for: layerID)
        }

        // Undo 3 strokes -> 2 remain
        controls.undo()
        controls.undo()
        controls.undo()
        XCTAssertEqual(canvas.drawing.strokes.count, 2)

        // Draw a new stroke -> 3 strokes total (must NOT bring back the 3 undone strokes)
        let beforeNew = canvas.drawing
        var afterNew = beforeNew
        afterNew.strokes.append(makeStroke(points: [CGPoint(x: 200, y: 200), CGPoint(x: 220, y: 220)]))
        canvas.drawing = afterNew
        controls.recordHistoryStep(previous: beforeNew, for: layerID)

        XCTAssertEqual(canvas.drawing.strokes.count, 3)
        XCTAssertFalse(controls.canRedo)
    }
}
