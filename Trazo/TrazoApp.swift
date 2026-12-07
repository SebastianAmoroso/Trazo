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
    @State private var selection: UUID?
    @State private var showingLibrary = false
    @State private var searchText = ""
    @State private var selectedFolder: String? = nil
    @State private var notebookPendingDeletion: Notebook?
    @State private var organizationNotebook: Notebook?
    @State private var draftFolder = ""
    @State private var draftTags = ""
    @Environment(\.scenePhase) private var scenePhase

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
            return inTitle || inFolder || inTags
        }
    }

    private var pinnedNotebooks: [Notebook] {
        filteredNotebooks.filter { $0.isPinned == true }
    }

    private var unpinnedNotebooks: [Notebook] {
        filteredNotebooks.filter { $0.isPinned != true }
    }

    var body: some View {
        NavigationStack {
            detail
                .toolbar {
                    ToolbarItem(placement: .navigationBarLeading) {
                        Button {
                            showingLibrary.toggle()
                        } label: {
                            Label("Cuadernos", systemImage: showingLibrary ? "books.vertical.fill" : "books.vertical")
                                .trazoToolbarIcon()
                        }
                        .accessibilityAddTraits(showingLibrary ? .isSelected : [])
                        .popover(isPresented: $showingLibrary, attachmentAnchor: .rect(.bounds), arrowEdge: .top) {
                            FloatingLibraryPanel(
                                canCreate: store.libraryError == nil,
                                onCreate: addNotebook,
                                onClose: { showingLibrary = false }
                            ) {
                                libraryContent
                            }
                            .trazoAnchoredPopover()
                        }
                    }
                }
        }
        .tint(TrazoTheme.accentColor)
        .onChange(of: scenePhase) { phase in
            if phase != .active {
                store.flushDrawings()
            }
        }
    }

    @ViewBuilder
    private var libraryContent: some View {
        if let error = store.libraryError {
            NotebookPlaceholder(title: "Biblioteca", icon: "exclamationmark.triangle", message: error,
                                retry: store.reloadLibrary)
                .frame(minHeight: 150)
        } else if store.notebooks.isEmpty {
            NotebookPlaceholder(title: "Sin cuadernos", icon: "books.vertical", message: "Crea uno con el botón +.")
                .frame(minHeight: 136)
        } else {
            TextField("Buscar cuadernos, carpetas o etiquetas", text: $searchText)
                .textFieldStyle(.roundedBorder)
            if !store.allFolders.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 6) {
                        folderChip(title: "Todas", isSelected: selectedFolder == nil) {
                            selectedFolder = nil
                        }
                        ForEach(store.allFolders, id: \.self) { folder in
                            folderChip(title: folder, isSelected: selectedFolder == folder) {
                                selectedFolder = selectedFolder == folder ? nil : folder
                            }
                        }
                    }
                }
            }
            if filteredNotebooks.isEmpty {
                NotebookPlaceholder(title: "Sin resultados", icon: "magnifyingglass")
                    .frame(minHeight: 125)
            } else {
                notebookList
            }
        }
    }

    private func folderChip(title: String, isSelected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.caption2.weight(isSelected ? .semibold : .medium))
                .foregroundStyle(isSelected ? TrazoTheme.accentColor : .secondary)
                .padding(.horizontal, 10)
                .padding(.vertical, 5)
                .background(
                    isSelected ? TrazoTheme.accentColor.opacity(0.14) : Color.primary.opacity(0.06),
                    in: Capsule()
                )
        }
        .buttonStyle(.plain)
    }

    private static let rowHeight: CGFloat = 76
    private static let headerHeight: CGFloat = 26
    private static let maxListHeight: CGFloat = 340

    /// A `List` (not a stack) so the swipe actions on each row actually work.
    private var notebookList: some View {
        let showsHeaders = !pinnedNotebooks.isEmpty
        let contentHeight = CGFloat(filteredNotebooks.count) * Self.rowHeight
            + (showsHeaders ? Self.headerHeight * (unpinnedNotebooks.isEmpty ? 1 : 2) : 0)
        return List {
            if !pinnedNotebooks.isEmpty {
                listHeader("Fijados")
                ForEach(pinnedNotebooks) { notebook in
                    notebookRow(notebook)
                }
            }
            if !unpinnedNotebooks.isEmpty {
                if showsHeaders {
                    listHeader("Cuadernos")
                }
                ForEach(unpinnedNotebooks) { notebook in
                    notebookRow(notebook)
                }
            }
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
        .environment(\.defaultMinListRowHeight, 0)
        .scrollDisabled(contentHeight <= Self.maxListHeight)
        .frame(height: min(contentHeight, Self.maxListHeight))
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
                if selection == notebook.id { selection = nil }
                store.deleteNotebook(notebook.id)
            }
        } message: { _ in
            Text("Se borrarán todas sus páginas y capas. Esta acción no se puede deshacer.")
        }
    }

    private func listHeader(_ title: String) -> some View {
        Text(title)
            .font(.caption.weight(.semibold))
            .foregroundStyle(.secondary)
            .padding(.horizontal, 4)
            .frame(height: Self.headerHeight, alignment: .bottomLeading)
            .listRowInsets(EdgeInsets())
            .listRowSeparator(.hidden)
            .listRowBackground(Color.clear)
    }

    private func addNotebook() {
        if let notebook = store.createNotebook() {
            openNotebook(notebook)
        }
    }

    private func openNotebook(_ notebook: Notebook) {
        selection = notebook.id
        showingLibrary = false
    }

    @ViewBuilder
    private func notebookRow(_ notebook: Notebook) -> some View {
        let pattern = (notebook.paperSettings ?? .default).pattern
        Button {
            openNotebook(notebook)
        } label: {
            HStack(spacing: 10) {
                NotebookThumbnail(notebook: notebook, store: store)
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 4) {
                        if notebook.isPinned == true {
                            Image(systemName: "pin.fill")
                                .font(.caption2)
                                .foregroundStyle(TrazoTheme.accentColor)
                        }
                        Text(notebook.title)
                            .font(.body)
                            .lineLimit(1)
                    }
                    HStack(spacing: 6) {
                        Text(pattern.title)
                        if let updatedAt = notebook.updatedAt {
                            Text("·")
                            Text(updatedAt, style: .relative)
                        }
                    }
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                }
            }
            .trazoLibraryRow()
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selection == notebook.id ? .isSelected : [])
        .frame(height: Self.rowHeight - 6)
        .listRowInsets(EdgeInsets(top: 3, leading: 0, bottom: 3, trailing: 0))
        .listRowSeparator(.hidden)
        .listRowBackground(Color.clear)
        .swipeActions(edge: .trailing, allowsFullSwipe: false) {
            Button(role: .destructive) {
                notebookPendingDeletion = notebook
            } label: {
                Label("Eliminar", systemImage: "trash")
            }
        }
        .swipeActions(edge: .leading) {
            Button {
                store.togglePin(notebook.id)
            } label: {
                Label(notebook.isPinned == true ? "Desfijar" : "Fijar", systemImage: notebook.isPinned == true ? "pin.slash" : "pin")
            }
            .tint(TrazoTheme.accentColor)
        }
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
            Divider()
            Button(role: .destructive) {
                notebookPendingDeletion = notebook
            } label: {
                Label("Eliminar", systemImage: "trash")
            }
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
    private var detail: some View {
        if let notebook = store.notebooks.first(where: { $0.id == selection }) {
            NotebookView(notebook: notebook, store: store)
                .id(notebook.id)
        } else {
            VStack(spacing: 14) {
                NotebookPlaceholder(title: "Selecciona un cuaderno", icon: "pencil.and.outline")
                    .fixedSize(horizontal: false, vertical: true)

                Button("Abrir biblioteca") { showingLibrary = true }
                    .buttonStyle(.borderedProminent)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background { TrazoGlassBackdrop() }
            .navigationTitle("Trazo")
            .trazoNavigationBar()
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
    @State private var mediaItems: [CanvasMediaItem] = []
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

    @StateObject private var controls = CanvasControls()
    @AppStorage("drawWithFinger") private var drawWithFinger = true

    private var currentPaper: Paper { notebook.paper ?? .white }
    private var currentSettings: PaperSettings { notebook.paperSettings ?? .default }

    var body: some View {
        Group {
            if isLoaded {
                VStack(spacing: 0) {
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
                            drawWithFinger: drawWithFinger,
                            drawingChanged: { layerID, updatedDrawing in
                                drawings[layerID] = updatedDrawing
                                store.queuePageLayerDrawing(updatedDrawing, layerID: layerID, layers: layers, for: notebook.id, pageID: activePageID)
                            },
                            viewportChanged: { offset, _ in
                                viewportOffset = offset
                            },
                            onCanvasTap: handleCanvasTap
                        )
                        .overlay {
                            if !mediaItems.isEmpty {
                                MediaOverlay(
                                    items: $mediaItems,
                                    store: store,
                                    contentOffset: viewportOffset,
                                    zoomScale: controls.zoomScale,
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
                                    paper: currentPaper,
                                    contentOffset: viewportOffset,
                                    zoomScale: controls.zoomScale,
                                    onCommit: {
                                        store.setTextNotes(textNotes, for: notebook.id, pageID: activePageID)
                                    }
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
                    .overlay(alignment: .trailing) {
                        if showingBrushPanel {
                            BrushAdjustments(controls: controls)
                                .padding(.trailing, 10)
                        }
                    }
                    .overlay(alignment: .bottom) {
                        if showingBrushPanel {
                            BrushPanel(controls: controls)
                                .padding(.bottom, 12)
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
                    editorButtons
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
        .photosPicker(isPresented: $showingPhotoPicker, selection: $selectedPhotoItem, matching: .images)
        .onChange(of: selectedPhotoItem) { newItem in
            guard let newItem else { return }
            Task {
                if let data = try? await newItem.loadTransferable(type: Data.self),
                   let image = UIImage(data: data),
                   let filename = store.saveMediaImage(image) {
                    let ratio = image.size.height / max(1, image.size.width)
                    let width: Double = 360
                    let item = CanvasMediaItem(filename: filename, width: width, height: width * ratio)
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
                let item = CanvasMediaItem(filename: filename, x: 70, y: 70, width: width, height: width * ratio)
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
    private var editorButtons: some View {
        Button {
            showingPaper = false
            showingLayers = false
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

        Button {
            showingBrushLibrary = false
            showingLayers = false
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
                onSelectPaper: { store.setPaper($0, for: notebook.id) },
                onUpdateSettings: { store.setPaperSettings($0, for: notebook.id) },
                onClose: { showingPaper = false }
            )
            .trazoAnchoredPopover()
        }

        Button {
            showingPaper = false
            showingBrushLibrary = false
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
                pages: pages,
                activePageID: activePageID,
                onSelect: { switchToPage($0) },
                onAdd: {
                    if let newPage = store.addPage(for: notebook.id) {
                        pages = store.pages(for: notebook.id)
                        switchToPage(newPage.id)
                    }
                },
                onDuplicate: { pageID in
                    if let copy = store.duplicatePage(pageID, for: notebook.id) {
                        pages = store.pages(for: notebook.id)
                        switchToPage(copy.id)
                    }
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

        Button {
            showingPaper = false
            showingBrushLibrary = false
            showingLayers = false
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

        Menu {
            Button {
                let note = CanvasTextNote(
                    x: max(40, (viewportOffset.x + 120) / max(0.5, controls.zoomScale)),
                    y: max(60, (viewportOffset.y + 140) / max(0.5, controls.zoomScale)),
                    colorHex: currentPaper.isDark ? "#FFFFFF" : "#1C1C1E"
                )
                textNotes.append(note)
                store.setTextNotes(textNotes, for: notebook.id, pageID: activePageID)
            } label: {
                Label("Agregar nota de texto", systemImage: "text.bubble")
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
                    textNotes: textNotes
                )
                shareItems = [image]
            } label: {
                Label("Exportar como imagen (PNG)", systemImage: "photo")
            }

            Button {
                let pdfData = ExportHelper.renderPDF(
                    paper: currentPaper,
                    settings: currentSettings,
                    layers: layers,
                    drawings: drawings,
                    textNotes: textNotes
                )
                do {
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
        } label: {
            Label("Más acciones", systemImage: "ellipsis.circle")
                .trazoToolbarIcon()
        }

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
        let targetPageID = notebook.activePageID.flatMap { id in pages.contains(where: { $0.id == id }) ? id : nil }
            ?? pages.first?.id ?? UUID()
        switchToPage(targetPageID)
    }

    private func switchToPage(_ pageID: UUID) {
        do {
            store.setActivePage(pageID, for: notebook.id)
            activePageID = pageID
            let state = try store.pageLayerState(for: notebook.id, pageID: pageID)
            layers = state.layers
            drawings = state.drawings
            activeLayerID = state.activeLayerID
            let page = pages.first(where: { $0.id == pageID })
            textNotes = page?.textNotes ?? []
            mediaItems = page?.mediaItems ?? []
            isLoaded = true
            loadingError = nil
        } catch {
            loadingError = error.localizedDescription
        }
    }

    private func handleCanvasTap(at point: CGPoint) {
        if controls.mode == .eyedropper {
            let composite = ExportHelper.renderImage(
                paper: currentPaper,
                settings: currentSettings,
                layers: layers,
                drawings: drawings,
                textNotes: textNotes
            )
            if let sampled = CanvasColorSampler.sampleColor(at: point, in: composite) {
                controls.selectColor(sampled)
                controls.showFeedback("Color tomado")
            }
        } else if controls.mode == .fill {
            let activeDrawing = drawings[activeLayerID] ?? PKDrawing()
            if let fillImage = CanvasColorSampler.floodFill(
                at: point,
                fillColor: controls.inkColor.withAlphaComponent(controls.opacity),
                in: activeDrawing,
                canvasSize: ExportHelper.defaultCanvasSize
            ), let filename = store.saveMediaImage(fillImage) {
                let item = CanvasMediaItem(
                    filename: filename,
                    x: 0,
                    y: 0,
                    width: ExportHelper.defaultCanvasSize.width,
                    height: ExportHelper.defaultCanvasSize.height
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
