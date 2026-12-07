import SwiftUI

struct ColorPalettePopover: View {
    @ObservedObject var controls: CanvasControls
    let onClose: () -> Void

    private let curatedPalette: [[UIColor]] = [
        [
            UIColor(white: 0.08, alpha: 1),
            UIColor(white: 0.30, alpha: 1),
            UIColor(white: 0.52, alpha: 1),
            UIColor(white: 0.74, alpha: 1),
            UIColor(white: 0.90, alpha: 1),
            .white
        ],
        [
            UIColor(red: 0.00, green: 0.48, blue: 1.00, alpha: 1),
            UIColor(red: 0.19, green: 0.69, blue: 0.78, alpha: 1),
            UIColor(red: 0.20, green: 0.78, blue: 0.35, alpha: 1),
            UIColor(red: 0.35, green: 0.34, blue: 0.84, alpha: 1),
            UIColor(red: 0.69, green: 0.32, blue: 0.87, alpha: 1),
            UIColor(red: 1.00, green: 0.18, blue: 0.33, alpha: 1)
        ],
        [
            UIColor(red: 1.00, green: 0.23, blue: 0.19, alpha: 1),
            UIColor(red: 1.00, green: 0.58, blue: 0.00, alpha: 1),
            UIColor(red: 1.00, green: 0.80, blue: 0.00, alpha: 1),
            UIColor(red: 0.64, green: 0.52, blue: 0.37, alpha: 1),
            UIColor(red: 0.07, green: 0.26, blue: 0.45, alpha: 1),
            UIColor(red: 0.11, green: 0.39, blue: 0.27, alpha: 1)
        ]
    ]

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Colores")
                    .font(.subheadline.weight(.semibold))
                Spacer()
                ColorPicker("Selector libre", selection: Binding(
                    get: { Color(uiColor: controls.inkColor) },
                    set: { controls.selectColor(UIColor($0)) }
                ), supportsOpacity: false)
                .labelsHidden()
                Button(action: onClose) {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundStyle(.secondary)
                        .font(.title3)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Cerrar paleta de colores")
            }

            VStack(alignment: .leading, spacing: 6) {
                Text("Recientes")
                    .font(.caption.weight(.medium))
                    .foregroundStyle(.secondary)
                HStack(spacing: 8) {
                    ForEach(Array(controls.recentColors.prefix(6).enumerated()), id: \.offset) { idx, color in
                        swatchButton(color, label: "Color reciente \(idx + 1)")
                    }
                }
            }

            Divider()

            VStack(alignment: .leading, spacing: 8) {
                Text("Paleta")
                    .font(.caption.weight(.medium))
                    .foregroundStyle(.secondary)
                ForEach(Array(curatedPalette.enumerated()), id: \.offset) { _, row in
                    HStack(spacing: 8) {
                        ForEach(Array(row.enumerated()), id: \.offset) { _, color in
                            swatchButton(color, label: "Color de paleta")
                        }
                    }
                }
            }
        }
        .padding(14)
        .frame(minWidth: 250, idealWidth: 270, maxWidth: 290)
    }

    private func swatchButton(_ color: UIColor, label: String) -> some View {
        let selected = controls.inkColor.isEqual(color) && controls.mode == .ink
        return Button {
            controls.selectColor(color)
        } label: {
            Circle()
                .fill(Color(uiColor: color))
                .frame(width: 28, height: 28)
                .overlay {
                    Circle().strokeBorder(Color.primary.opacity(0.18), lineWidth: 1)
                }
                .padding(3)
                .overlay {
                    if selected {
                        Circle().strokeBorder(TrazoTheme.accentColor, lineWidth: 2)
                    }
                }
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}
