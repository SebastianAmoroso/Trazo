import SwiftUI

struct PaperPickerView: View {
    let paper: Paper
    let settings: PaperSettings
    @Binding var drawWithFinger: Bool
    let onSelectPaper: (Paper) -> Void
    let onUpdateSettings: (PaperSettings) -> Void
    let onClose: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Papel y plantilla")
                    .font(.subheadline.weight(.semibold))
                Spacer()
                #if !targetEnvironment(macCatalyst)
                Toggle(isOn: $drawWithFinger) {
                    if TrazoDevice.isPhone {
                        Label("Dedo", systemImage: drawWithFinger ? "hand.draw.fill" : "hand.draw")
                            .font(.caption)
                    } else {
                        Label("Dibujar con el dedo", systemImage: drawWithFinger ? "hand.draw.fill" : "hand.draw")
                            .font(.caption)
                    }
                }
                .toggleStyle(.button)
                .controlSize(.small)
                .accessibilityLabel("Dibujar con el dedo")
                #endif
                Button(action: onClose) {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundStyle(.secondary)
                        .font(.title3)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Cerrar papel y plantilla")
            }

            // Paper Color Swatches
            if TrazoDevice.isPhone {
                HStack(spacing: 8) {
                    Text("Color")
                        .font(.caption.weight(.medium))
                        .foregroundStyle(.secondary)
                    ScrollView(.horizontal, showsIndicators: false) {
                        paperColorSwatches
                    }
                }
            } else {
                HStack(spacing: 10) {
                    Text("Color")
                        .font(.caption.weight(.medium))
                        .foregroundStyle(.secondary)
                    paperColorSwatches
                }
            }

            // Pattern Gallery (Renglones, Cuadrículas, Puntos, etc.)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(PaperPattern.allCases) { pattern in
                        let selected = settings.pattern == pattern
                        Button {
                            var updated = settings
                            updated.pattern = pattern
                            onUpdateSettings(updated)
                        } label: {
                            VStack(spacing: 4) {
                                PaperPatternPreview(paper: paper, pattern: pattern)
                                    .frame(width: 68, height: 52)
                                    .overlay {
                                        RoundedRectangle(cornerRadius: 8)
                                            .strokeBorder(selected ? TrazoTheme.accentColor : Color.gray.opacity(0.35), lineWidth: selected ? 2 : 1)
                                    }
                                Text(pattern.title)
                                    .font(.caption2.weight(selected ? .semibold : .regular))
                                    .lineLimit(1)
                            }
                            .frame(width: 76)
                        }
                        .buttonStyle(.plain)
                        .accessibilityAddTraits(selected ? .isSelected : [])
                    }
                }
                .padding(.vertical, 2)
            }

            // Spacing & Opacity controls when a pattern is active
            if settings.pattern != .blank {
                HStack(spacing: 16) {
                    VStack(alignment: .leading, spacing: 2) {
                        HStack {
                            Text("Espaciado")
                            Spacer()
                            Text("\(Int(settings.spacingScale * 100))%")
                                .monospacedDigit()
                                .foregroundStyle(.secondary)
                        }
                        .font(.caption2.weight(.medium))
                        Slider(
                            value: Binding(
                                get: { settings.spacingScale },
                                set: { val in
                                    var updated = settings
                                    updated.spacingScale = val
                                    onUpdateSettings(updated)
                                }
                            ),
                            in: 0.65...1.6
                        )
                        .controlSize(.small)
                    }

                    VStack(alignment: .leading, spacing: 2) {
                        HStack {
                            Text("Intensidad")
                            Spacer()
                            Text("\(Int(settings.lineOpacity * 100))%")
                                .monospacedDigit()
                                .foregroundStyle(.secondary)
                        }
                        .font(.caption2.weight(.medium))
                        Slider(
                            value: Binding(
                                get: { settings.lineOpacity },
                                set: { val in
                                    var updated = settings
                                    updated.lineOpacity = val
                                    onUpdateSettings(updated)
                                }
                            ),
                            in: 0.2...1.0
                        )
                        .controlSize(.small)
                    }
                }
            }
        }
        .padding(14)
        .frame(
            minWidth: 280,
            idealWidth: TrazoDevice.isPhone ? 320 : 340,
            maxWidth: TrazoDevice.isPhone ? 340 : 360
        )
    }

    private var paperColorSwatches: some View {
        HStack(spacing: TrazoDevice.isPhone ? 6 : 10) {
            ForEach(Paper.allCases) { item in
                let selected = item == paper
                Button {
                    onSelectPaper(item)
                } label: {
                    HStack(spacing: 5) {
                        Circle()
                            .fill(Color(uiColor: item.color))
                            .frame(width: 18, height: 18)
                            .overlay {
                                Circle().strokeBorder(selected ? TrazoTheme.accentColor : .gray.opacity(0.6), lineWidth: selected ? 2 : 1)
                            }
                        Text(item.title)
                            .font(.caption.weight(selected ? .semibold : .regular))
                            .lineLimit(1)
                    }
                    .padding(.horizontal, 8)
                    .padding(.vertical, 5)
                    .background(selected ? TrazoTheme.accentColor.opacity(0.14) : .clear, in: Capsule())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(selected ? .isSelected : [])
            }
        }
    }
}
