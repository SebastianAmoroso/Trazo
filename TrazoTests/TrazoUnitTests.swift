import XCTest
import PencilKit
@testable import Trazo

final class TrazoUnitTests: XCTestCase {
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
        let pts = [
            CGPoint(x: 0, y: 0),
            CGPoint(x: 20, y: 15),
            CGPoint(x: 40, y: -12),
            CGPoint(x: 60, y: 10),
            CGPoint(x: 80, y: 0)
        ]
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
