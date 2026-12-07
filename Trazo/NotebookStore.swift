import Foundation
import PencilKit
import Combine
import UIKit

enum LayerBlendMode: String, CaseIterable, Identifiable, Codable, Equatable {
    case normal = "Normal"
    case multiply = "Multiplicar"
    case screen = "Pantalla"
    case overlay = "Superponer"

    var id: Self { self }

    var cgBlendMode: CGBlendMode {
        switch self {
        case .normal: .normal
        case .multiply: .multiply
        case .screen: .screen
        case .overlay: .overlay
        }
    }

    var caCompositingFilterName: String? {
        switch self {
        case .normal: nil
        case .multiply: "multiplyBlendMode"
        case .screen: "screenBlendMode"
        case .overlay: "overlayBlendMode"
        }
    }
}

struct CanvasLayer: Identifiable, Codable, Equatable {
    let id: UUID
    var name: String
    var isVisible: Bool
    var opacity: Double
    var blendMode: LayerBlendMode
    var isLocked: Bool

    init(
        id: UUID = UUID(),
        name: String = "Capa 1",
        isVisible: Bool = true,
        opacity: Double = 1.0,
        blendMode: LayerBlendMode = .normal,
        isLocked: Bool = false
    ) {
        self.id = id
        self.name = name
        self.isVisible = isVisible
        self.opacity = opacity
        self.blendMode = blendMode
        self.isLocked = isLocked
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(UUID.self, forKey: .id)
        name = try c.decode(String.self, forKey: .name)
        isVisible = try c.decode(Bool.self, forKey: .isVisible)
        opacity = try c.decode(Double.self, forKey: .opacity)
        blendMode = (try? c.decode(LayerBlendMode.self, forKey: .blendMode)) ?? .normal
        isLocked = (try? c.decode(Bool.self, forKey: .isLocked)) ?? false
    }
}

struct CanvasMediaItem: Identifiable, Codable, Equatable {
    let id: UUID
    var filename: String
    var x: Double
    var y: Double
    var width: Double
    var height: Double
    var opacity: Double

    init(
        id: UUID = UUID(),
        filename: String,
        x: Double = 80,
        y: Double = 100,
        width: Double = 360,
        height: Double = 260,
        opacity: Double = 1.0
    ) {
        self.id = id
        self.filename = filename
        self.x = x
        self.y = y
        self.width = width
        self.height = height
        self.opacity = opacity
    }
}

struct StudyTapeItem: Identifiable, Codable, Equatable {
    let id: UUID
    var x: Double
    var y: Double
    var width: Double
    var height: Double
    var colorHex: String
    var isRevealed: Bool?

    init(
        id: UUID = UUID(),
        x: Double,
        y: Double,
        width: Double = 180,
        height: Double = 40,
        colorHex: String = "#D97706",
        isRevealed: Bool? = false
    ) {
        self.id = id
        self.x = x
        self.y = y
        self.width = width
        self.height = height
        self.colorHex = colorHex
        self.isRevealed = isRevealed
    }
}

struct NotebookPage: Identifiable, Codable, Equatable {
    let id: UUID
    var layers: [CanvasLayer]
    var activeLayerID: UUID?
    var textNotes: [CanvasTextNote]
    var mediaItems: [CanvasMediaItem]
    /// How far this page's content is shifted from the page origin. The infinite canvas moves
    /// content to `CanvasLayout.infiniteOrigin` so there is room above and to the left of it.
    var contentOrigin: CGPoint?
    var isBookmarked: Bool?
    var studyTapes: [StudyTapeItem]?
    /// Retains the height of pages extended by the earlier half-page control.
    var pageExtensionCount: Int?
    var extendedHeight: CGFloat?

    var height: CGFloat {
        let base = CanvasLayout.pageSize.height
        if let extendedHeight, extendedHeight.isFinite { return max(base, extendedHeight) }
        return base + CGFloat(max(0, pageExtensionCount ?? 0)) * base / 2
    }

    init(
        id: UUID = UUID(),
        layers: [CanvasLayer] = [CanvasLayer()],
        activeLayerID: UUID? = nil,
        textNotes: [CanvasTextNote] = [],
        mediaItems: [CanvasMediaItem] = [],
        isBookmarked: Bool? = nil,
        studyTapes: [StudyTapeItem]? = nil,
        pageExtensionCount: Int? = nil,
        extendedHeight: CGFloat? = nil
    ) {
        self.id = id
        self.layers = layers
        self.activeLayerID = activeLayerID ?? layers.first?.id
        self.textNotes = textNotes
        self.mediaItems = mediaItems
        self.isBookmarked = isBookmarked
        self.studyTapes = studyTapes
        self.pageExtensionCount = pageExtensionCount
        self.extendedHeight = extendedHeight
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
    var pages: [NotebookPage]?
    var activePageID: UUID?
    var folder: String?
    var tags: [String]?
    /// Continuous sheet, fixed-size pages or infinite canvas. `nil` means `.sheet`.
    var canvasMode: CanvasLayoutMode?
    var coverColorHex: String?
    var legacyInkLayerID: UUID?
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
        pages = try? values.decode([NotebookPage].self, forKey: .pages)
        activePageID = try? values.decode(UUID.self, forKey: .activePageID)
        folder = try? values.decode(String.self, forKey: .folder)
        tags = try? values.decode([String].self, forKey: .tags)
        canvasMode = try? values.decode(CanvasLayoutMode.self, forKey: .canvasMode)
        coverColorHex = try? values.decode(String.self, forKey: .coverColorHex)
        legacyInkLayerID = try? values.decode(UUID.self, forKey: .legacyInkLayerID)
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
    @Published private(set) var handwritingIndex: [UUID: String] = [:]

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
            textNotes: [],
            canvasMode: CanvasLayoutMode.defaultForNewNotebooks
        )
        return commitLibrary([notebook] + notebooks) ? notebook : nil
    }

    func handwritingText(for id: UUID) -> String {
        handwritingIndex[id] ?? ""
    }

    func refreshHandwritingIndex(for id: UUID) {
        let pages = pages(for: id)
        var allDrawings: [PKDrawing] = []
        for page in pages {
            for layer in page.layers where layer.isVisible {
                if let pending = pendingDrawings[id]?[layer.id] {
                    allDrawings.append(pending)
                } else if let loaded = try? loadDrawing(at: layerDrawingURL(notebookID: id, layerID: layer.id)) {
                    allDrawings.append(loaded)
                }
            }
        }
        Task { [weak self] in
            let text = await HandwritingSearch.recognizeText(in: allDrawings)
            await MainActor.run {
                self?.handwritingIndex[id] = text
            }
        }
    }

    func duplicateNotebook(_ id: UUID) -> Notebook? {
        guard !pages(for: id).isEmpty,
              let original = notebooks.first(where: { $0.id == id }),
              let sourcePages = original.pages else { return nil }
        let copyID = UUID()
        do {
            let copies = try sourcePages.map { try copyPage($0, from: id, to: copyID) }
            let activeIndex = sourcePages.firstIndex { $0.id == original.activePageID } ?? 0
            let copy = Notebook(
                id: copyID,
                title: "\(original.title) (copia)",
                paper: original.paper,
                paperSettings: original.paperSettings,
                updatedAt: Date(),
                isPinned: false,
                pages: copies,
                activePageID: copies[activeIndex].id,
                folder: original.folder,
                tags: original.tags,
                canvasMode: original.canvasMode,
                coverColorHex: original.coverColorHex
            )
            if commitLibrary([copy] + notebooks) { return copy }
        } catch {
            saveError = "No se pudo duplicar el cuaderno. \(error.localizedDescription)"
        }
        removeOrphanLayerFiles(notebookID: copyID, keeping: [])
        return nil
    }

    func deleteNotebook(_ id: UUID) {
        guard notebooks.contains(where: { $0.id == id }),
              commitLibrary(notebooks.filter { $0.id != id }) else { return }
        thumbnails.invalidate(id)
        pendingDrawings[id] = nil
        pendingLayerMetadata[id] = nil
        pendingTouches[id] = nil
        removeOrphanLayerFiles(notebookID: id, keeping: [])
        let fm = FileManager.default
        try? fm.removeItem(at: layersMetaURL(id))
        try? fm.removeItem(at: legacyDrawingURL(id))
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
        let oldPaper = notebooks[index].paper ?? .white
        var updated = notebooks
        if oldPaper.isDark != paper.isDark {
            guard ensurePagesInitialized(in: &updated[index], notebookID: id) else { return }
        }
        var adaptedDrawings = pendingDrawings[id] ?? [:]
        updated[index].paper = paper
        updated[index].updatedAt = Date()

        if oldPaper.isDark != paper.isDark {
            let fromHex = oldPaper.isDark ? "#FFFFFF" : "#1C1C1E"
            let toHex = paper.isDark ? "#FFFFFF" : "#1C1C1E"

            if var notes = updated[index].textNotes {
                notes = notes.map { note in
                    var copy = note
                    if copy.colorHex.caseInsensitiveCompare(fromHex) == .orderedSame {
                        copy.colorHex = toHex
                    }
                    return copy
                }
                updated[index].textNotes = notes
            }

            if var pages = updated[index].pages {
                for pIdx in pages.indices {
                    pages[pIdx].textNotes = pages[pIdx].textNotes.map { note in
                        var copy = note
                        if copy.colorHex.caseInsensitiveCompare(fromHex) == .orderedSame {
                            copy.colorHex = toHex
                        }
                        return copy
                    }
                    for layer in pages[pIdx].layers {
                        do {
                            let current = try adaptedDrawings[layer.id]
                                ?? loadDrawing(at: pageInkURL(notebook: updated[index], layerID: layer.id))
                            adaptedDrawings[layer.id] = Paper.adaptDrawing(current, from: oldPaper, to: paper)
                        } catch {
                            saveError = "No se pudo ajustar la tinta al papel. \(error.localizedDescription)"
                            return
                        }
                    }
                }
                updated[index].pages = pages
            }
        }

        guard commitLibrary(updated) else { return }
        if oldPaper.isDark != paper.isDark {
            pendingDrawings[id] = adaptedDrawings
            thumbnails.invalidate(id)
            for page in updated[index].pages ?? [] { thumbnails.invalidate(page.id) }
            scheduleSave()
        }
    }

    func setPaperSettings(_ settings: PaperSettings, for id: UUID) {
        guard let index = notebooks.firstIndex(where: { $0.id == id }),
              notebooks[index].paperSettings != settings else { return }
        var updated = notebooks
        updated[index].paperSettings = settings
        updated[index].updatedAt = Date()
        commitLibrary(updated)
    }

    var allFolders: [String] {
        Array(Set(notebooks.compactMap { $0.folder?.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty })).sorted()
    }

    func setCover(_ colorHex: String?, for id: UUID) {
        guard let index = notebooks.firstIndex(where: { $0.id == id }) else { return }
        let cleaned = colorHex?.trimmingCharacters(in: .whitespacesAndNewlines)
        let normalized = (cleaned?.isEmpty == true) ? nil : cleaned
        guard notebooks[index].coverColorHex != normalized else { return }
        var updated = notebooks
        updated[index].coverColorHex = normalized
        updated[index].updatedAt = Date()
        commitLibrary(updated)
    }

    func setStudyTapes(_ tapes: [StudyTapeItem], for id: UUID, pageID: UUID? = nil) {
        guard let index = notebooks.firstIndex(where: { $0.id == id }) else { return }
        var updated = notebooks
        if let pageID, var pages = updated[index].pages,
           let pIndex = pages.firstIndex(where: { $0.id == pageID }) {
            pages[pIndex].studyTapes = tapes
            updated[index].pages = pages
        } else {
            guard ensurePagesInitialized(in: &updated[index], notebookID: id) else { return }
            if var pages = updated[index].pages, !pages.isEmpty {
                pages[0].studyTapes = tapes
                updated[index].pages = pages
            }
        }
        updated[index].updatedAt = Date()
        commitLibrary(updated)
    }

    func setFolder(_ folder: String?, for id: UUID) {
        let cleaned = folder?.trimmingCharacters(in: .whitespacesAndNewlines)
        let normalized = (cleaned?.isEmpty ?? true) ? nil : cleaned
        guard let index = notebooks.firstIndex(where: { $0.id == id }),
              notebooks[index].folder != normalized else { return }
        var updated = notebooks
        updated[index].folder = normalized
        updated[index].updatedAt = Date()
        commitLibrary(updated)
    }

    func setTags(_ tags: [String], for id: UUID) {
        let cleaned = tags.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
        guard let index = notebooks.firstIndex(where: { $0.id == id }),
              notebooks[index].tags != cleaned else { return }
        var updated = notebooks
        updated[index].tags = cleaned
        updated[index].updatedAt = Date()
        commitLibrary(updated)
    }

    func setTextNotes(_ notes: [CanvasTextNote], for id: UUID, pageID: UUID? = nil) {
        guard let index = notebooks.firstIndex(where: { $0.id == id }) else { return }
        var updated = notebooks
        if let pageID, var pages = updated[index].pages, let pIndex = pages.firstIndex(where: { $0.id == pageID }) {
            pages[pIndex].textNotes = notes
            updated[index].pages = pages
        } else {
            updated[index].textNotes = notes
        }
        updated[index].updatedAt = Date()
        commitLibrary(updated)
    }

    func setMediaItems(_ items: [CanvasMediaItem], for id: UUID, pageID: UUID? = nil) {
        guard let index = notebooks.firstIndex(where: { $0.id == id }) else { return }
        var updated = notebooks
        guard ensurePagesInitialized(in: &updated[index], notebookID: id) else { return }
        if let pageID, var pages = updated[index].pages, let pIndex = pages.firstIndex(where: { $0.id == pageID }) {
            pages[pIndex].mediaItems = items
            updated[index].pages = pages
        } else if var pages = updated[index].pages, !pages.isEmpty {
            pages[0].mediaItems = items
            updated[index].pages = pages
        }
        updated[index].updatedAt = Date()
        commitLibrary(updated)
    }

    func saveMediaImage(_ image: UIImage) -> String? {
        let mediaDir = directory.appending(path: "media", directoryHint: .isDirectory)
        do {
            try FileManager.default.createDirectory(at: mediaDir, withIntermediateDirectories: true)
            let filename = "\(UUID().uuidString).png"
            guard let data = image.pngData() else { return nil }
            try data.write(to: mediaDir.appending(path: filename), options: .atomic)
            return filename
        } catch {
            return nil
        }
    }

    func loadMediaImage(_ filename: String) -> UIImage? {
        let url = directory.appending(path: "media", directoryHint: .isDirectory).appending(path: filename)
        guard let data = try? Data(contentsOf: url) else { return nil }
        return UIImage(data: data)
    }

    // MARK: - Multi-page Support

    func pages(for id: UUID) -> [NotebookPage] {
        guard let index = notebooks.firstIndex(where: { $0.id == id }) else { return [] }
        if let existing = notebooks[index].pages, !existing.isEmpty {
            if notebooks[index].legacyInkLayerID == nil, let layerID = existing.first?.layers.first?.id,
               FileManager.default.fileExists(atPath: legacyDrawingURL(id).path) {
                var updated = notebooks
                updated[index].legacyInkLayerID = layerID
                commitLibrary(updated)
            }
            return existing
        }
        var updated = notebooks
        guard ensurePagesInitialized(in: &updated[index], notebookID: id),
              commitLibrary(updated) else { return [] }
        return updated[index].pages ?? []
    }

    private func ensurePagesInitialized(in notebook: inout Notebook, notebookID: UUID) -> Bool {
        if let pages = notebook.pages, !pages.isEmpty { return true }
        do {
            let legacyState = try layerState(for: notebookID)
            // The index may refer to the new layer files only after all ink has been written.
            for (layerID, drawing) in legacyState.drawings where !drawing.strokes.isEmpty {
                try writeDrawing(drawing, notebookID: notebookID, layerID: layerID)
            }
            let firstPage = NotebookPage(
                layers: legacyState.layers,
                activeLayerID: legacyState.activeLayerID,
                textNotes: notebook.textNotes ?? []
            )
            notebook.pages = [firstPage]
            notebook.activePageID = firstPage.id
            notebook.legacyInkLayerID = firstPage.layers.first?.id
            return true
        } catch {
            saveError = "No se pudo migrar la tinta. \(error.localizedDescription)"
            return false
        }
    }

    func addPage(for id: UUID) -> NotebookPage? {
        guard let index = notebooks.firstIndex(where: { $0.id == id }) else { return nil }
        var updated = notebooks
        guard ensurePagesInitialized(in: &updated[index], notebookID: id) else { return nil }
        let newPage = NotebookPage()
        updated[index].pages?.append(newPage)
        updated[index].activePageID = newPage.id
        updated[index].updatedAt = Date()
        return commitLibrary(updated) ? newPage : nil
    }

    func resizePage(_ pageID: UUID, to height: CGFloat, for notebookID: UUID) -> Bool {
        guard height.isFinite, height >= CanvasLayout.pageSize.height,
              let index = notebooks.firstIndex(where: { $0.id == notebookID && $0.canvasMode == .pages }),
              var pages = notebooks[index].pages,
              let pageIndex = pages.firstIndex(where: { $0.id == pageID }) else { return false }
        let page = pages[pageIndex]
        if height == page.height { return true }
        if height < page.height {
            do {
                let state = try pageLayerState(for: notebookID, pageID: pageID)
                let minimum = CanvasContent.minimumPageHeight(drawings: state.drawings.values, notes: page.textNotes,
                                                              media: page.mediaItems, tapes: page.studyTapes ?? [])
                guard height >= minimum else { return false }
            } catch {
                saveError = "No se pudo comprobar el contenido de la hoja. \(error.localizedDescription)"
                return false
            }
        }
        pages[pageIndex].extendedHeight = height
        var updated = notebooks
        updated[index].pages = pages
        updated[index].updatedAt = Date()
        return commitLibrary(updated)
    }

    func duplicatePage(_ pageID: UUID, for id: UUID) -> NotebookPage? {
        guard !pages(for: id).isEmpty,
              let index = notebooks.firstIndex(where: { $0.id == id }),
              var pages = notebooks[index].pages,
              let pageIndex = pages.firstIndex(where: { $0.id == pageID }) else { return nil }
        do {
            let copy = try copyPage(pages[pageIndex], from: id, to: id)
            pages.insert(copy, at: pageIndex + 1)
            var updated = notebooks
            updated[index].pages = pages
            updated[index].activePageID = copy.id
            updated[index].updatedAt = Date()
            if commitLibrary(updated) { return copy }
            for layer in copy.layers {
                try? FileManager.default.removeItem(at: layerDrawingURL(notebookID: id, layerID: layer.id))
            }
        } catch {
            saveError = "No se pudo duplicar la página. \(error.localizedDescription)"
        }
        return nil
    }

    private func copyPage(_ page: NotebookPage, from sourceID: UUID, to destinationID: UUID) throws -> NotebookPage {
        let state = try pageLayerState(for: sourceID, pageID: page.id)
        var layers: [CanvasLayer] = []
        var activeLayerID: UUID?
        do {
            for layer in state.layers {
                let copy = CanvasLayer(name: layer.name, isVisible: layer.isVisible, opacity: layer.opacity,
                                       blendMode: layer.blendMode, isLocked: layer.isLocked)
                layers.append(copy)
                if layer.id == state.activeLayerID { activeLayerID = copy.id }
                if let drawing = state.drawings[layer.id], !drawing.strokes.isEmpty {
                    try writeDrawing(drawing, notebookID: destinationID, layerID: copy.id)
                }
            }
        } catch {
            for layer in layers {
                try? FileManager.default.removeItem(at: layerDrawingURL(notebookID: destinationID, layerID: layer.id))
            }
            throw error
        }
        var copy = NotebookPage(layers: layers, activeLayerID: activeLayerID,
                                textNotes: page.textNotes, mediaItems: page.mediaItems,
                                isBookmarked: page.isBookmarked, studyTapes: page.studyTapes,
                                pageExtensionCount: page.pageExtensionCount, extendedHeight: page.extendedHeight)
        copy.contentOrigin = page.contentOrigin
        return copy
    }

    func deletePage(_ pageID: UUID, for id: UUID) {
        guard let index = notebooks.firstIndex(where: { $0.id == id }) else { return }
        var updated = notebooks
        guard ensurePagesInitialized(in: &updated[index], notebookID: id) else { return }
        guard var pages = updated[index].pages, pages.count > 1,
              let pIndex = pages.firstIndex(where: { $0.id == pageID }) else { return }
        if updated[index].legacyInkLayerID == nil {
            updated[index].legacyInkLayerID = pages.first?.layers.first?.id
        }
        let removed = pages.remove(at: pIndex)
        updated[index].pages = pages
        if updated[index].activePageID == pageID {
            updated[index].activePageID = pages[min(pIndex, pages.count - 1)].id
        }
        updated[index].updatedAt = Date()
        guard commitLibrary(updated) else { return }
        thumbnails.invalidate(id)
        thumbnails.invalidate(pageID)
        for layer in removed.layers {
            pendingDrawings[id]?[layer.id] = nil
            try? FileManager.default.removeItem(at: layerDrawingURL(notebookID: id, layerID: layer.id))
        }
    }

    func togglePageBookmark(_ pageID: UUID, for id: UUID) {
        guard let index = notebooks.firstIndex(where: { $0.id == id }) else { return }
        var updated = notebooks
        guard ensurePagesInitialized(in: &updated[index], notebookID: id) else { return }
        guard var pages = updated[index].pages,
              let pIndex = pages.firstIndex(where: { $0.id == pageID }) else { return }
        let current = pages[pIndex].isBookmarked ?? false
        pages[pIndex].isBookmarked = !current
        updated[index].pages = pages
        updated[index].updatedAt = Date()
        commitLibrary(updated)
    }

    func movePage(_ pageID: UUID, direction: Int, for id: UUID) {
        guard direction == -1 || direction == 1,
              let index = notebooks.firstIndex(where: { $0.id == id }) else { return }
        var updated = notebooks
        guard ensurePagesInitialized(in: &updated[index], notebookID: id) else { return }
        guard var pages = updated[index].pages,
              let from = pages.firstIndex(where: { $0.id == pageID }) else { return }
        let to = from + direction
        guard to >= 0, to < pages.count else { return }
        pages.swapAt(from, to)
        updated[index].pages = pages
        updated[index].updatedAt = Date()
        commitLibrary(updated)
    }

    func setCanvasMode(_ mode: CanvasLayoutMode, for id: UUID) {
        guard let index = notebooks.firstIndex(where: { $0.id == id }),
              (notebooks[index].canvasMode ?? .sheet) != mode else { return }
        var updated = notebooks
        updated[index].canvasMode = mode
        updated[index].updatedAt = Date()
        commitLibrary(updated)
    }

    func setContentOrigin(_ origin: CGPoint, pageID: UUID, for id: UUID) {
        guard let index = notebooks.firstIndex(where: { $0.id == id }),
              var pages = notebooks[index].pages,
              let pIndex = pages.firstIndex(where: { $0.id == pageID }),
              pages[pIndex].contentOrigin != origin else { return }
        pages[pIndex].contentOrigin = origin
        var updated = notebooks
        updated[index].pages = pages
        commitLibrary(updated)
    }

    func setActivePage(_ pageID: UUID, for id: UUID) {
        guard let index = notebooks.firstIndex(where: { $0.id == id }),
              notebooks[index].activePageID != pageID else { return }
        var updated = notebooks
        updated[index].activePageID = pageID
        commitLibrary(updated)
    }

    func pageLayerState(for notebookID: UUID, pageID: UUID) throws -> NotebookLayerState {
        if let notebook = notebooks.first(where: { $0.id == notebookID }),
           let pages = notebook.pages,
           let page = pages.first(where: { $0.id == pageID }) {
            let resolvedLayers = page.layers.isEmpty ? [CanvasLayer()] : page.layers
            var drawings: [UUID: PKDrawing] = [:]
            for layer in resolvedLayers {
                if let pending = pendingDrawings[notebookID]?[layer.id] {
                    drawings[layer.id] = pending
                } else {
                    drawings[layer.id] = try loadDrawing(at: pageInkURL(notebook: notebook, layerID: layer.id))
                }
            }
            let active = (page.activeLayerID.flatMap { id in resolvedLayers.contains(where: { $0.id == id }) ? id : nil })
                ?? resolvedLayers.first?.id ?? UUID()
            return NotebookLayerState(layers: resolvedLayers, drawings: drawings, activeLayerID: active)
        }
        return try layerState(for: notebookID)
    }

    func queuePageLayerDrawing(_ drawing: PKDrawing, layerID: UUID, layers: [CanvasLayer], for notebookID: UUID, pageID: UUID) {
        thumbnails.invalidate(notebookID)
        thumbnails.invalidate(pageID)
        var map = pendingDrawings[notebookID] ?? [:]
        map[layerID] = drawing
        pendingDrawings[notebookID] = map
        if let index = notebooks.firstIndex(where: { $0.id == notebookID }),
           var pages = notebooks[index].pages,
           let pIndex = pages.firstIndex(where: { $0.id == pageID }) {
            pages[pIndex].layers = layers
            var updated = notebooks
            updated[index].pages = pages
            notebooks = updated
        } else {
            pendingLayerMetadata[notebookID] = layers
        }
        touchUpdatedAt(for: notebookID)
        scheduleSave()
    }

    func queuePageLayerMetadata(_ layers: [CanvasLayer], activeLayerID: UUID?, for notebookID: UUID, pageID: UUID) {
        thumbnails.invalidate(notebookID)
        thumbnails.invalidate(pageID)
        if let index = notebooks.firstIndex(where: { $0.id == notebookID }),
           var pages = notebooks[index].pages,
           let pIndex = pages.firstIndex(where: { $0.id == pageID }) {
            pages[pIndex].layers = layers
            if let activeLayerID {
                pages[pIndex].activeLayerID = activeLayerID
            }
            var updated = notebooks
            updated[index].pages = pages
            commitLibrary(updated)
        } else {
            pendingLayerMetadata[notebookID] = layers
            scheduleSave()
        }
        touchUpdatedAt(for: notebookID)
    }

    // MARK: - Multi-layer & Legacy Drawing Persistence

    func pageInkThumbnail(for notebookID: UUID, pageID: UUID) async -> UIImage? {
        if let notebook = notebooks.first(where: { $0.id == notebookID }),
           let page = notebook.pages?.first(where: { $0.id == pageID }) {
            let layers = page.layers.reversed().filter(\.isVisible).map { layer in
                let content: ThumbnailLayer.Content = pendingDrawings[notebookID]?[layer.id].map { .drawing($0) }
                    ?? .file(pageInkURL(notebook: notebook, layerID: layer.id))
                return ThumbnailLayer(content: content, opacity: layer.opacity)
            }
            return await thumbnails.image(for: pageID, layers: layers)
        }
        return await inkThumbnail(for: notebookID)
    }

    func inkThumbnail(for id: UUID) async -> UIImage? {
        if let notebook = notebooks.first(where: { $0.id == id }), let first = notebook.pages?.first {
            return await pageInkThumbnail(for: id, pageID: first.id)
        }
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
                // Drop ink of deleted layers across all pages so it is neither rewritten nor left on disk.
                var keep = Set(layers.map(\.id))
                if let pages = notebooks.first(where: { $0.id == notebookID })?.pages {
                    for page in pages {
                        keep.formUnion(page.layers.map(\.id))
                    }
                }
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
                    try writeDrawing(drawing, notebookID: notebookID, layerID: layerID)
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

    private func pageInkURL(notebook: Notebook, layerID: UUID) -> URL {
        let url = layerDrawingURL(notebookID: notebook.id, layerID: layerID)
        let legacyLayer = notebook.legacyInkLayerID ?? notebook.pages?.first?.layers.first?.id
        if legacyLayer == layerID, !FileManager.default.fileExists(atPath: url.path) {
            // Builds that migrated the index before copying ink can still recover the original.
            return legacyDrawingURL(notebook.id)
        }
        return url
    }

    private func writeDrawing(_ drawing: PKDrawing, notebookID: UUID, layerID: UUID) throws {
        try drawing.dataRepresentation().write(to: layerDrawingURL(notebookID: notebookID, layerID: layerID), options: .atomic)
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
