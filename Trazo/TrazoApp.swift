import SwiftUI
import PencilKit
import PhotosUI
import UniformTypeIdentifiers

@main
struct TrazoApp: App {
    @StateObject private var store = NotebookStore()

    var body: some Scene {
        WindowGroup {
            LibraryView(store: store)
        }
        .commands { CommandGroup(replacing: .newItem) {} }
    }
}

private struct LibraryView: View {
    @ObservedObject var store: NotebookStore
    @State private var navigationPath: [UUID] = []
    @State private var showingNotebookSwitcher = false
    @State private var searchText = ""
    @State private var selectedFolder: String? = nil
    @State private var notebookPendingDeletion: Notebook?
    @State private var organizationNotebook: Notebook?
    @State private var draftFolder = ""
    @State private var draftTags = ""
    @Environment(\.scenePhase) private var scenePhase

    private func matchesNotes(_ notebook: Notebook, query: String) -> Bool {
        if notebook.textNotes?.contains(where: { $0.text.localizedCaseInsensitiveContains(query) }) == true {
            return true
        }
        return notebook.pages?.contains(where: { page in
            page.textNotes.contains(where: { $0.text.localizedCaseInsensitiveContains(query) })
        }) ?? false
    }

    private var filteredNotebooks: [Notebook] {
        let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        return store.notebooks.filter { notebook in
            if let selectedFolder, notebook.folder != selectedFolder {
                return false
            }
            guard !query.isEmpty else { return true }
            let inTitle = notebook.title.localizedCaseInsensitiveContains(query)
            let inFolder = notebook.folder?.localizedCaseInsensitiveContains(query) ?? false
            let inTags = notebook.tags?.contains(where: { $0.localizedCaseInsensitiveContains(query) }) ?? false
            return inTitle || inFolder || inTags || matchesNotes(notebook, query: query)
        }
    }

    private var pinnedNotebooks: [Notebook] {
        filteredNotebooks.filter { $0.isPinned == true }
    }

    private var unpinnedNotebooks: [Notebook] {
        filteredNotebooks.filter { $0.isPinned != true }
    }

    private var gridColumns: [GridItem] {
        if TrazoDevice.isPhone {
            return [
                GridItem(.flexible(), spacing: 14),
                GridItem(.flexible(), spacing: 14)
            ]
        }
        return [
            GridItem(.adaptive(minimum: 165, maximum: 220), spacing: 18)
        ]
    }

    var body: some View {
        NavigationStack(path: $navigationPath) {
            homeContent
                .background { TrazoGlassBackdrop() }
                .navigationTitle("Trazo")
                .trazoNavigationBar()
                .searchable(text: $searchText, prompt: "Buscar cuadernos, carpetas o etiquetas")
                .toolbar {
                    ToolbarItem(placement: .primaryAction) {
                        Button(action: addNotebook) {
                            Label("Nuevo cuaderno", systemImage: "plus")
                                .trazoToolbarIcon()
                        }
                        .disabled(store.libraryError != nil)
                    }
                }
                .navigationDestination(for: UUID.self) { notebookID in
                    if let notebook = store.notebooks.first(where: { $0.id == notebookID }) {
                        NotebookView(notebook: notebook, store: store)
                            .id(notebook.id)
                            .toolbar {
                                ToolbarItem(placement: .navigationBarLeading) {
                                    notebookSwitcher
                                }
                            }
                    } else {
                        NotebookPlaceholder(title: "Cuaderno no encontrado", icon: "doc.questionmark")
                            .background { TrazoGlassBackdrop() }
                    }
                }
        }
        .tint(TrazoTheme.accentColor)
        .onChange(of: scenePhase) { phase in
            if phase != .active {
                store.flushDrawings()
            }
        }
        .alert(
            "¿Eliminar «\(notebookPendingDeletion?.title ?? "")»?",
            isPresented: Binding(
                get: { notebookPendingDeletion != nil },
                set: { if !$0 { notebookPendingDeletion = nil } }
            ),
            presenting: notebookPendingDeletion
        ) { notebook in
            Button("Cancelar", role: .cancel) {}
            Button("Eliminar", role: .destructive) {
                navigationPath.removeAll { $0 == notebook.id }
                store.deleteNotebook(notebook.id)
            }
        } message: { _ in
            Text("Se borrarán todas sus páginas y capas. Esta acción no se puede deshacer.")
        }
        .alert("Carpeta y etiquetas", isPresented: Binding(
            get: { organizationNotebook != nil },
            set: { if !$0 { organizationNotebook = nil } }
        )) {
            TextField("Carpeta (opcional)", text: $draftFolder)
            TextField("Etiquetas separadas por coma", text: $draftTags)
            Button("Cancelar", role: .cancel) { organizationNotebook = nil }
            Button("Guardar") {
                if let nb = organizationNotebook {
                    store.setFolder(draftFolder, for: nb.id)
                    let tags = draftTags.split(separator: ",").map { String($0) }
                    store.setTags(tags, for: nb.id)
                }
                organizationNotebook = nil
            }
        }
    }

    @ViewBuilder
    private var homeContent: some View {
        if let error = store.libraryError {
            NotebookPlaceholder(title: "Biblioteca", icon: "exclamationmark.triangle", message: error,
                                retry: store.reloadLibrary)
        } else if store.notebooks.isEmpty {
            VStack(spacing: 16) {
                NotebookPlaceholder(title: "Sin cuadernos", icon: "books.vertical", message: "Crea uno con el botón +.")
                    .fixedSize(horizontal: false, vertical: true)
                Button("Nuevo cuaderno", action: addNotebook)
                    .buttonStyle(.borderedProminent)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            ScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    if !store.allFolders.isEmpty {
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 8) {
                                folderChip(title: "Todas", isSelected: selectedFolder == nil) {
                                    selectedFolder = nil
                                }
                                ForEach(store.allFolders, id: \.self) { folder in
                                    folderChip(title: folder, isSelected: selectedFolder == folder) {
                                        selectedFolder = selectedFolder == folder ? nil : folder
                                    }
                                }
                            }
                            .padding(.horizontal, 20)
                        }
                    }

                    if filteredNotebooks.isEmpty {
                        NotebookPlaceholder(title: "Sin resultados", icon: "magnifyingglass",
                                            message: "Prueba con otro término de búsqueda.")
                            .frame(maxWidth: .infinity, minHeight: 260)
                    } else {
                        if !pinnedNotebooks.isEmpty {
                            notebookSection(title: "Fijados", notebooks: pinnedNotebooks)
                        }
                        if !unpinnedNotebooks.isEmpty {
                            notebookSection(title: pinnedNotebooks.isEmpty ? nil : "Cuadernos", notebooks: unpinnedNotebooks)
                        }
                    }
                }
                .padding(.vertical, 16)
            }
        }
    }

    @ViewBuilder
    private func notebookSection(title: String?, notebooks: [Notebook]) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            if let title {
                Text(title)
                    .font(.headline)
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, TrazoDevice.isPhone ? 16 : 20)
            }
            LazyVGrid(columns: gridColumns, spacing: TrazoDevice.isPhone ? 14 : 18) {
                ForEach(notebooks) { notebook in
                    notebookCard(notebook)
                }
            }
            .padding(.horizontal, TrazoDevice.isPhone ? 16 : 20)
        }
    }

    private func folderChip(title: String, isSelected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.caption.weight(isSelected ? .semibold : .medium))
                .foregroundStyle(isSelected ? TrazoTheme.accentColor : .secondary)
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
                .background(
                    isSelected ? TrazoTheme.accentColor.opacity(0.14) : Color.primary.opacity(0.06),
                    in: Capsule()
                )
        }
        .buttonStyle(.plain)
    }

    private func addNotebook() {
        if let notebook = store.createNotebook() {
            openNotebook(notebook)
        }
    }

    private var notebookSwitcher: some View {
        Button { showingNotebookSwitcher.toggle() } label: {
            Label("Cuadernos", systemImage: "books.vertical").trazoToolbarIcon()
        }
        .popover(isPresented: $showingNotebookSwitcher, attachmentAnchor: .rect(.bounds), arrowEdge: .top) {
            FloatingLibraryPanel(
                canCreate: store.libraryError == nil,
                onCreate: addNotebook,
                onClose: { showingNotebookSwitcher = false }
            ) {
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 4) {
                        ForEach(store.notebooks) { notebook in
                            Button { openNotebook(notebook) } label: {
                                HStack(spacing: 10) {
                                    NotebookThumbnail(notebook: notebook, store: store, cornerRadius: 6)
                                        .frame(width: 42, height: 50)
                                    Text(notebook.title).lineLimit(1)
                                    Spacer(minLength: 0)
                                }
                                .padding(5)
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
                .frame(height: min(295, CGFloat(max(1, store.notebooks.count)) * 64))
            }
            .trazoAnchoredPopover()
        }
    }

    private func openNotebook(_ notebook: Notebook) {
        showingNotebookSwitcher = false
        navigationPath = [notebook.id]
    }

    @ViewBuilder
    private func notebookCard(_ notebook: Notebook) -> some View {
        let pattern = (notebook.paperSettings ?? .default).pattern
        Button {
            openNotebook(notebook)
        } label: {
            VStack(alignment: .leading, spacing: 10) {
                NotebookThumbnail(notebook: notebook, store: store, cornerRadius: 12)
                    .aspectRatio(0.76, contentMode: .fit)
                    .frame(maxWidth: .infinity)
                    .overlay(alignment: .topTrailing) {
                        if notebook.isPinned == true {
                            Image(systemName: "pin.fill")
                                .font(.caption2.weight(.semibold))
                                .foregroundStyle(.white)
                                .padding(6)
                                .background(TrazoTheme.accentColor, in: Circle())
                                .padding(8)
                        }
                    }

                VStack(alignment: .leading, spacing: 3) {
                    Text(notebook.title)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.primary)
                        .lineLimit(1)

                    HStack(spacing: 5) {
                        Text(pattern.title)
                        if let pageCount = notebook.pages?.count, pageCount > 1 {
                            Text("· \(pageCount) pág.")
                        }
                        if let updatedAt = notebook.updatedAt {
                            Text("·")
                            Text(updatedAt, style: .relative)
                        }
                    }
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)

                    if let folder = notebook.folder, !folder.isEmpty {
                        Label(folder, systemImage: "folder")
                            .font(.caption2)
                            .foregroundStyle(TrazoTheme.accentColor)
                            .lineLimit(1)
                    }
                    let trimmedQuery = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
                    if !trimmedQuery.isEmpty,
                       !notebook.title.localizedCaseInsensitiveContains(trimmedQuery),
                       matchesNotes(notebook, query: trimmedQuery) {
                        Label("En notas de texto", systemImage: "text.magnifyingglass")
                            .font(.caption2)
                            .foregroundStyle(TrazoTheme.accentColor)
                            .lineLimit(1)
                    }
                }
                .padding(.horizontal, 2)
            }
            .padding(10)
            .trazoGlass(RoundedRectangle(cornerRadius: 18), surface: .row)
        }
        .buttonStyle(.plain)
        .contextMenu {
            Button {
                store.togglePin(notebook.id)
            } label: {
                Label(notebook.isPinned == true ? "Desfijar" : "Fijar", systemImage: notebook.isPinned == true ? "pin.slash" : "pin")
            }
            Button {
                if let copy = store.duplicateNotebook(notebook.id) {
                    openNotebook(copy)
                }
            } label: {
                Label("Duplicar", systemImage: "plus.square.on.square")
            }
            Button {
                draftFolder = notebook.folder ?? ""
                draftTags = (notebook.tags ?? []).joined(separator: ", ")
                organizationNotebook = notebook
            } label: {
                Label("Carpeta y etiquetas", systemImage: "folder")
            }
            Menu {
                Button {
                    store.setCover(nil, for: notebook.id)
                } label: {
                    Label("Vista previa del cuaderno", systemImage: notebook.coverColorHex == nil ? "checkmark" : "doc.richtext")
                }
                Divider()
                ForEach([
                    ("Ámbar", "#B45309"),
                    ("Terracota", "#9A3412"),
                    ("Pizarra", "#334155"),
                    ("Bosque", "#1E3A2F"),
                    ("Borgoña", "#7F1D1D"),
                    ("Grafito", "#27272A")
                ], id: \.1) { name, hex in
                    Button {
                        store.setCover(hex, for: notebook.id)
                    } label: {
                        Label(name, systemImage: notebook.coverColorHex == hex ? "checkmark" : "book.closed.fill")
                    }
                }
            } label: {
                Label("Portada", systemImage: "book.closed")
            }
            Divider()
            Button(role: .destructive) {
                notebookPendingDeletion = notebook
            } label: {
                Label("Eliminar", systemImage: "trash")
            }
        }
    }
}

private struct NotebookView: View {
    let notebook: Notebook
    @ObservedObject var store: NotebookStore

    @State private var pages: [NotebookPage] = []
    @State private var activePageID: UUID = UUID()
    @State private var layers: [CanvasLayer] = []
    @State private var drawings: [UUID: PKDrawing] = [:]
    @State private var activeLayerID: UUID = UUID()
    @State private var textNotes: [CanvasTextNote] = []
    @State private var editingTextNoteID: UUID?
    @State private var mediaItems: [CanvasMediaItem] = []
    @State private var studyTapes: [StudyTapeItem] = []
    @State private var isLoaded = false
    @State private var loadingError: String?

    @State private var editingTitle = false
    @State private var showingBrushPanel = false
    @State private var showingBrushLibrary = false
    @State private var showingPaper = false
    @State private var showingLayers = false
    @State private var showingColors = false
    @State private var showingPages = false
    @State private var showingPhotoPicker = false
    @State private var selectedPhotoItem: PhotosPickerItem?
    @State private var showingPDFImporter = false
    @State private var shareItems: [Any]?
    @State private var exportError: String?
    @State private var draftTitle = ""
    @State private var viewportOffset: CGPoint = .zero
    /// Zoom reported together with `viewportOffset` in the same scroll callback, so
    /// overlays never pair a fresh offset with a stale zoom (controls.zoomScale lags a hop).
    @State private var viewportZoom: CGFloat = 1.0
    @State private var canvasReload = CanvasReload()
    @State private var showingCanvasSettings = false
    @State private var focusMode = false
    @State private var pageResize: PageResizeSession?

    @StateObject private var controls = CanvasControls()
    @AppStorage("drawWithFinger") private var drawWithFinger = true
    @AppStorage("canvasDeskAppearance") private var deskAppearance: CanvasDeskAppearance = .automatic
    @AppStorage("canvasDeskColorHex") private var deskColorHex = CanvasDeskAppearance.defaultCustomHex
    @Environment(\.colorScheme) private var colorScheme

    private var currentPaper: Paper { notebook.paper ?? .white }
    private var currentSettings: PaperSettings { notebook.paperSettings ?? .default }
    private var canvasMode: CanvasLayoutMode { notebook.canvasMode ?? .sheet }
    private var activePageHeight: CGFloat {
        pages.first(where: { $0.id == activePageID })?.height ?? CanvasLayout.pageSize.height
    }

    private struct PageResizeSession {
        let originalHeight: CGFloat
        let minimumHeight: CGFloat
        var height: CGFloat
    }

    private var canvasLayout: CanvasLayout {
        let content = CanvasContent.bounds(drawings: drawings.values, notes: textNotes, media: mediaItems)
        return CanvasLayout(
            mode: canvasMode,
            contentExtent: content.isNull ? .zero : CGSize(width: max(0, content.maxX), height: max(0, content.maxY)),
            pageHeight: activePageHeight
        )
    }

    private var displayedCanvasLayout: CanvasLayout {
        var layout = canvasLayout
        if let pageResize { layout.pageHeight = pageResize.height }
        return layout
    }

    var body: some View {
        Group {
            if isLoaded {
                VStack(spacing: 0) {
                    if TrazoDevice.isPhone && !focusMode {
                        iPhoneControlBar
                    }
                    if let error = store.saveError ?? store.libraryError {
                        HStack {
                            Text(error)
                                .font(.footnote)
                            Spacer()
                            Button("Reintentar") {
                                if store.saveError != nil {
                                    store.flushDrawings()
                                } else {
                                    store.reloadLibrary()
                                }
                            }
                        }
                        .padding(10)
                        .trazoGlass(RoundedRectangle(cornerRadius: 12))
                        .padding(.horizontal, 10)
                        .padding(.vertical, 4)
                    }
                    ZStack(alignment: .topTrailing) {
                        InkCanvas(
                            layers: layers,
                            drawings: drawings,
                            activeLayerID: activeLayerID,
                            controls: controls,
                            paper: currentPaper,
                            paperSettings: currentSettings,
                            deskColor: deskAppearance.color(for: currentPaper, scheme: colorScheme, customHex: deskColorHex),
                            drawWithFinger: drawWithFinger,
                            drawingChanged: { layerID, updatedDrawing in
                                drawings[layerID] = updatedDrawing
                                store.queuePageLayerDrawing(updatedDrawing, layerID: layerID, layers: layers, for: notebook.id, pageID: activePageID)
                            },
                            viewportChanged: { offset, zoom in
                                viewportOffset = offset
                                viewportZoom = zoom
                            },
                            onCanvasTap: handleCanvasTap,
                            layout: displayedCanvasLayout,
                            reload: canvasReload,
                            textNotes: textNotes,
                            editingTextNoteID: editingTextNoteID,
                            onSelectTextNote: { editingTextNoteID = $0 }
                        )
                        .overlay {
                            if !mediaItems.isEmpty {
                                MediaOverlay(
                                    items: $mediaItems,
                                    store: store,
                                    contentOffset: viewportOffset,
                                    zoomScale: viewportZoom,
                                    onCommit: {
                                        store.setMediaItems(mediaItems, for: notebook.id, pageID: activePageID)
                                    }
                                )
                            }
                        }
                        .overlay {
                            if !textNotes.isEmpty {
                                CanvasTextOverlay(
                                    notes: $textNotes,
                                    editingNoteID: $editingTextNoteID,
                                    paper: currentPaper,
                                    contentOffset: viewportOffset,
                                    zoomScale: viewportZoom,
                                    onCommit: {
                                        store.setTextNotes(textNotes, for: notebook.id, pageID: activePageID)
                                    }
                                )
                            }
                            if !studyTapes.isEmpty {
                                StudyTapeOverlay(
                                    tapes: $studyTapes,
                                    contentOffset: viewportOffset,
                                    zoomScale: viewportZoom,
                                    onCommit: {
                                        store.setStudyTapes(studyTapes, for: notebook.id, pageID: activePageID)
                                    }
                                )
                            }
                            if controls.mode == .lasso {
                                LassoOverlay(
                                    controls: controls,
                                    activeDrawing: drawings[activeLayerID] ?? PKDrawing(),
                                    contentOffset: viewportOffset,
                                    zoomScale: viewportZoom
                                )
                            }
                        }
                        .overlay {
                            if controls.mode == .laser {
                                LaserOverlay()
                            }
                        }

                        if let feedback = controls.gestureFeedback {
                            Text(feedback)
                                .font(.caption.weight(.semibold))
                                .padding(.horizontal, 12)
                                .padding(.vertical, 6)
                                .trazoGlass(Capsule())
                                .padding(.top, 12)
                                .frame(maxWidth: .infinity, alignment: .center)
                                .allowsHitTesting(false)
                        }

                        if abs(controls.zoomScale - 1.0) > 0.03 {
                            Button {
                                controls.resetZoom()
                            } label: {
                                Text("\(Int(controls.zoomScale * 100))%")
                                    .font(.caption.monospacedDigit().weight(.semibold))
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 5)
                                    .trazoGlass(Capsule())
                            }
                            .padding(12)
                            .accessibilityLabel("Restablecer zoom")
                        }
                    }
                    .overlay(alignment: .topLeading) {
                        if layers.count > 1, let active = layers.first(where: { $0.id == activeLayerID }) {
                            // With several layers, show which one the pen and eraser act on.
                            Button {
                                showingPaper = false
                                showingBrushLibrary = false
                                showingColors = false
                                showingLayers = true
                            } label: {
                                activeLayerBadge(active.name)
                            }
                            .buttonStyle(.plain)
                            .padding(12)
                            .accessibilityLabel("Capa activa")
                            .accessibilityValue(active.name)
                        }
                    }
                    .overlay(alignment: .bottom) {
                        if showingBrushPanel && !focusMode {
                            BrushPanel(controls: controls)
                                .padding(.bottom, 12)
                        }
                    }
                    .overlay {
                        if showingBrushPanel && !focusMode {
                            MovableBrushAdjustments(controls: controls)
                        }
                    }
                    .overlay(alignment: .topTrailing) {
                        if focusMode {
                            Button {
                                withAnimation(.easeInOut(duration: 0.2)) {
                                    focusMode = false
                                }
                            } label: {
                                Label("Salir de enfoque", systemImage: "arrow.down.right.and.arrow.up.left")
                                    .font(.caption.weight(.semibold))
                                    .padding(.horizontal, 12)
                                    .padding(.vertical, 7)
                                    .trazoGlass(Capsule())
                            }
                            .buttonStyle(.plain)
                            .padding(14)
                        }
                    }
                    .allowsHitTesting(pageResize == nil)
                    .overlay {
                        if let resize = pageResize {
                            PageResizeOverlay(
                                height: Binding(
                                    get: { pageResize?.height ?? resize.height },
                                    set: { pageResize?.height = $0 }
                                ),
                                minimumHeight: resize.minimumHeight,
                                viewportOffset: viewportOffset,
                                zoom: viewportZoom,
                                onDragEnd: revealResizeHandle,
                                onCancel: { pageResize = nil },
                                onConfirm: savePageResize
                            )
                        }
                    }
                }
            } else if let loadingError {
                NotebookPlaceholder(title: "No se pudo abrir el cuaderno", icon: "exclamationmark.triangle",
                                    message: loadingError, retry: loadDrawing)
            } else {
                ProgressView()
            }
        }
        .background { TrazoGlassBackdrop() }
        .trazoNavigationBar()
        .navigationTitle(notebook.title)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(focusMode ? .hidden : .visible, for: .navigationBar)
        .toolbar {
            ToolbarItem(placement: .principal) {
                Button {
                    draftTitle = notebook.title
                    editingTitle = true
                } label: {
                    HStack(spacing: 5) {
                        Text(notebook.title)
                            .font(.subheadline.weight(.semibold))
                            .lineLimit(1)
                        Image(systemName: "pencil")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }
                    .foregroundStyle(.primary)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                }
                .accessibilityLabel("Cambiar nombre")
                .accessibilityValue(notebook.title)
            }
            ToolbarItemGroup(placement: .primaryAction) {
                if isLoaded {
                    if TrazoDevice.isPhone {
                        applePaletteButton
                        moreActionsMenu
                    } else {
                        editorButtons
                    }
                }
            }
        }
        .alert("Cambiar nombre", isPresented: $editingTitle) {
            TextField("Nombre del cuaderno", text: $draftTitle)
            Button("Cancelar", role: .cancel) {}
            Button("Guardar") { store.rename(notebook.id, to: draftTitle) }
        }
        .alert("Error al exportar", isPresented: Binding(
            get: { exportError != nil },
            set: { if !$0 { exportError = nil } }
        )) {
            Button("Aceptar", role: .cancel) {}
        } message: {
            Text(exportError ?? "")
        }
        .sheet(isPresented: Binding(
            get: { shareItems != nil },
            set: { if !$0 { shareItems = nil } }
        )) {
            if let shareItems {
                ShareSheet(items: shareItems)
            }
        }
        .sheet(isPresented: $showingCanvasSettings) {
            CanvasSettingsView(
                mode: Binding(
                    get: { canvasMode },
                    set: { store.setCanvasMode($0, for: notebook.id) }
                ),
                drawWithFinger: $drawWithFinger,
                deskAppearance: $deskAppearance,
                deskColorHex: $deskColorHex,
                pageCount: pages.count,
                onAddPage: {
                    if let newPage = store.addPage(for: notebook.id) {
                        pages = store.pages(for: notebook.id)
                        switchToPage(newPage.id)
                    }
                }
            )
        }
        .onChange(of: canvasMode) { newMode in
            pageResize = nil
            alignActivePage(mode: newMode, scroll: true)
        }
        .photosPicker(isPresented: $showingPhotoPicker, selection: $selectedPhotoItem, matching: .images)
        .onChange(of: selectedPhotoItem) { newItem in
            guard let newItem else { return }
            Task {
                if let data = try? await newItem.loadTransferable(type: Data.self),
                   let image = UIImage(data: data),
                   let filename = store.saveMediaImage(image) {
                    let ratio = image.size.height / max(1, image.size.width)
                    let width: Double = 360
                    let spot = visibleCanvasPoint(dx: 80, dy: 100)
                    let item = CanvasMediaItem(filename: filename, x: spot.x, y: spot.y, width: width, height: width * ratio)
                    mediaItems.append(item)
                    store.setMediaItems(mediaItems, for: notebook.id, pageID: activePageID)
                }
                selectedPhotoItem = nil
            }
        }
        .fileImporter(isPresented: $showingPDFImporter, allowedContentTypes: [.pdf]) { result in
            guard case .success(let url) = result else { return }
            let rendered = PDFImporterHelper.renderPages(from: url)
            for (idx, image) in rendered.enumerated() {
                guard let filename = store.saveMediaImage(image) else { continue }
                let ratio = image.size.height / max(1, image.size.width)
                let width: Double = 700
                let spot = visibleCanvasPoint(dx: 70, dy: 70)
                let item = CanvasMediaItem(filename: filename, x: spot.x, y: spot.y, width: width, height: width * ratio)
                if idx == 0 {
                    mediaItems.append(item)
                    store.setMediaItems(mediaItems, for: notebook.id, pageID: activePageID)
                } else if let newPage = store.addPage(for: notebook.id) {
                    store.setMediaItems([item], for: notebook.id, pageID: newPage.id)
                }
            }
            pages = store.pages(for: notebook.id)
        }
        .task { loadDrawing() }
        .onChange(of: activeLayerID) { layerID in
            if isLoaded { store.setActiveLayer(layerID, for: notebook.id) }
        }
        .onDisappear { store.flushDrawings() }
    }

    @ViewBuilder
    private var iPhoneControlBar: some View {
        HStack(spacing: 0) {
            brushLibraryButton
                .frame(maxWidth: .infinity)
            paperButton
                .frame(maxWidth: .infinity)
            layersButton
                .frame(maxWidth: .infinity)
            pagesButton
                .frame(maxWidth: .infinity)
            colorsButton
                .frame(maxWidth: .infinity)
        }
        .labelStyle(.iconOnly)
        .font(.system(size: 16, weight: .medium))
        .foregroundStyle(.primary)
        .padding(.horizontal, 8)
        .padding(.vertical, 6)
        .trazoGlass(Capsule(), surface: .control)
        .padding(.horizontal, 12)
        .padding(.vertical, 6)
    }

    @ViewBuilder
    private var editorButtons: some View {
        brushLibraryButton
        paperButton
        layersButton
        pagesButton
        colorsButton
        moreActionsMenu
        applePaletteButton
    }

    @ViewBuilder
    private var brushLibraryButton: some View {
        Button {
            showingPaper = false
            showingLayers = false
            showingPages = false
            showingColors = false
            showingBrushLibrary.toggle()
        } label: {
            Label("Pinceles", systemImage: showingBrushLibrary || showingBrushPanel ? "paintbrush.pointed.fill" : "paintbrush.pointed")
                .trazoToolbarIcon()
        }
        .accessibilityAddTraits(showingBrushLibrary ? .isSelected : [])
        .popover(isPresented: $showingBrushLibrary, attachmentAnchor: .rect(.bounds), arrowEdge: .top) {
            BrushLibrary(controls: controls, paper: currentPaper) { brush in
                controls.select(brush)
                showingBrushLibrary = false
                showingBrushPanel = true
            }
            .trazoAnchoredPopover()
        }
    }

    @ViewBuilder
    private var paperButton: some View {
        Button {
            showingBrushLibrary = false
            showingLayers = false
            showingPages = false
            showingColors = false
            showingPaper.toggle()
        } label: {
            Label("Papel y plantilla", systemImage: showingPaper ? "square.grid.2x2.fill" : "square.grid.2x2")
                .trazoToolbarIcon()
        }
        .accessibilityValue(currentSettings.pattern.title)
        .popover(isPresented: $showingPaper, attachmentAnchor: .rect(.bounds), arrowEdge: .top) {
            PaperPickerView(
                paper: currentPaper,
                settings: currentSettings,
                drawWithFinger: $drawWithFinger,
                onSelectPaper: { newPaper in
                    let oldPaper = currentPaper
                    store.setPaper(newPaper, for: notebook.id)
                    if oldPaper.isDark != newPaper.isDark {
                        for (id, drawing) in drawings {
                            drawings[id] = Paper.adaptDrawing(drawing, from: oldPaper, to: newPaper)
                        }
                        let fromHex = oldPaper.isDark ? "#FFFFFF" : "#1C1C1E"
                        let toHex = newPaper.isDark ? "#FFFFFF" : "#1C1C1E"
                        textNotes = textNotes.map { note in
                            var copy = note
                            if copy.colorHex.caseInsensitiveCompare(fromHex) == .orderedSame {
                                copy.colorHex = toHex
                            }
                            return copy
                        }
                        if let adaptedInk = Paper.adaptedInkColor(controls.inkColor, from: oldPaper, to: newPaper) {
                            controls.selectColor(adaptedInk)
                        }
                        canvasReload.token += 1
                    }
                },
                onUpdateSettings: { store.setPaperSettings($0, for: notebook.id) },
                onClose: { showingPaper = false }
            )
            .trazoAnchoredPopover()
        }
    }

    @ViewBuilder
    private var layersButton: some View {
        Button {
            showingPaper = false
            showingBrushLibrary = false
            showingPages = false
            showingColors = false
            showingLayers.toggle()
        } label: {
            // The label must keep the same structure: if it changes while the popover is open,
            // UIKit loses the popover's source view and the app crashes on iPad.
            Label("Capas", systemImage: "square.3.layers.3d")
                .trazoToolbarIcon()
        }
        .accessibilityLabel("Capas")
        .accessibilityValue(layers.first(where: { $0.id == activeLayerID })?.name ?? "")
        .popover(isPresented: $showingLayers, attachmentAnchor: .rect(.bounds), arrowEdge: .top) {
            LayersPanel(
                layers: $layers,
                drawings: $drawings,
                activeLayerID: $activeLayerID,
                paper: currentPaper,
                onCommit: {
                    store.queuePageLayerMetadata(layers, activeLayerID: activeLayerID, for: notebook.id, pageID: activePageID)
                    if let activeDrawing = drawings[activeLayerID] {
                        store.queuePageLayerDrawing(activeDrawing, layerID: activeLayerID, layers: layers, for: notebook.id, pageID: activePageID)
                    }
                },
                onClearLayer: { layerID in
                    if layerID == activeLayerID {
                        controls.clearActiveLayer()
                    } else {
                        drawings[layerID] = PKDrawing()
                        store.queuePageLayerDrawing(PKDrawing(), layerID: layerID, layers: layers, for: notebook.id, pageID: activePageID)
                    }
                },
                onClose: { showingLayers = false }
            )
            .trazoAnchoredPopover()
        }
        .onChange(of: activeLayerID) { newID in
            store.queuePageLayerMetadata(layers, activeLayerID: newID, for: notebook.id, pageID: activePageID)
        }
    }

    @ViewBuilder
    private var pagesButton: some View {
        Button {
            showingPaper = false
            showingBrushLibrary = false
            showingLayers = false
            showingColors = false
            showingPages.toggle()
        } label: {
            Label("Páginas", systemImage: "doc.on.doc")
                .trazoToolbarIcon()
        }
        .popover(isPresented: $showingPages, attachmentAnchor: .rect(.bounds), arrowEdge: .top) {
            PageBarView(
                notebookID: notebook.id,
                paper: currentPaper,
                pattern: currentSettings.pattern,
                store: store,
                pages: pages,
                activePageID: activePageID,
                onSelect: { switchToPage($0) },
                onAdd: {
                    if let newPage = store.addPage(for: notebook.id) {
                        pages = store.pages(for: notebook.id)
                        switchToPage(newPage.id)
                    }
                },
                onResize: canvasMode == .pages ? beginPageResize : nil,
                onDuplicate: { pageID in
                    if let copy = store.duplicatePage(pageID, for: notebook.id) {
                        pages = store.pages(for: notebook.id)
                        switchToPage(copy.id)
                    }
                },
                onToggleBookmark: { pageID in
                    store.togglePageBookmark(pageID, for: notebook.id)
                    pages = store.pages(for: notebook.id)
                },
                onMove: { pageID, direction in
                    store.movePage(pageID, direction: direction, for: notebook.id)
                    pages = store.pages(for: notebook.id)
                },
                onDelete: { pageID in
                    store.deletePage(pageID, for: notebook.id)
                    pages = store.pages(for: notebook.id)
                    if activePageID == pageID, let first = pages.first {
                        switchToPage(first.id)
                    }
                },
                onClose: { showingPages = false }
            )
            .trazoAnchoredPopover()
        }
    }

    private func beginPageResize() {
        if editingTextNoteID != nil {
            store.setTextNotes(textNotes, for: notebook.id, pageID: activePageID)
            editingTextNoteID = nil
        }
        let height = activePageHeight
        let minimum = CanvasContent.minimumPageHeight(drawings: drawings.values, notes: textNotes,
                                                      media: mediaItems, tapes: studyTapes)
        pageResize = PageResizeSession(originalHeight: height, minimumHeight: min(height, minimum), height: height)
        showingPages = false
        revealResizeHandle()
    }

    private func revealResizeHandle() {
        // Give the representable a chance to apply the new paper height before scrolling to it.
        DispatchQueue.main.async {
            guard let resize = pageResize, let canvas = controls.canvas as? WritingSurface else { return }
            canvas.revealPaperBottom(at: resize.height)
        }
    }

    private func savePageResize() {
        guard let resize = pageResize else { return }
        if resize.height != resize.originalHeight {
            guard store.resizePage(activePageID, to: resize.height, for: notebook.id) else { return }
            pages = store.pages(for: notebook.id)
        }
        pageResize = nil
    }

    @ViewBuilder
    private var colorsButton: some View {
        Button {
            showingPaper = false
            showingBrushLibrary = false
            showingLayers = false
            showingPages = false
            showingColors.toggle()
        } label: {
            Circle()
                .fill(Color(uiColor: controls.inkColor))
                .frame(width: 20, height: 20)
                .overlay {
                    Circle().strokeBorder(Color.primary.opacity(0.25), lineWidth: 1.5)
                }
                .frame(width: 30, height: 30)
        }
        .accessibilityLabel("Paleta de colores")
        .popover(isPresented: $showingColors, attachmentAnchor: .rect(.bounds), arrowEdge: .top) {
            ColorPalettePopover(controls: controls) {
                showingColors = false
            }
            .trazoAnchoredPopover()
        }
    }

    @ViewBuilder
    private var moreActionsMenu: some View {
        Menu {
            Button(action: controls.undo) {
                Label("Deshacer", systemImage: "arrow.uturn.backward")
            }
            .disabled(!controls.canUndo)
            Button(action: controls.redo) {
                Label("Rehacer", systemImage: "arrow.uturn.forward")
            }
            .disabled(!controls.canRedo)
            Divider()

            Button {
                let spot = visibleCanvasPoint(dx: 120, dy: 140)
                let note = CanvasTextNote(
                    x: max(40, spot.x),
                    y: max(60, spot.y),
                    colorHex: currentPaper.isDark ? "#FFFFFF" : "#1C1C1E"
                )
                textNotes.append(note)
                store.setTextNotes(textNotes, for: notebook.id, pageID: activePageID)
            } label: {
                Label("Agregar nota de texto", systemImage: "text.bubble")
            }

            Button {
                let spot = visibleCanvasPoint(dx: 140, dy: 180)
                let tape = StudyTapeItem(x: max(40, spot.x), y: max(60, spot.y))
                studyTapes.append(tape)
                store.setStudyTapes(studyTapes, for: notebook.id, pageID: activePageID)
            } label: {
                Label("Agregar cinta de estudio", systemImage: "eye.slash")
            }

            Button {
                showingPhotoPicker = true
            } label: {
                Label("Importar imagen", systemImage: "photo.on.rectangle")
            }

            Button {
                showingPDFImporter = true
            } label: {
                Label("Importar PDF", systemImage: "doc.badge.plus")
            }

            Button {
                controls.toggle(.laser)
            } label: {
                Label(controls.mode == .laser ? "Desactivar puntero láser" : "Puntero láser", systemImage: "wand.and.rays")
            }

            Button {
                withAnimation(.easeInOut(duration: 0.2)) {
                    focusMode.toggle()
                }
            } label: {
                Label(focusMode ? "Salir de enfoque" : "Modo enfoque", systemImage: "arrow.up.left.and.arrow.down.right")
            }

            Menu {
                ForEach(SymmetryMode.allCases) { sym in
                    Button {
                        controls.symmetryMode = sym
                    } label: {
                        Label(sym.rawValue, systemImage: controls.symmetryMode == sym ? "checkmark" : sym.symbol)
                    }
                }
            } label: {
                Label("Simetría: \(controls.symmetryMode.rawValue)", systemImage: controls.symmetryMode.symbol)
            }

            Menu {
                ForEach(ShapeKind.allCases) { kind in
                    Button {
                        controls.insertShape(kind)
                    } label: {
                        Label(kind.rawValue, systemImage: kind.symbol)
                    }
                }
            } label: {
                Label("Insertar forma", systemImage: "square.on.circle")
            }

            Divider()

            Button {
                let image = ExportHelper.renderImage(
                    paper: currentPaper,
                    settings: currentSettings,
                    layers: layers,
                    drawings: drawings,
                    textNotes: textNotes,
                    mediaItems: mediaItems,
                    loadMedia: store.loadMediaImage,
                    region: currentExportRect
                )
                shareItems = [image]
            } label: {
                Label("Exportar como imagen (PNG)", systemImage: "photo")
            }

            Button {
                do {
                    let pdfData = ExportHelper.renderPDF(
                        pages: try exportPages(),
                        paper: currentPaper,
                        settings: currentSettings,
                        loadMedia: store.loadMediaImage
                    )
                    shareItems = [try ExportHelper.writePDF(pdfData, title: notebook.title)]
                } catch {
                    exportError = "No se pudo crear el PDF. \(error.localizedDescription)"
                }
            } label: {
                Label("Exportar como PDF", systemImage: "doc.richtext")
            }

            if abs(controls.zoomScale - 1.0) > 0.03 {
                Button {
                    controls.resetZoom()
                } label: {
                    Label("Restablecer zoom (100%)", systemImage: "arrow.up.left.and.down.right.magnifyingglass")
                }
            }

            Divider()

            Button {
                showingCanvasSettings = true
            } label: {
                Label("Configuración del lienzo", systemImage: "slider.horizontal.3")
            }
        } label: {
            Label("Más acciones", systemImage: "ellipsis.circle")
                .trazoToolbarIcon()
        }
    }

    @ViewBuilder
    private var applePaletteButton: some View {
        #if !targetEnvironment(macCatalyst)
        Button {
            if showingBrushPanel {
                closeBrushPanel()
            } else {
                controls.toggleApplePalette()
            }
        } label: {
            Label(
                showingBrushPanel ? "Volver a la paleta de Apple"
                    : (controls.showsNativePalette ? "Ocultar paleta de Apple" : "Mostrar paleta de Apple"),
                systemImage: "pencil.tip.crop.circle"
            )
            .trazoToolbarIcon()
        }
        #else
        if showingBrushPanel {
            Button(action: closeBrushPanel) {
                Label("Cerrar controles de pincel", systemImage: "xmark")
                    .trazoToolbarIcon()
            }
        }
        #endif
    }

    @ViewBuilder
    private func activeLayerBadge(_ name: String) -> some View {
        let badge = HStack(spacing: 5) {
            Image(systemName: "square.3.layers.3d")
            Text(name)
                .font(.subheadline.weight(.medium))
                .lineLimit(1)
                .frame(maxWidth: 110)
        }
        .font(.caption.weight(.semibold))
        .padding(.horizontal, 10)
        .frame(minHeight: 30)
        badge.trazoGlass(Capsule())
    }

    private func closeBrushPanel() {
        showingBrushLibrary = false
        showingBrushPanel = false
        #if !targetEnvironment(macCatalyst)
        controls.showAppleTools()
        #endif
    }

    private func loadDrawing() {
        pages = store.pages(for: notebook.id)
        guard let firstPage = pages.first else {
            isLoaded = false
            loadingError = store.saveError ?? store.libraryError ?? "No se pudo cargar el cuaderno."
            return
        }
        let targetPageID = notebook.activePageID.flatMap { id in pages.contains(where: { $0.id == id }) ? id : nil }
            ?? firstPage.id
        switchToPage(targetPageID)
    }

    private func switchToPage(_ pageID: UUID) {
        do {
            controls.selectedLassoIndices = []
            store.setActivePage(pageID, for: notebook.id)
            if activePageID != pageID {
                editingTextNoteID = nil
                pageResize = nil
            }
            activePageID = pageID
            let state = try store.pageLayerState(for: notebook.id, pageID: pageID)
            layers = state.layers
            drawings = state.drawings
            activeLayerID = state.activeLayerID
            let page = pages.first(where: { $0.id == pageID })
            textNotes = page?.textNotes ?? []
            mediaItems = page?.mediaItems ?? []
            studyTapes = page?.studyTapes ?? []
            isLoaded = true
            loadingError = nil
            alignActivePage(scroll: true)
        } catch {
            loadingError = error.localizedDescription
        }
    }

    /// Moves the page's content to where the current canvas mode keeps it (the infinite canvas
    /// keeps content far from the edges so there is room in every direction), then reloads the canvas.
    private func alignActivePage(mode: CanvasLayoutMode? = nil, scroll: Bool) {
        let mode = mode ?? canvasMode
        let current = pages.first(where: { $0.id == activePageID })?.contentOrigin ?? .zero
        let target = mode == .infinite ? CanvasLayout.infiniteOrigin : .zero
        var contentBounds = CanvasContent.bounds(drawings: drawings.values, notes: textNotes, media: mediaItems)

        if current != target {
            let shift = CanvasContent.shift(from: current, to: mode, contentBounds: contentBounds)
            if shift.dx != 0 || shift.dy != 0 {
                let move = CGAffineTransform(translationX: shift.dx, y: shift.dy)
                for layer in layers {
                    guard let drawing = drawings[layer.id], !drawing.strokes.isEmpty else { continue }
                    let moved = drawing.transformed(using: move)
                    drawings[layer.id] = moved
                    store.queuePageLayerDrawing(moved, layerID: layer.id, layers: layers, for: notebook.id, pageID: activePageID)
                }
                if !textNotes.isEmpty {
                    for i in textNotes.indices {
                        textNotes[i].x += shift.dx
                        textNotes[i].y += shift.dy
                    }
                    store.setTextNotes(textNotes, for: notebook.id, pageID: activePageID)
                }
                if !mediaItems.isEmpty {
                    for i in mediaItems.indices {
                        mediaItems[i].x += shift.dx
                        mediaItems[i].y += shift.dy
                    }
                    store.setMediaItems(mediaItems, for: notebook.id, pageID: activePageID)
                }
                if !contentBounds.isNull { contentBounds = contentBounds.applying(move) }
            }
            store.setContentOrigin(target, pageID: activePageID, for: notebook.id)
            pages = store.pages(for: notebook.id)
        }

        var scrollTarget: CanvasReload.ScrollTarget?
        if scroll {
            if mode == .infinite {
                scrollTarget = .point(contentBounds.isNull
                    ? target
                    : CGPoint(x: contentBounds.minX - 60, y: contentBounds.minY - 60))
            } else {
                scrollTarget = .paperStart
            }
        }
        canvasReload = CanvasReload(token: canvasReload.token + 1, scrollTo: scrollTarget)
    }

    /// A point on the canvas near the top-left of what is on screen.
    private func visibleCanvasPoint(dx: CGFloat, dy: CGFloat) -> CGPoint {
        let zoom = max(0.5, viewportZoom)
        return CGPoint(x: max(0, (viewportOffset.x + dx) / zoom), y: max(0, (viewportOffset.y + dy) / zoom))
    }

    private var currentExportRect: CGRect {
        ExportHelper.exportRect(layout: canvasLayout, layers: layers, drawings: drawings,
                                textNotes: textNotes, mediaItems: mediaItems)
    }

    /// In page mode the PDF has every page of the notebook; otherwise only the page on screen.
    private func exportPages() throws -> [ExportHelper.PageContent] {
        let current = ExportHelper.PageContent(
            layers: layers,
            drawings: drawings,
            textNotes: textNotes,
            mediaItems: mediaItems,
            region: currentExportRect
        )
        guard canvasMode == .pages, pages.count > 1 else { return [current] }
        return try pages.map { page in
            if page.id == activePageID { return current }
            let state = try store.pageLayerState(for: notebook.id, pageID: page.id)
            let origin = page.contentOrigin ?? .zero
            let size = CanvasLayout(mode: .pages, pageHeight: page.height).pagedSize
            return ExportHelper.PageContent(
                layers: state.layers,
                drawings: state.drawings,
                textNotes: page.textNotes,
                mediaItems: page.mediaItems,
                region: CGRect(origin: origin, size: size)
            )
        }
    }

    private func handleCanvasTap(at point: CGPoint) {
        if controls.mode == .eyedropper {
            // Render only a few points around the tap.
            let region = CGRect(x: floor(point.x) - 2, y: floor(point.y) - 2, width: 4, height: 4)
            let composite = ExportHelper.renderImage(
                paper: currentPaper,
                settings: currentSettings,
                layers: layers,
                drawings: drawings,
                textNotes: textNotes,
                mediaItems: mediaItems,
                loadMedia: store.loadMediaImage,
                region: region
            )
            let local = CGPoint(x: point.x - region.minX, y: point.y - region.minY)
            if let sampled = CanvasColorSampler.sampleColor(at: local, in: composite) {
                controls.selectColor(sampled)
                controls.showFeedback("Color tomado")
            }
        } else if controls.mode == .fill {
            // The region the fill may cover: the page, the sheet, or a large area around the tap.
            let region: CGRect
            switch canvasMode {
            case .pages:
                region = CGRect(origin: .zero, size: canvasLayout.pagedSize)
            case .sheet:
                let extent = canvasLayout.contentExtent
                region = CGRect(x: 0, y: 0,
                                width: max(ExportHelper.defaultCanvasSize.width, extent.width + 40, point.x + 1),
                                height: max(ExportHelper.defaultCanvasSize.height, extent.height + 40, point.y + 1))
            case .infinite:
                region = CGRect(x: floor(point.x) - 1_000, y: floor(point.y) - 1_000, width: 2_000, height: 2_000)
            }
            let activeDrawing = (drawings[activeLayerID] ?? PKDrawing())
                .transformed(using: CGAffineTransform(translationX: -region.minX, y: -region.minY))
            if let fillImage = CanvasColorSampler.floodFill(
                at: CGPoint(x: point.x - region.minX, y: point.y - region.minY),
                fillColor: controls.inkColor.withAlphaComponent(controls.opacity),
                in: activeDrawing,
                canvasSize: region.size
            ), let filename = store.saveMediaImage(fillImage) {
                let item = CanvasMediaItem(
                    filename: filename,
                    x: region.minX,
                    y: region.minY,
                    width: region.width,
                    height: region.height
                )
                mediaItems.append(item)
                store.setMediaItems(mediaItems, for: notebook.id, pageID: activePageID)
                controls.useTrazoBrush()
                controls.showFeedback("Rellenado")
            }
        }
    }
}

private struct NotebookPlaceholder: View {
    let title: String
    let icon: String
    var message: String?
    var retry: (() -> Void)?

    var body: some View {
        if #available(iOS 17.0, *) {
            ContentUnavailableView {
                Label(title, systemImage: icon)
            } description: {
                if let message {
                    Text(message)
                }
            } actions: {
                if let retry {
                    Button("Reintentar", action: retry)
                }
            }
        } else {
            VStack(spacing: 10) {
                Image(systemName: icon)
                    .font(.title)
                    .foregroundStyle(.secondary)
                Text(title)
                    .font(.headline)
                if let message {
                    Text(message)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                if let retry {
                    Button("Reintentar", action: retry)
                }
            }
            .multilineTextAlignment(.center)
            .padding()
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }
}
