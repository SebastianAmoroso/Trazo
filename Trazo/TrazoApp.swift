import SwiftUI
import PencilKit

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
    @State private var notebookPendingDeletion: Notebook?
    @Environment(\.scenePhase) private var scenePhase

    private var filteredNotebooks: [Notebook] {
        let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty else { return store.notebooks }
        return store.notebooks.filter { $0.title.localizedCaseInsensitiveContains(query) }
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
            TextField("Buscar cuadernos", text: $searchText)
                .textFieldStyle(.roundedBorder)
            if filteredNotebooks.isEmpty {
                NotebookPlaceholder(title: "Sin resultados", icon: "magnifyingglass")
                    .frame(minHeight: 125)
            } else {
                notebookList
            }
        }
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
            Divider()
            Button(role: .destructive) {
                notebookPendingDeletion = notebook
            } label: {
                Label("Eliminar", systemImage: "trash")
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

    @State private var layers: [CanvasLayer] = []
    @State private var drawings: [UUID: PKDrawing] = [:]
    @State private var activeLayerID: UUID = UUID()
    @State private var textNotes: [CanvasTextNote] = []
    @State private var isLoaded = false
    @State private var loadingError: String?

    @State private var editingTitle = false
    @State private var showingBrushPanel = false
    @State private var showingBrushLibrary = false
    @State private var showingPaper = false
    @State private var showingLayers = false
    @State private var showingColors = false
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
                                store.queueLayerDrawing(updatedDrawing, layerID: layerID, layers: layers, for: notebook.id)
                            },
                            viewportChanged: { offset, _ in
                                viewportOffset = offset
                            }
                        )
                        .overlay {
                            if !textNotes.isEmpty {
                                CanvasTextOverlay(
                                    notes: $textNotes,
                                    paper: currentPaper,
                                    contentOffset: viewportOffset,
                                    zoomScale: controls.zoomScale,
                                    onCommit: {
                                        store.setTextNotes(textNotes, for: notebook.id)
                                    }
                                )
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
                    store.queueLayerMetadata(layers, for: notebook.id)
                    if let activeDrawing = drawings[activeLayerID] {
                        store.queueLayerDrawing(activeDrawing, layerID: activeLayerID, layers: layers, for: notebook.id)
                    }
                },
                onClearLayer: { layerID in
                    if layerID == activeLayerID {
                        controls.clearActiveLayer()
                    } else {
                        drawings[layerID] = PKDrawing()
                        store.queueLayerDrawing(PKDrawing(), layerID: layerID, layers: layers, for: notebook.id)
                    }
                },
                onClose: { showingLayers = false }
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
                store.setTextNotes(textNotes, for: notebook.id)
            } label: {
                Label("Agregar nota de texto", systemImage: "text.bubble")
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
        do {
            let state = try store.layerState(for: notebook.id)
            layers = state.layers
            drawings = state.drawings
            activeLayerID = state.activeLayerID
            textNotes = notebook.textNotes ?? []
            isLoaded = true
            loadingError = nil
        } catch {
            loadingError = error.localizedDescription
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
