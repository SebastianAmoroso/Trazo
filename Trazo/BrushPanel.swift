import SwiftUI

struct BrushPanel: View {
    @ObservedObject var controls: CanvasControls
    @State private var showingStabilizer = false

    var body: some View {
        VStack(spacing: 8) {
            if controls.mode == .eraser {
                eraserPopoverBar
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            } else if showingStabilizer && controls.mode == .ink {
                stabilizerPopoverBar
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            } else if let hint = modeHint {
                Text(hint)
                    .font(.caption2.weight(.medium))
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6)
                    .trazoGlass(Capsule())
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            } else if controls.mode == .ink {
                favoritesBar
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }

            if TrazoDevice.isPhone {
                phoneDockContent
                    .padding(.horizontal, 12)
                    .padding(.vertical, 7)
                    .trazoGlass(Capsule())
                    .tint(TrazoTheme.accentColor)
            } else {
                ViewThatFits(in: .horizontal) {
                    dockContent(showSwatches: true)
                        .fixedSize(horizontal: true, vertical: false)
                    dockContent(showSwatches: false)
                }
                .padding(.horizontal, 20)
                .padding(.vertical, 8)
                .trazoGlass(Capsule())
                .tint(TrazoTheme.accentColor)
            }
        }
        .padding(.horizontal, TrazoDevice.isPhone ? 12 : 14)
        .animation(.easeOut(duration: 0.18), value: controls.mode)
    }

    private var phoneDockContent: some View {
        HStack(spacing: 10) {
            ColorPicker("Color de tinta", selection: Binding(
                get: { Color(uiColor: controls.inkColor) },
                set: { controls.selectColor(UIColor($0)) }
            ), supportsOpacity: false)
            .labelsHidden()
            .frame(width: 28, height: 28)
            .padding(2)

            dockDivider

            ScrollView(.horizontal, showsIndicators: false) {
                toolsGroup(buttonSize: 36, spacing: 6)
                    .padding(.horizontal, 2)
            }

            dockDivider

            historyGroup(buttonSize: 34, spacing: 4)
        }
    }

    private func dockContent(showSwatches: Bool) -> some View {
        HStack(spacing: 16) {
            // Color Group
            HStack(spacing: 8) {
                if showSwatches {
                    ForEach(Array(controls.recentColors.prefix(4).enumerated()), id: \.offset) { idx, color in
                        colorDot("Color reciente \(idx + 1)", color: color)
                    }
                }

                ColorPicker("Color de tinta", selection: Binding(
                    get: { Color(uiColor: controls.inkColor) },
                    set: { controls.selectColor(UIColor($0)) }
                ), supportsOpacity: false)
                .labelsHidden()
                .frame(width: 30, height: 30)
                .padding(2)
            }

            dockDivider

            // Tools Group
            toolsGroup(buttonSize: 40, spacing: 8)

            dockDivider

            // History Group
            historyGroup(buttonSize: 40, spacing: 4)
        }
    }

    private func toolsGroup(buttonSize: CGFloat, spacing: CGFloat) -> some View {
        HStack(spacing: spacing) {
            toolButton(
                controls.brush.name,
                icon: controls.brush.symbol,
                selected: controls.mode == .ink,
                size: buttonSize
            ) {
                controls.useTrazoBrush()
            }

            toolButton("Borrador", icon: "eraser.fill", selected: controls.mode == .eraser, size: buttonSize) {
                controls.toggle(.eraser)
            }

            toolButton("Lazo", icon: "lasso", selected: controls.mode == .lasso, size: buttonSize) {
                controls.toggle(.lasso)
            }

            toolButton("Estabilizador", icon: "scribble.variable", selected: showingStabilizer && controls.stabilization > 0.02, size: buttonSize) {
                withAnimation(.easeOut(duration: 0.16)) {
                    showingStabilizer.toggle()
                }
            }

            toolButton("Regla", icon: "ruler", selected: controls.ruler, size: buttonSize) {
                controls.ruler.toggle()
            }

            toolButton("Cuentagotas", icon: "eyedropper", selected: controls.mode == .eyedropper, size: buttonSize) {
                controls.toggle(.eyedropper)
            }

            toolButton("Rellenar", icon: "drop.fill", selected: controls.mode == .fill, size: buttonSize) {
                controls.toggle(.fill)
            }

            toolButton("Puntero láser", icon: "wand.and.rays", selected: controls.mode == .laser, size: buttonSize) {
                controls.toggle(.laser)
            }

            Menu {
                ForEach(ShapeKind.allCases) { kind in
                    Button {
                        controls.insertShape(kind)
                    } label: {
                        Label(kind.rawValue, systemImage: kind.symbol)
                    }
                }
                Divider()
                Toggle("QuickShape automático", isOn: $controls.quickShapeEnabled)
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
            } label: {
                Image(systemName: controls.symmetryMode != .none ? controls.symmetryMode.symbol : "square.on.circle")
                    .font(.system(size: buttonSize < 40 ? 15 : 17, weight: .medium))
                    .foregroundStyle(controls.symmetryMode != .none ? TrazoTheme.accentColor : .primary)
                    .frame(width: buttonSize, height: buttonSize)
                    .background(Color.primary.opacity(0.05), in: Circle())
                    .contentShape(Circle())
            }
            .accessibilityLabel("Formas y guías")
        }
    }

    private func historyGroup(buttonSize: CGFloat, spacing: CGFloat) -> some View {
        HStack(spacing: spacing) {
            toolButton("Deshacer", icon: "arrow.uturn.backward", size: buttonSize, perform: controls.undo)
                .disabled(!controls.canUndo)
                .opacity(controls.canUndo ? 1 : 0.35)

            toolButton("Rehacer", icon: "arrow.uturn.forward", size: buttonSize, perform: controls.redo)
                .disabled(!controls.canRedo)
                .opacity(controls.canRedo ? 1 : 0.35)
        }
    }

    private var eraserPopoverBar: some View {
        HStack(spacing: TrazoDevice.isPhone ? 8 : 12) {
            Picker("Modo de borrador", selection: $controls.eraserKind) {
                ForEach(EraserKind.allCases) { kind in
                    Text(kind.rawValue).tag(kind)
                }
            }
            .pickerStyle(.segmented)
            .frame(maxWidth: TrazoDevice.isPhone ? 132 : 146)

            if controls.eraserKind == .bitmap {
                HStack(spacing: 6) {
                    Slider(value: $controls.eraserWidth, in: 4...64) {
                        Text("Tamaño")
                    }
                    .controlSize(.small)
                    .frame(minWidth: TrazoDevice.isPhone ? 68 : 110, maxWidth: 110)

                    Text("\(Int(controls.eraserWidth)) pt")
                        .font(.caption2.monospacedDigit().weight(.semibold))
                        .foregroundStyle(.secondary)
                        .frame(width: 36, alignment: .trailing)
                }
            } else {
                Text("Borra trazos completos")
                    .font(.caption2.weight(.medium))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
        }
        .padding(.horizontal, TrazoDevice.isPhone ? 12 : 14)
        .padding(.vertical, 8)
        .trazoGlass(Capsule())
        .tint(TrazoTheme.accentColor)
    }

    private var stabilizerPopoverBar: some View {
        HStack(spacing: TrazoDevice.isPhone ? 8 : 10) {
            Image(systemName: "scribble.variable")
                .font(.caption.weight(.semibold))
                .foregroundStyle(controls.stabilization > 0.02 ? TrazoTheme.accentColor : .secondary)

            Text("Estabilizador")
                .font(.caption.weight(.medium))
                .lineLimit(1)

            Slider(value: $controls.stabilization, in: 0...1) {
                Text("Estabilizador")
            }
            .controlSize(.small)
            .frame(minWidth: TrazoDevice.isPhone ? 70 : 120, maxWidth: 120)

            Text("\(Int(controls.stabilization * 100))%")
                .font(.caption2.monospacedDigit().weight(.semibold))
                .foregroundStyle(.secondary)
                .frame(width: 36, alignment: .trailing)
        }
        .padding(.horizontal, TrazoDevice.isPhone ? 12 : 14)
        .padding(.vertical, 8)
        .trazoGlass(Capsule())
        .tint(TrazoTheme.accentColor)
    }

    private var modeHint: String? {
        switch controls.mode {
        case .eyedropper: "Toca el lienzo para tomar un color"
        case .fill: "Toca dentro de un trazo para rellenar"
        case .laser: "Puntero láser activo (no deja tinta)"
        default: nil
        }
    }

    private var dockDivider: some View {
        Capsule()
            .fill(Color.primary.opacity(0.16))
            .frame(width: 1, height: 22)
    }

    private func colorDot(_ title: String, color: UIColor) -> some View {
        let selected = controls.mode == .ink && controls.inkColor.isEqual(color)
        return Button {
            controls.selectColor(color)
        } label: {
            Circle()
                .fill(Color(uiColor: color))
                .frame(width: 20, height: 20)
                .overlay {
                    Circle()
                        .strokeBorder(Color.primary.opacity(0.18), lineWidth: 1)
                }
                .padding(3)
                .overlay {
                    if selected {
                        Circle()
                            .strokeBorder(TrazoTheme.accentColor, lineWidth: 2)
                    }
                }
                .scaleEffect(selected ? 1.08 : 1.0)
                .frame(width: 30, height: 36)
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(title)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private func toolButton(
        _ label: String,
        icon: String,
        selected: Bool = false,
        size: CGFloat = 40,
        perform: @escaping () -> Void
    ) -> some View {
        Button(action: perform) {
            Image(systemName: icon)
                .font(.system(size: size < 40 ? 15 : 17, weight: selected ? .semibold : .medium))
                .foregroundStyle(selected ? TrazoTheme.accentColor : .primary)
                .frame(width: size, height: size)
                .background {
                    Circle()
                        .fill(selected ? TrazoTheme.accentColor.opacity(0.18) : Color.primary.opacity(0.05))
                }
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    @ViewBuilder
    private var favoritesBar: some View {
        if TrazoDevice.isPhone {
            HStack(spacing: 6) {
                if !controls.favoriteBrushes.isEmpty {
                    ScrollView(.horizontal, showsIndicators: false) {
                        favoriteItems
                    }
                    .frame(maxWidth: 260)
                }
                saveFavoriteButton
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .trazoGlass(Capsule())
        } else {
            HStack(spacing: 6) {
                favoriteItems
                saveFavoriteButton
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .trazoGlass(Capsule())
        }
    }

    private var favoriteItems: some View {
        HStack(spacing: 6) {
            ForEach(controls.favoriteBrushes) { fav in
                let isCurrent = controls.brush == fav.preset
                    && controls.inkColor.hexString == fav.colorHex
                    && abs(controls.width - fav.width) < 0.25
                    && abs(controls.opacity - fav.opacity) < 0.05
                Button {
                    controls.applyFavorite(fav)
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: fav.preset.symbol)
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(Color(uiColor: fav.color))
                        Text(fav.width.formatted(.number.precision(.fractionLength(0...1))))
                            .font(.caption2.monospacedDigit().weight(.medium))
                            .foregroundStyle(.primary)
                    }
                    .padding(.horizontal, 9)
                    .padding(.vertical, 5)
                    .background(
                        isCurrent ? TrazoTheme.accentColor.opacity(0.18) : Color.primary.opacity(0.05),
                        in: Capsule()
                    )
                    .overlay {
                        Capsule()
                            .strokeBorder(isCurrent ? TrazoTheme.accentColor : .clear, lineWidth: 1.2)
                    }
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Favorito \(fav.preset.name) \(fav.width.formatted(.number.precision(.fractionLength(1)))) puntos")
                .contextMenu {
                    Button(role: .destructive) {
                        controls.removeFavorite(fav.id)
                    } label: {
                        Label("Quitar de favoritos", systemImage: "trash")
                    }
                }
            }
        }
    }

    private var saveFavoriteButton: some View {
        Button {
            controls.saveCurrentBrushAsFavorite()
        } label: {
            Image(systemName: "star.circle.fill")
                .font(.system(size: 16))
                .foregroundStyle(TrazoTheme.accentColor)
                .padding(.horizontal, 4)
                .padding(.vertical, 3)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Guardar pincel actual en favoritos")
    }
}
