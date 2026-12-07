import SwiftUI

/// Lets the user choose how the canvas behaves for this notebook and for new notebooks.
struct CanvasSettingsView: View {
    @Binding var mode: CanvasLayoutMode
    @Binding var drawWithFinger: Bool
    @Binding var deskAppearance: CanvasDeskAppearance
    @Binding var deskColorHex: String
    let pageCount: Int
    let onAddPage: () -> Void

    @AppStorage(CanvasLayoutMode.defaultsKey) private var defaultModeRaw = CanvasLayoutMode.sheet.rawValue
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    ForEach(CanvasLayoutMode.allCases) { option in
                        Button {
                            withAnimation(.snappy) { mode = option }
                        } label: {
                            ModeRow(mode: option, isSelected: option == mode)
                        }
                        .buttonStyle(.plain)
                        .accessibilityAddTraits(option == mode ? .isSelected : [])
                    }
                } header: {
                    Text("Tipo de lienzo de este cuaderno")
                } footer: {
                    Text("Puedes cambiar de tipo cuando quieras: lo que ya escribiste se conserva.")
                }

                if mode == .pages {
                    Section {
                        LabeledContent("Páginas en el cuaderno", value: "\(pageCount)")
                        Button {
                            onAddPage()
                            dismiss()
                        } label: {
                            Label("Añadir página", systemImage: "plus.rectangle.on.rectangle")
                        }
                    } footer: {
                        Text("Cambia de página con el botón Páginas de la barra.")
                    }
                }

                if mode != .infinite {
                    Section {
                        Picker("Color", selection: $deskAppearance) {
                            ForEach(CanvasDeskAppearance.allCases) { appearance in
                                Text(appearance.title).tag(appearance)
                            }
                        }
                        if deskAppearance == .custom {
                            ColorPicker("Color personalizado", selection: customDeskColor, supportsOpacity: false)
                        }
                    } header: {
                        Text("Fondo del lienzo")
                    } footer: {
                        Text("Cambia el espacio alrededor de la hoja.")
                    }
                }

                Section {
                    Picker("Para cuadernos nuevos", selection: $defaultModeRaw) {
                        ForEach(CanvasLayoutMode.allCases) { option in
                            Label(option.title, systemImage: option.symbol).tag(option.rawValue)
                        }
                    }
                } header: {
                    Text("Predeterminado")
                }

                #if !targetEnvironment(macCatalyst)
                Section {
                    Toggle(isOn: $drawWithFinger) {
                        Label("Dibujar con el dedo", systemImage: "hand.draw")
                    }
                } footer: {
                    Text("Si lo desactivas, el dedo solo desplaza el lienzo y el Apple Pencil dibuja.")
                }
                #endif
            }
            .navigationTitle("Configuración del lienzo")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Listo") { dismiss() }
                }
            }
        }
    }

    private var customDeskColor: Binding<Color> {
        Binding(
            get: { Color(uiColor: UIColor(hex: deskColorHex) ?? .darkGray) },
            set: { deskColorHex = UIColor($0).hexString }
        )
    }
}

private struct ModeRow: View {
    let mode: CanvasLayoutMode
    let isSelected: Bool

    var body: some View {
        HStack(spacing: 14) {
            ModePreview(mode: mode)
                .frame(width: 64, height: 52)
            VStack(alignment: .leading, spacing: 3) {
                Text(mode.title)
                    .font(.body.weight(.semibold))
                Text(mode.summary)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 8)
            Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                .font(.title3)
                .foregroundStyle(isSelected ? Color.accentColor : Color.secondary.opacity(0.5))
        }
        .padding(.vertical, 4)
        .contentShape(Rectangle())
    }
}

/// Small drawing that shows the shape of each canvas mode.
private struct ModePreview: View {
    let mode: CanvasLayoutMode

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 8)
                .fill(Color(uiColor: .tertiarySystemFill))
            switch mode {
            case .sheet:
                VStack(spacing: 0) {
                    lines
                        .frame(width: 30, height: 34)
                        .background(Color.white, in: UnevenRoundedRectangle(topLeadingRadius: 2, topTrailingRadius: 2))
                    Image(systemName: "chevron.compact.down")
                        .font(.caption2.weight(.bold))
                        .foregroundStyle(.secondary)
                }
                .offset(y: 4)
            case .pages:
                ZStack {
                    RoundedRectangle(cornerRadius: 2).fill(Color.white).frame(width: 26, height: 34)
                        .offset(x: 5, y: -3)
                        .shadow(color: .black.opacity(0.15), radius: 1)
                    lines
                        .frame(width: 26, height: 34)
                        .background(Color.white, in: RoundedRectangle(cornerRadius: 2))
                        .shadow(color: .black.opacity(0.15), radius: 1)
                        .offset(x: -3, y: 3)
                }
            case .infinite:
                ZStack {
                    RoundedRectangle(cornerRadius: 4)
                        .fill(Color.white)
                        .frame(width: 54, height: 42)
                        .overlay {
                            Canvas { context, size in
                                var path = Path()
                                stride(from: 6.0, to: size.width, by: 8).forEach { x in
                                    stride(from: 6.0, to: size.height, by: 8).forEach { y in
                                        path.addEllipse(in: CGRect(x: x - 0.8, y: y - 0.8, width: 1.6, height: 1.6))
                                    }
                                }
                                context.fill(path, with: .color(.gray.opacity(0.5)))
                            }
                        }
                    Image(systemName: mode.symbol)
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(Color.accentColor)
                }
            }
        }
    }

    private var lines: some View {
        VStack(spacing: 5) {
            ForEach(0..<4, id: \.self) { _ in
                Rectangle().fill(Color.blue.opacity(0.25)).frame(height: 1)
            }
        }
        .padding(.horizontal, 4)
    }
}
