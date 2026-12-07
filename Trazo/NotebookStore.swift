import Foundation
import PencilKit
import Combine
import UIKit

struct CanvasLayer: Identifiable, Codable, Equatable {
    let id: UUID
    var name: String
    var isVisible: Bool
    var opacity: Double

    init(id: UUID = UUID(), name: String = "Capa 1", isVisible: Bool = true, opacity: Double = 1.0) {
        self.id = id
        self.name = name
        self.isVisible = isVisible
        self.opacity = opacity
    }
}

struct CanvasTextNote: Identifiable, Codable, Equatable {
    let id: UUID
    var text: String
    var x: Double
    var y: Double
    var width: Double
    var fontSize: Double
    var colorHex: String

    init(
        id: UUID = UUID(),
        text: String = "Nota de texto",
        x: Double = 140,
        y: Double = 140,
        width: Double = 240,
        fontSize: Double = 18,
        colorHex: String = "#1C1C1E"
    ) {
        self.id = id
        self.text = text
        self.x = x
        self.y = y
        self.width = width
        self.fontSize = fontSize
        self.colorHex = colorHex
    }
}

struct Notebook: Identifiable, Codable {
    let id: UUID
    var title: String
    var paper: Paper?
    var paperSettings: PaperSettings?
    var updatedAt: Date?
    var isPinned: Bool?
    var textNotes: [CanvasTextNote]?
    /// The layer that was active when the notebook was last open.
    var activeLayerID: UUID?
}

extension Notebook {
    init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        id = try values.decode(UUID.self, forKey: .id)
        title = try values.decode(String.self, forKey: .title)
        paper = try? values.decode(Paper.self, forKey: .paper)
        paperSettings = try? values.decode(PaperSettings.self, forKey: .paperSettings)
        updatedAt = try? values.decode(Date.self, forKey: .updatedAt)
        isPinned = try? values.decode(Bool.self, forKey: .isPinned)
        textNotes = try? values.decode([CanvasTextNote].self, forKey: .textNotes)
        activeLayerID = try? values.decode(UUID.self, forKey: .activeLayerID)
    }
}

struct NotebookLayerState {
    var layers: [CanvasLayer]
    var drawings: [UUID: PKDrawing]
    var activeLayerID: UUID
}

@MainActor
final class NotebookStore: ObservableObject {
    @Published private(set) var notebooks: [Notebook] = []
    @Published private(set) var libraryError: String?
    @Published private(set) var saveError: String?

    private let directory: URL
    private let thumbnails = NotebookThumbnails()
    private var pendingDrawings: [UUID: [UUID: PKDrawing]] = [:]
    private var pendingLayerMetadata: [UUID: [CanvasLayer]] = [:]
    private var pendingTouches: [UUID: Date] = [:]
    private var saveTask: Task<Void, Never>?

    private var libraryURL: URL { directory.appending(path: "notebooks.json") }

    init(directory: URL = URL.applicationSupportDirectory.appending(path: "Trazo", directoryHint: .isDirectory)) {
        self.directory = directory
        reloadLibrary()
    }

    func reloadLibrary() {
        do {
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            if FileManager.default.fileExists(atPath: libraryURL.path) {
                notebooks = try JSONDecoder().decode([Notebook].self, from: Data(contentsOf: libraryURL))
            }
            libraryError = nil
        } catch {
            libraryError = "No se pudo abrir la biblioteca. \(error.localizedDescription)"
        }
    }

    func createNotebook(paper: Paper = .white, pattern: PaperPattern = .blank) -> Notebook? {
        let notebook = Notebook(
            id: UUID(),
            title: "Sin título",
            paper: paper,
            paperSettings: PaperSettings(pattern: pattern),
            updatedAt: Date(),
            isPinned: false,
            textNotes: []
        )
        return commitLibrary([notebook] + notebooks) ? notebook : nil
    }

    func duplicateNotebook(_ id: UUID) -> Notebook? {
        guard let original = notebooks.first(where: { $0.id == id }) else { return nil }
        let copyID = UUID()
        let copy = Notebook(
            id: copyID,
            title: "\(original.title) (copia)",
            paper: original.paper,
            paperSettings: original.paperSettings,
            updatedAt: Date(),
            isPinned: false,
            textNotes: original.textNotes
        )
        if let state = try? layerState(for: id) {
            var newLayers: [CanvasLayer] = []
            var newDrawings: [UUID: PKDrawing] = [:]
            for layer in state.layers {
                let newLayerID = UUID()
                newLayers.append(CanvasLayer(id: newLayerID, name: layer.name, isVisible: layer.isVisible, opacity: layer.opacity))
                if let drawing = state.drawings[layer.id] {
                    newDrawings[newLayerID] = drawing
                }
            }
            pendingLayerMetadata[copyID] = newLayers
            pendingDrawings[copyID] = newDrawings
            flushDrawings()
        }
        return commitLibrary([copy] + notebooks) ? copy : nil
    }

    func deleteNotebook(_ id: UUID) {
        thumbnails.invalidate(id)
        pendingDrawings[id] = nil
        pendingLayerMetadata[id] = nil
        pendingTouches[id] = nil
        let fm = FileManager.default
        if let layersData = try? Data(contentsOf: layersMetaURL(id)),
           let layers = try? JSONDecoder().decode([CanvasLayer].self, from: layersData) {
            for layer in layers {
                try? fm.removeItem(at: layerDrawingURL(notebookID: id, layerID: layer.id))
            }
        }
        try? fm.removeItem(at: layersMetaURL(id))
        try? fm.removeItem(at: legacyDrawingURL(id))
        let updated = notebooks.filter { $0.id != id }
        commitLibrary(updated)
    }

    func togglePin(_ id: UUID) {
        guard let index = notebooks.firstIndex(where: { $0.id == id }) else { return }
        var updated = notebooks
        updated[index].isPinned = !(updated[index].isPinned ?? false)
        commitLibrary(updated)
    }

    func rename(_ id: UUID, to title: String) {
        let title = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !title.isEmpty, let index = notebooks.firstIndex(where: { $0.id == id }),
              notebooks[index].title != title else { return }
        var updated = notebooks
        updated[index].title = title
        updated[index].updatedAt = Date()
        commitLibrary(updated)
    }

    func setPaper(_ paper: Paper, for id: UUID) {
        guard let index = notebooks.firstIndex(where: { $0.id == id }),
              notebooks[index].paper != paper else { return }
        var updated = notebooks
        updated[index].paper = paper
        updated[index].updatedAt = Date()
        commitLibrary(updated)
    }

    func setPaperSettings(_ settings: PaperSettings, for id: UUID) {
        guard let index = notebooks.firstIndex(where: { $0.id == id }),
              notebooks[index].paperSettings != settings else { return }
        var updated = notebooks
        updated[index].paperSettings = settings
        updated[index].updatedAt = Date()
        commitLibrary(updated)
    }

    func setTextNotes(_ notes: [CanvasTextNote], for id: UUID) {
        guard let index = notebooks.firstIndex(where: { $0.id == id }),
              notebooks[index].textNotes != notes else { return }
        var updated = notebooks
        updated[index].textNotes = notes
        updated[index].updatedAt = Date()
        commitLibrary(updated)
    }

    // MARK: - Multi-layer & Legacy Drawing Persistence

    func inkThumbnail(for id: UUID) async -> UIImage? {
        let metadata = pendingLayerMetadata[id]
            ?? (try? JSONDecoder().decode([CanvasLayer].self, from: Data(contentsOf: layersMetaURL(id))))
        let layers: [ThumbnailLayer]
        if let metadata {
            layers = metadata.reversed().filter(\.isVisible).map { layer in
                let content: ThumbnailLayer.Content = pendingDrawings[id]?[layer.id].map { .drawing($0) }
                    ?? .file(layerDrawingURL(notebookID: id, layerID: layer.id))
                return ThumbnailLayer(content: content, opacity: layer.opacity)
            }
        } else {
            layers = [ThumbnailLayer(content: .file(legacyDrawingURL(id)))]
        }
        return await thumbnails.image(for: id, layers: layers)
    }

    func layerState(for id: UUID) throws -> NotebookLayerState {
        if let layers = pendingLayerMetadata[id], !layers.isEmpty {
            var drawings = pendingDrawings[id] ?? [:]
            for layer in layers where drawings[layer.id] == nil {
                drawings[layer.id] = (try? loadDrawing(at: layerDrawingURL(notebookID: id, layerID: layer.id))) ?? PKDrawing()
            }
            return NotebookLayerState(layers: layers, drawings: drawings,
                                      activeLayerID: resolveActiveLayer(for: id, layers: layers, drawings: drawings))
        }

        let metaURL = layersMetaURL(id)
        if FileManager.default.fileExists(atPath: metaURL.path) {
            let layers = try JSONDecoder().decode([CanvasLayer].self, from: Data(contentsOf: metaURL))
            let resolvedLayers = layers.isEmpty ? [CanvasLayer()] : layers
            var drawings: [UUID: PKDrawing] = [:]
            for layer in resolvedLayers {
                if let pending = pendingDrawings[id]?[layer.id] {
                    drawings[layer.id] = pending
                } else {
                    drawings[layer.id] = try loadDrawing(at: layerDrawingURL(notebookID: id, layerID: layer.id))
                }
            }
            return NotebookLayerState(layers: resolvedLayers, drawings: drawings,
                                      activeLayerID: resolveActiveLayer(for: id, layers: resolvedLayers, drawings: drawings))
        }

        // Legacy single-drawing migration
        let legacy = try loadDrawing(at: legacyDrawingURL(id))
        let baseLayer = CanvasLayer(name: "Capa 1")
        return NotebookLayerState(
            layers: [baseLayer],
            drawings: [baseLayer.id: legacy],
            activeLayerID: baseLayer.id
        )
    }

    /// Reopens on the layer last used; for older notebooks, on the top layer that has ink,
    /// so the eraser and pen act on what the person sees instead of an empty layer.
    private func resolveActiveLayer(for id: UUID, layers: [CanvasLayer], drawings: [UUID: PKDrawing]) -> UUID {
        if let saved = notebooks.first(where: { $0.id == id })?.activeLayerID,
           layers.contains(where: { $0.id == saved }) {
            return saved
        }
        return layers.first(where: { $0.isVisible && !(drawings[$0.id]?.strokes.isEmpty ?? true) })?.id
            ?? layers[0].id
    }

    func setActiveLayer(_ layerID: UUID, for id: UUID) {
        guard let index = notebooks.firstIndex(where: { $0.id == id }),
              notebooks[index].activeLayerID != layerID else { return }
        var updated = notebooks
        updated[index].activeLayerID = layerID
        commitLibrary(updated)
    }

    func queueLayerDrawing(_ drawing: PKDrawing, layerID: UUID, layers: [CanvasLayer], for notebookID: UUID) {
        thumbnails.invalidate(notebookID)
        var map = pendingDrawings[notebookID] ?? [:]
        map[layerID] = drawing
        pendingDrawings[notebookID] = map
        pendingLayerMetadata[notebookID] = layers
        touchUpdatedAt(for: notebookID)
        scheduleSave()
    }

    func queueLayerMetadata(_ layers: [CanvasLayer], for notebookID: UUID) {
        thumbnails.invalidate(notebookID)
        pendingLayerMetadata[notebookID] = layers
        touchUpdatedAt(for: notebookID)
        scheduleSave()
    }

    /// Recorded here and written to the library on the next flush, so the date survives a relaunch.
    private func touchUpdatedAt(for id: UUID) {
        pendingTouches[id] = Date()
    }

    private func scheduleSave() {
        saveTask?.cancel()
        saveTask = Task { [weak self] in
            do {
                try await Task.sleep(for: .milliseconds(450))
                self?.flushDrawings()
            } catch {
                // A newer edit rescheduled this save.
            }
        }
    }

    func flushDrawings() {
        saveTask?.cancel()
        saveTask = nil
        var lastError: String?

        for (notebookID, layers) in pendingLayerMetadata {
            do {
                try JSONEncoder().encode(layers).write(to: layersMetaURL(notebookID), options: .atomic)
                pendingLayerMetadata[notebookID] = nil
                // Drop ink of deleted layers so it is neither rewritten nor left on disk.
                let keep = Set(layers.map(\.id))
                pendingDrawings[notebookID] = pendingDrawings[notebookID]?.filter { keep.contains($0.key) }
                removeOrphanLayerFiles(notebookID: notebookID, keeping: keep)
            } catch {
                lastError = "No se pudieron guardar las capas. \(error.localizedDescription)"
            }
        }

        for (notebookID, layerMap) in pendingDrawings {
            var remaining: [UUID: PKDrawing] = [:]
            for (layerID, drawing) in layerMap {
                do {
                    try drawing.dataRepresentation().write(
                        to: layerDrawingURL(notebookID: notebookID, layerID: layerID),
                        options: .atomic
                    )
                } catch {
                    remaining[layerID] = drawing
                    lastError = "No se pudo guardar la tinta. \(error.localizedDescription)"
                }
            }
            pendingDrawings[notebookID] = remaining.isEmpty ? nil : remaining
        }
        saveError = lastError

        if !pendingTouches.isEmpty {
            var updated = notebooks
            for (id, date) in pendingTouches {
                if let index = updated.firstIndex(where: { $0.id == id }) {
                    updated[index].updatedAt = date
                }
            }
            pendingTouches = [:]
            commitLibrary(updated)
        }
    }

    private func removeOrphanLayerFiles(notebookID: UUID, keeping keep: Set<UUID>) {
        let fm = FileManager.default
        let prefix = "\(notebookID.uuidString)_"
        guard let names = try? fm.contentsOfDirectory(atPath: directory.path) else { return }
        for name in names where name.hasPrefix(prefix) && name.hasSuffix(".drawing") {
            let rawID = name.dropFirst(prefix.count).dropLast(".drawing".count)
            guard let layerID = UUID(uuidString: String(rawID)), !keep.contains(layerID) else { continue }
            try? fm.removeItem(at: directory.appending(path: name))
        }
    }

    private func loadDrawing(at url: URL) throws -> PKDrawing {
        do {
            return try PKDrawing(data: Data(contentsOf: url))
        } catch let error as CocoaError where error.code == .fileReadNoSuchFile {
            return PKDrawing()
        }
    }

    private func legacyDrawingURL(_ id: UUID) -> URL {
        directory.appending(path: "\(id.uuidString).drawing")
    }

    private func layersMetaURL(_ id: UUID) -> URL {
        directory.appending(path: "\(id.uuidString).layers.json")
    }

    private func layerDrawingURL(notebookID: UUID, layerID: UUID) -> URL {
        directory.appending(path: "\(notebookID.uuidString)_\(layerID.uuidString).drawing")
    }

    @discardableResult
    private func commitLibrary(_ updated: [Notebook]) -> Bool {
        guard libraryError == nil else { return false }
        do {
            try NotebookIndex.write(updated, replacing: notebooks, to: libraryURL)
            notebooks = updated
            return true
        } catch {
            libraryError = "No se pudieron guardar los cambios de la biblioteca. \(error.localizedDescription)"
            return false
        }
    }
}
