import XCTest

final class NotebookTests: XCTestCase {
    @MainActor
    func testBrushHUDTogglesRepeatedlyWithOneTap() {
        let app = XCUIApplication()
        app.launch()

        let create = app.buttons["Nuevo cuaderno"].firstMatch
        XCTAssertTrue(create.waitForExistence(timeout: 10))
        create.tap()

        let brushes = app.buttons["Pinceles"].firstMatch
        XCTAssertTrue(brushes.waitForExistence(timeout: 5))
        brushes.tap()
        let inkCategory = app.buttons["Tinta"].firstMatch
        XCTAssertTrue(inkCategory.waitForExistence(timeout: 5))
        inkCategory.tap()
        let preset = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "Tinta micro")).firstMatch
        XCTAssertTrue(preset.waitForExistence(timeout: 5))
        preset.tap()

        let toggle = app.buttons["brushHUD.toggle"]
        let collapsedLabel = "Mostrar grosor y opacidad"
        let expandedLabel = "Ocultar grosor y opacidad"
        let expanded = NSPredicate(format: "label == %@", expandedLabel)
        let collapsed = NSPredicate(format: "label == %@", collapsedLabel)
        XCTAssertTrue(toggle.waitForExistence(timeout: 5))
        if toggle.label == collapsedLabel {
            toggle.tap()
            XCTAssertTrue(XCTWaiter.wait(for: [XCTNSPredicateExpectation(predicate: expanded, object: toggle)],
                                         timeout: 3) == .completed)
        }

        for _ in 0..<3 {
            toggle.tap()
            XCTAssertTrue(XCTWaiter.wait(for: [XCTNSPredicateExpectation(predicate: collapsed, object: toggle)],
                                         timeout: 3) == .completed)
            toggle.tap()
            XCTAssertTrue(XCTWaiter.wait(for: [XCTNSPredicateExpectation(predicate: expanded, object: toggle)],
                                         timeout: 3) == .completed)
        }
    }

    @MainActor
    func testCreateDrawAndReopenNotebook() {
        let app = XCUIApplication()
        app.launch()

        let create = app.buttons["Nuevo cuaderno"]
        XCTAssertTrue(create.waitForExistence(timeout: 10))
        create.tap()

        let rename = app.buttons["Cambiar nombre"]
        XCTAssertTrue(rename.waitForExistence(timeout: 5))
        rename.tap()

        let field = app.alerts.textFields.firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        let title = "Prueba \(UUID().uuidString.prefix(6))"
        field.tap()
        if let value = field.value as? String {
            field.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: value.count))
        }
        field.typeText(title)
        app.alerts.buttons["Guardar"].tap()
        XCTAssertTrue(rename.waitForExistence(timeout: 5))
        XCTAssertEqual(rename.value as? String, title)

        let canvas = app.descendants(matching: .any)["writingCanvas"].firstMatch
        XCTAssertTrue(canvas.waitForExistence(timeout: 5))
        let paperButton = app.buttons["Papel y plantilla"]
        paperButton.tap()
        let grid = app.buttons["Cuadrícula"]
        XCTAssertTrue(grid.waitForExistence(timeout: 5))
        grid.tap()
        XCTAssertEqual(paperButton.value as? String, "Cuadrícula")
        let closePaper = app.buttons["Cerrar"]
        if closePaper.exists {
            closePaper.tap()
        }

        let start = canvas.coordinate(withNormalizedOffset: CGVector(dx: 0.25, dy: 0.26))
        let end = canvas.coordinate(withNormalizedOffset: CGVector(dx: 0.68, dy: 0.43))
        start.press(forDuration: 0.05, thenDragTo: end)

        // Exit the editor or background the app so pending ink is written.
        XCUIDevice.shared.press(.home)
        app.terminate()
        app.launch()

        let reopened = app.staticTexts[title].firstMatch
        XCTAssertTrue(reopened.waitForExistence(timeout: 10))
        reopened.tap()
        XCTAssertTrue(rename.waitForExistence(timeout: 5))
        XCTAssertEqual(rename.value as? String, title)
        XCTAssertTrue(canvas.waitForExistence(timeout: 5))
    }

    @MainActor
    func testPaperTemplatesAndLayers() {
        let app = XCUIApplication()
        app.launch()

        let create = app.buttons["Nuevo cuaderno"]
        XCTAssertTrue(create.waitForExistence(timeout: 10))
        create.tap()

        let paperButton = app.buttons["Papel y plantilla"]
        XCTAssertTrue(paperButton.waitForExistence(timeout: 5))
        paperButton.tap()

        let ruled = app.buttons["Renglones"]
        XCTAssertTrue(ruled.waitForExistence(timeout: 5))
        ruled.tap()

        let grid = app.buttons["Cuadrícula"]
        XCTAssertTrue(grid.waitForExistence(timeout: 5))
        grid.tap()

        let closePaper = app.buttons["Cerrar papel y plantilla"]
        if closePaper.exists { closePaper.tap() }

        let layersButton = app.buttons["Capas"]
        XCTAssertTrue(layersButton.waitForExistence(timeout: 5))
        layersButton.tap()

        let addLayer = app.buttons["Nueva capa"]
        XCTAssertTrue(addLayer.waitForExistence(timeout: 5))
        addLayer.tap()
        XCTAssertTrue(app.staticTexts["Capa 2"].waitForExistence(timeout: 3))
    }

    @MainActor
    func testLayerActionsDoNotCrash() {
        let app = XCUIApplication()
        app.launch()

        let create = app.buttons["Nuevo cuaderno"]
        XCTAssertTrue(create.waitForExistence(timeout: 10))
        create.tap()

        let canvas = app.descendants(matching: .any)["writingCanvas"].firstMatch
        XCTAssertTrue(canvas.waitForExistence(timeout: 5))
        func draw(_ y: CGFloat) {
            canvas.coordinate(withNormalizedOffset: CGVector(dx: 0.3, dy: y))
                .press(forDuration: 0.05, thenDragTo: canvas.coordinate(withNormalizedOffset: CGVector(dx: 0.6, dy: y + 0.05)))
        }
        draw(0.3)

        let layersButton = app.buttons["Capas"]
        func openLayers() {
            XCTAssertTrue(layersButton.waitForExistence(timeout: 5))
            layersButton.tap()
        }
        func closeLayers() {
            app.coordinate(withNormalizedOffset: CGVector(dx: 0.1, dy: 0.9)).tap()
        }

        openLayers()
        app.buttons["Nueva capa"].tap()
        XCTAssertTrue(app.staticTexts["Capa 2"].waitForExistence(timeout: 3))
        closeLayers()
        draw(0.5)

        openLayers()
        app.staticTexts["Capa 1"].tap()
        closeLayers()
        draw(0.6)

        openLayers()
        app.buttons["Ocultar capa"].firstMatch.tap()
        app.buttons["Mostrar capa"].firstMatch.tap()
        let slider = app.sliders.firstMatch
        if slider.waitForExistence(timeout: 2) { slider.adjust(toNormalizedSliderPosition: 0.4) }

        app.buttons["Opciones de Capa 1"].tap()
        app.buttons["Duplicar"].tap()
        XCTAssertTrue(app.staticTexts["Capa 1 copia"].waitForExistence(timeout: 3))

        app.buttons["Opciones de Capa 1 copia"].tap()
        app.buttons["Subir capa"].tap()

        app.buttons["Opciones de Capa 2"].tap()
        app.buttons["Limpiar capa"].tap()

        app.buttons["Opciones de Capa 1 copia"].tap()
        app.buttons["Eliminar capa"].tap()
        XCTAssertTrue(app.staticTexts["Capa 1"].waitForExistence(timeout: 3))

        app.buttons["Opciones de Capa 2"].tap()
        app.buttons["Eliminar capa"].tap()
        closeLayers()
        draw(0.7)

        XCTAssertEqual(app.state, .runningForeground, "La app se cerró usando capas")
        XCTAssertTrue(canvas.exists)
    }
}
