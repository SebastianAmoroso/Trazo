import XCTest
import PencilKit
@testable import Trazo

final class NotebookPersistenceTests: XCTestCase {
    private func temporaryLibrary() throws -> URL {
        let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        addTeardownBlock { try FileManager.default.removeItem(at: directory) }
        return directory
    }

    private func drawing() -> PKDrawing {
        let points = [CGPoint(x: 10, y: 15), CGPoint(x: 80, y: 50)].enumerated().map { index, point in
            PKStrokePoint(location: point, timeOffset: Double(index) * 0.1, size: CGSize(width: 3, height: 3),
                          opacity: 1, force: 1, azimuth: 0, altitude: 1)
        }
        return PKDrawing(strokes: [
            PKStroke(ink: PKInk(.pen, color: .black), path: PKStrokePath(controlPoints: points, creationDate: Date()))
        ])
    }

    @MainActor
    func testLegacyMigrationKeepsOriginalInkVisible() throws {
        let directory = try temporaryLibrary()
        let store = NotebookStore(directory: directory)
        let notebook = try XCTUnwrap(store.createNotebook())
        try drawing().dataRepresentation().write(to: directory.appending(path: "\(notebook.id.uuidString).drawing"))

        let legacy = try store.layerState(for: notebook.id)
        XCTAssertEqual(legacy.drawings.values.flatMap(\.strokes).count, 1)
        let page = try XCTUnwrap(store.pages(for: notebook.id).first)
        let migrated = try NotebookStore(directory: directory).pageLayerState(for: notebook.id, pageID: page.id)
        XCTAssertEqual(migrated.drawings.values.flatMap(\.strokes).count, 1)
    }

    @MainActor
    func testFailedLibraryWriteKeepsFilesOfUnremovedNotebook() throws {
        let directory = try temporaryLibrary()
        let store = NotebookStore(directory: directory)
        let notebook = try XCTUnwrap(store.createNotebook())
        let inkURL = directory.appending(path: "\(notebook.id.uuidString).drawing")
        try drawing().dataRepresentation().write(to: inkURL)
        try Data("contenido inválido".utf8).write(to: directory.appending(path: "notebooks.json"))

        store.deleteNotebook(notebook.id)
        XCTAssertNotNil(store.libraryError)
        XCTAssertTrue(store.notebooks.contains { $0.id == notebook.id })
        XCTAssertTrue(FileManager.default.fileExists(atPath: inkURL.path))
    }

    @MainActor
    func testPreviouslyMigratedNotebookRecoversInkFromLegacyFile() throws {
        let directory = try temporaryLibrary()
        let original = NotebookStore(directory: directory)
        let notebook = try XCTUnwrap(original.createNotebook())
        let legacyURL = directory.appending(path: "\(notebook.id.uuidString).drawing")
        try drawing().dataRepresentation().write(to: legacyURL)
        let page = try XCTUnwrap(original.pages(for: notebook.id).first)
        let layer = try XCTUnwrap(page.layers.first)
        let inkURL = directory.appending(path: "\(notebook.id.uuidString)_\(layer.id.uuidString).drawing")
        try FileManager.default.removeItem(at: inkURL)
        let reopened = NotebookStore(directory: directory)
        let restored = try reopened.pageLayerState(for: notebook.id, pageID: page.id)
        XCTAssertEqual(restored.drawings[layer.id]?.strokes.count, 1)

        reopened.queuePageLayerDrawing(PKDrawing(), layerID: layer.id, layers: page.layers,
                                       for: notebook.id, pageID: page.id)
        reopened.flushDrawings()
        let erased = try NotebookStore(directory: directory).pageLayerState(for: notebook.id, pageID: page.id)
        XCTAssertEqual(erased.drawings[layer.id]?.strokes.count, 0)
        XCTAssertTrue(FileManager.default.fileExists(atPath: legacyURL.path))
    }

    @MainActor
    func testFailedPageDeletionKeepsItsInk() throws {
        let directory = try temporaryLibrary()
        let store = NotebookStore(directory: directory)
        let notebook = try XCTUnwrap(store.createNotebook())
        let page = try XCTUnwrap(store.pages(for: notebook.id).first)
        let layer = try XCTUnwrap(page.layers.first)
        _ = try XCTUnwrap(store.addPage(for: notebook.id))
        let inkURL = directory.appending(path: "\(notebook.id.uuidString)_\(layer.id.uuidString).drawing")
        try drawing().dataRepresentation().write(to: inkURL)
        try Data("contenido inválido".utf8).write(to: directory.appending(path: "notebooks.json"))

        store.deletePage(page.id, for: notebook.id)
        XCTAssertNotNil(store.libraryError)
        XCTAssertTrue(store.pages(for: notebook.id).contains { $0.id == page.id })
        XCTAssertTrue(FileManager.default.fileExists(atPath: inkURL.path))
    }

    @MainActor
    func testDuplicatingNotebookKeepsAllPages() throws {
        let directory = try temporaryLibrary()
        let store = NotebookStore(directory: directory)
        let notebook = try XCTUnwrap(store.createNotebook())
        let first = try XCTUnwrap(store.pages(for: notebook.id).first)
        let second = try XCTUnwrap(store.addPage(for: notebook.id))
        for page in [first, second] {
            let layer = try XCTUnwrap(page.layers.first)
            store.queuePageLayerDrawing(drawing(), layerID: layer.id, layers: page.layers,
                                        for: notebook.id, pageID: page.id)
        }

        let copy = try XCTUnwrap(store.duplicateNotebook(notebook.id))
        let reopened = NotebookStore(directory: directory)
        XCTAssertEqual(reopened.pages(for: notebook.id).count, 2)
        let copiedPages = reopened.pages(for: copy.id)
        XCTAssertEqual(copiedPages.count, 2)
        for page in copiedPages {
            let ink = try reopened.pageLayerState(for: copy.id, pageID: page.id)
            XCTAssertEqual(ink.drawings.values.flatMap(\.strokes).count, 1)
        }
    }
}
