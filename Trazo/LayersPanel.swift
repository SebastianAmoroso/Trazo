import SwiftUI
import PencilKit

struct LayersPanel: View {
    @Binding var layers: [CanvasLayer]
    @Binding var drawings: [UUID: PKDrawing]
    @Binding var activeLayerID: UUID
    let paper: Paper
    let onCommit: () -> Void
    let onClearLayer: (UUID) -> Void
    let onClose: () -> Void

    @State private var renamingLayerID: UUID?
    @State private var draftName = ""

    var body: some View {
        VStack(spacing: 10) {
            HStack {
                Text("Capas")
                    .font(.headline)
                Spacer()
                Button {
                    addLayer()
                } label: {
                    Label("Nueva capa", systemImage: "plus")
                        .labelStyle(.iconOnly)
                }
                .accessibilityLabel("Nueva capa")
                Button(action: onClose) {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 4)

            if layers.count <= 4 {
                layersList
            } else {
                ScrollView {
                    layersList
                }
                .frame(height: 250)
            }

            if let activeIndex = layers.firstIndex(where: { $0.id == activeLayerID }) {
                Divider()
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Text("Fusión")
                            .font(.caption.weight(.medium))
                        Spacer()
                        Picker("Modo de fusión", selection: Binding(
                            get: {
                                guard let idx = layers.firstIndex(where: { $0.id == activeLayerID }) else { return LayerBlendMode.normal }
                                return layers[idx].blendMode
                            },
                            set: { mode in
                                guard let idx = layers.firstIndex(where: { $0.id == activeLayerID }) else { return }
                                layers[idx].blendMode = mode
                                onCommit()
                            }
                        )) {
                            ForEach(LayerBlendMode.allCases) { mode in
                                Text(mode.rawValue).tag(mode)
                            }
                        }
                        .pickerStyle(.menu)
                        .controlSize(.small)
                    }

                    HStack {
                        Text("Opacidad de \(layers[activeIndex].name)")
                            .font(.caption.weight(.medium))
                        Spacer()
                        Text("\(Int(layers[activeIndex].opacity * 100))%")
                            .font(.caption.monospacedDigit())
                            .foregroundStyle(.secondary)
                    }
                    Slider(
                        value: Binding(
                            get: {
                                guard let idx = layers.firstIndex(where: { $0.id == activeLayerID }) else { return 1.0 }
                                return layers[idx].opacity
                            },
                            set: { val in
                                guard let idx = layers.firstIndex(where: { $0.id == activeLayerID }) else { return }
                                layers[idx].opacity = val
                                onCommit()
                            }
                        ),
                        in: 0.05...1.0
                    )
                    .controlSize(.small)
                }
            }
        }
        .padding(14)
        .frame(minWidth: 280, idealWidth: 310, maxWidth: 330)
        .alert("Renombrar capa", isPresented: Binding(
            get: { renamingLayerID != nil },
            set: { if !$0 { renamingLayerID = nil } }
        )) {
            TextField("Nombre de la capa", text: $draftName)
            Button("Cancelar", role: .cancel) { renamingLayerID = nil }
            Button("Guardar") {
                if let id = renamingLayerID,
                   let idx = layers.firstIndex(where: { $0.id == id }) {
                    let trimmed = draftName.trimmingCharacters(in: .whitespacesAndNewlines)
                    if !trimmed.isEmpty {
                        layers[idx].name = trimmed
                        onCommit()
                    }
                }
                renamingLayerID = nil
            }
        }
    }

    private var layersList: some View {
        VStack(spacing: 6) {
            ForEach(layers) { layer in
                layerRow(layer: layer)
            }
        }
    }

    @ViewBuilder
    private func layerRow(layer: CanvasLayer) -> some View {
        let isActive = layer.id == activeLayerID
        let index = layers.firstIndex(where: { $0.id == layer.id }) ?? 0
        HStack(spacing: 8) {
            // Thumbnail
            LayerThumbnail(drawing: drawings[layer.id] ?? PKDrawing(), paper: paper)
                .frame(width: 44, height: 32)
                .clipShape(RoundedRectangle(cornerRadius: 6))
                .overlay {
                    RoundedRectangle(cornerRadius: 6)
                        .strokeBorder(Color.gray.opacity(0.35), lineWidth: 1)
                }

            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 4) {
                    Text(layer.name)
                        .font(.subheadline.weight(isActive ? .semibold : .regular))
                        .lineLimit(1)
                    if layer.isLocked {
                        Image(systemName: "lock.fill")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }
                }
                Text("\(Int(layer.opacity * 100))% · \(layer.blendMode.rawValue)")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }

            Spacer()

            Button {
                if let idx = layers.firstIndex(where: { $0.id == layer.id }) {
                    layers[idx].isVisible.toggle()
                    onCommit()
                }
            } label: {
                Image(systemName: layer.isVisible ? "eye" : "eye.slash")
                    .foregroundStyle(layer.isVisible ? .primary : .secondary)
                    .frame(width: 28, height: 28)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(layer.isVisible ? "Ocultar capa" : "Mostrar capa")

            Menu {
                Button {
                    draftName = layer.name
                    renamingLayerID = layer.id
                } label: {
                    Label("Renombrar", systemImage: "pencil")
                }
                Button {
                    if let idx = layers.firstIndex(where: { $0.id == layer.id }) {
                        layers[idx].isLocked.toggle()
                        onCommit()
                    }
                } label: {
                    Label(layer.isLocked ? "Desbloquear" : "Bloquear", systemImage: layer.isLocked ? "lock.open" : "lock")
                }
                Button {
                    if let idx = layers.firstIndex(where: { $0.id == layer.id }) {
                        duplicateLayer(at: idx)
                    }
                } label: {
                    Label("Duplicar", systemImage: "plus.square.on.square")
                }
                if index < layers.count - 1 {
                    Button {
                        if let idx = layers.firstIndex(where: { $0.id == layer.id }), idx < layers.count - 1 {
                            mergeDown(at: idx)
                        }
                    } label: {
                        Label("Fusionar hacia abajo", systemImage: "square.stack.3d.down.right")
                    }
                }
                if index > 0 {
                    Button {
                        if let idx = layers.firstIndex(where: { $0.id == layer.id }), idx > 0 {
                            layers.swapAt(idx, idx - 1)
                            onCommit()
                        }
                    } label: {
                        Label("Subir capa", systemImage: "arrow.up")
                    }
                }
                if index < layers.count - 1 {
                    Button {
                        if let idx = layers.firstIndex(where: { $0.id == layer.id }), idx < layers.count - 1 {
                            layers.swapAt(idx, idx + 1)
                            onCommit()
                        }
                    } label: {
                        Label("Bajar capa", systemImage: "arrow.down")
                    }
                }
                Button(role: .destructive) {
                    onClearLayer(layer.id)
                } label: {
                    Label("Limpiar capa", systemImage: "eraser")
                }
                if layers.count > 1 {
                    Button(role: .destructive) {
                        if let idx = layers.firstIndex(where: { $0.id == layer.id }) {
                            deleteLayer(at: idx)
                        }
                    } label: {
                        Label("Eliminar capa", systemImage: "trash")
                    }
                }
            } label: {
                Image(systemName: "ellipsis.circle")
                    .foregroundStyle(.secondary)
                    .frame(width: 28, height: 28)
            }
            .accessibilityLabel("Opciones de \(layer.name)")
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 6)
        .background(isActive ? TrazoTheme.accentColor.opacity(0.14) : Color.primary.opacity(0.04), in: RoundedRectangle(cornerRadius: 10))
        .overlay {
            RoundedRectangle(cornerRadius: 10)
                .strokeBorder(isActive ? TrazoTheme.accentColor : .clear, lineWidth: 1.5)
        }
        .contentShape(Rectangle())
        .onTapGesture {
            activeLayerID = layer.id
        }
    }

    private func addLayer() {
        let newLayer = CanvasLayer(name: "Capa \(layers.count + 1)")
        layers.insert(newLayer, at: 0)
        drawings[newLayer.id] = PKDrawing()
        activeLayerID = newLayer.id
        onCommit()
    }

    private func duplicateLayer(at index: Int) {
        guard layers.indices.contains(index) else { return }
        let source = layers[index]
        let copy = CanvasLayer(name: "\(source.name) copia", isVisible: source.isVisible, opacity: source.opacity)
        layers.insert(copy, at: index)
        drawings[copy.id] = drawings[source.id] ?? PKDrawing()
        activeLayerID = copy.id
        onCommit()
    }

    private func deleteLayer(at index: Int) {
        guard layers.count > 1, layers.indices.contains(index) else { return }
        let removed = layers.remove(at: index)
        drawings[removed.id] = nil
        if activeLayerID == removed.id {
            activeLayerID = layers[min(index, layers.count - 1)].id
        }
        onCommit()
    }

    private func mergeDown(at index: Int) {
        guard index < layers.count - 1 else { return }
        let upper = layers[index]
        let lower = layers[index + 1]
        var merged = drawings[lower.id] ?? PKDrawing()
        if let upperDrawing = drawings[upper.id] {
            merged.strokes.append(contentsOf: upperDrawing.strokes)
        }
        drawings[lower.id] = merged
        drawings[upper.id] = nil
        layers.remove(at: index)
        activeLayerID = lower.id
        onCommit()
    }
}

private struct LayerThumbnail: View {
    let drawing: PKDrawing
    let paper: Paper
    @State private var image: UIImage?

    var body: some View {
        ZStack {
            Color(uiColor: paper.color)
            if let image, let bitmap = image.cgImage {
                Image(decorative: bitmap, scale: image.scale)
                    .resizable()
                    .scaledToFit()
            }
        }
        .task(id: "\(drawing.strokes.count)|\(drawing.bounds)") {
            image = LayerThumbnailRenderer.render(drawing)
        }
    }
}

/// Never hand a PencilKit image straight to SwiftUI: on iOS 16, `Image(uiImage:)` with the
/// image `PKDrawing.image` returns (empty, or in a format CoreUI rejects) throws and the app
/// crashes when the layers panel opens. Redraw the ink into a plain 8-bit bitmap instead,
/// framed on the strokes so ink anywhere on the page shows up.
enum LayerThumbnailRenderer {
    static let size = CGSize(width: 44, height: 32)

    static func render(_ drawing: PKDrawing) -> UIImage? {
        let bounds = drawing.bounds
        guard !drawing.strokes.isEmpty, !bounds.isEmpty, !bounds.isInfinite,
              bounds.width.isFinite, bounds.height.isFinite else { return nil }

        let aspect = size.width / size.height
        let captureWidth = max(84, bounds.width * 1.15, bounds.height * 1.15 * aspect)
        let captureHeight = captureWidth / aspect
        let crop = CGRect(x: bounds.midX - captureWidth / 2, y: bounds.midY - captureHeight / 2,
                          width: captureWidth, height: captureHeight)

        let format = UIGraphicsImageRendererFormat()
        format.scale = 2
        format.opaque = false
        format.preferredRange = .standard
        let destination = CGRect(origin: .zero, size: size)
        let image = UIGraphicsImageRenderer(size: size, format: format).image { _ in
            UITraitCollection(userInterfaceStyle: .light).performAsCurrent {
                drawing.image(from: crop, scale: size.width * format.scale / crop.width)
                    .draw(in: destination)
            }
        }
        return image.cgImage == nil ? nil : image
    }
}
