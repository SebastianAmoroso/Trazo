import SwiftUI

struct BrushPanel: View {
    @ObservedObject var controls: CanvasControls

    var body: some View {
        VStack(spacing: 8) {
            if controls.mode == .eraser {
                eraserPopoverBar
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            } else if let hint = modeHint {
                Text(hint)
                    .font(.caption2.weight(.medium))
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6)
                    .trazoGlass(Capsule())
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }

            ViewThatFits(in: .horizontal) {
                dockContent(showSwatches: true)
                    .fixedSize(horizontal: true, vertical: false)
                dockContent(showSwatches: false)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 6)
            .trazoGlass(Capsule())
            .tint(TrazoTheme.accentColor)
        }
        .padding(.horizontal, 14)
        .animation(.easeOut(duration: 0.18), value: controls.mode)
    }

    private func dockContent(showSwatches: Bool) -> some View {
        HStack(spacing: 10) {
            // Color Group
            HStack(spacing: 6) {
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
                .frame(width: 28, height: 28)
                .padding(2)
            }

            dockDivider

            // Tools Group
            HStack(spacing: 4) {
                toolButton(
                    controls.brush.name,
                    icon: controls.brush.symbol,
                    selected: controls.mode == .ink
                ) {
                    controls.useTrazoBrush()
                }

                toolButton("Borrador", icon: "eraser.fill", selected: controls.mode == .eraser) {
                    controls.toggle(.eraser)
                }

                toolButton("Lazo", icon: "lasso", selected: controls.mode == .lasso) {
                    controls.toggle(.lasso)
                }

                toolButton("Regla", icon: "ruler", selected: controls.ruler) {
                    controls.ruler.toggle()
                }

                toolButton("Cuentagotas", icon: "eyedropper", selected: controls.mode == .eyedropper) {
                    controls.toggle(.eyedropper)
                }

                toolButton("Rellenar", icon: "drop.halffull", selected: controls.mode == .fill) {
                    controls.toggle(.fill)
                }

                toolButton("Puntero láser", icon: "wand.and.rays", selected: controls.mode == .laser) {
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
                        .font(.system(size: 16, weight: .medium))
                        .foregroundStyle(controls.symmetryMode != .none ? TrazoTheme.accentColor : .primary)
                        .frame(width: 36, height: 36)
                        .contentShape(Circle())
                }
                .accessibilityLabel("Formas y guías")
            }

            dockDivider

            // History Group
            HStack(spacing: 2) {
                toolButton("Deshacer", icon: "arrow.uturn.backward", perform: controls.undo)
                    .disabled(!controls.canUndo)
                    .opacity(controls.canUndo ? 1 : 0.35)

                toolButton("Rehacer", icon: "arrow.uturn.forward", perform: controls.redo)
                    .disabled(!controls.canRedo)
                    .opacity(controls.canRedo ? 1 : 0.35)
            }
        }
    }

    private var eraserPopoverBar: some View {
        HStack(spacing: 12) {
            Picker("Modo de borrador", selection: $controls.eraserKind) {
                ForEach(EraserKind.allCases) { kind in
                    Text(kind.rawValue).tag(kind)
                }
            }
            .pickerStyle(.segmented)
            .frame(width: 146)

            if controls.eraserKind == .bitmap {
                HStack(spacing: 8) {
                    Slider(value: $controls.eraserWidth, in: 4...64) {
                        Text("Tamaño")
                    }
                    .controlSize(.small)
                    .frame(width: 110)

                    Text("\(Int(controls.eraserWidth)) pt")
                        .font(.caption2.monospacedDigit().weight(.semibold))
                        .foregroundStyle(.secondary)
                        .frame(width: 36, alignment: .trailing)
                }
            } else {
                Text("Borra trazos completos")
                    .font(.caption2.weight(.medium))
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.horizontal, 14)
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
        perform: @escaping () -> Void
    ) -> some View {
        Button(action: perform) {
            Image(systemName: icon)
                .font(.system(size: 16, weight: selected ? .semibold : .medium))
                .foregroundStyle(selected ? TrazoTheme.accentColor : .primary)
                .frame(width: 36, height: 36)
                .background {
                    if selected {
                        Circle()
                            .fill(TrazoTheme.accentColor.opacity(0.16))
                    }
                }
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}
