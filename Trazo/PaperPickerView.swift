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

            // Paper color
            VStack(alignment: .leading, spacing: 6) {
                sectionTitle("Color", detail: paper.title)
                paperColorSwatches
            }

            // Paper texture
            VStack(alignment: .leading, spacing: 6) {
                sectionTitle("Textura", detail: settings.texture.title)
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(PaperTexture.allCases) { texture in
                            let selected = settings.texture == texture
                            Button {
                                var updated = settings
                                updated.texture = texture
                                onUpdateSettings(updated)
                            } label: {
                                VStack(spacing: 4) {
                                    PaperPatternPreview(paper: paper, pattern: .blank, texture: texture, textureStrength: 1)
                                        .frame(width: 58, height: 44)
                                        .overlay {
                                            RoundedRectangle(cornerRadius: 8)
                                                .strokeBorder(selected ? TrazoTheme.accentColor : Color.gray.opacity(0.35), lineWidth: selected ? 2 : 1)
                                        }
                                    Text(texture.title)
                                        .font(.caption2.weight(selected ? .semibold : .regular))
                                        .lineLimit(1)
                                }
                                .frame(width: 66)
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel("Textura \(texture.title)")
                            .accessibilityAddTraits(selected ? .isSelected : [])
                        }
                    }
                    .padding(.vertical, 2)
                }
                if settings.texture != .none {
                    HStack(spacing: 8) {
                        Text("Intensidad de textura")
                        Slider(
                            value: Binding(
                                get: { settings.textureStrength },
                                set: { val in
                                    var updated = settings
                                    updated.textureStrength = val
                                    onUpdateSettings(updated)
                                }
                            ),
                            in: 0.2...1.0
                        )
                        .controlSize(.small)
                        Text("\(Int(settings.textureStrength * 100))%")
                            .monospacedDigit()
                            .foregroundStyle(.secondary)
                            .frame(width: 36, alignment: .trailing)
                    }
                    .font(.caption2.weight(.medium))
                }
            }

            sectionTitle("Plantilla", detail: settings.pattern.title)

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
                                PaperPatternPreview(paper: paper, pattern: pattern, texture: settings.texture,
                                                    textureStrength: settings.textureStrength)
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

    private func sectionTitle(_ title: String, detail: String) -> some View {
        HStack(spacing: 6) {
            Text(title)
                .font(.caption.weight(.semibold))
            Text(detail)
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }

    /// Plain circles in two rows of seven, so every paper fits in the popover.
    private var paperColorSwatches: some View {
        LazyVGrid(columns: Array(repeating: GridItem(.fixed(30), spacing: 8), count: 7),
                  alignment: .leading, spacing: 8) {
            ForEach(Paper.allCases) { item in
                let selected = item == paper
                Button {
                    onSelectPaper(item)
                } label: {
                    Circle()
                        .fill(Color(uiColor: item.color))
                        .frame(width: 26, height: 26)
                        .overlay {
                            Circle().strokeBorder(Color.gray.opacity(0.45), lineWidth: 1)
                        }
                        .padding(2)
                        .overlay {
                            Circle().strokeBorder(selected ? TrazoTheme.accentColor : .clear, lineWidth: 2)
                        }
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Papel \(item.title)")
                .accessibilityAddTraits(selected ? .isSelected : [])
            }
        }
    }
}
