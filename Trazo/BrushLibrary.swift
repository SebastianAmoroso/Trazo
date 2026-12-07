import SwiftUI

struct BrushLibrary: View {
    @ObservedObject var controls: CanvasControls
    let paper: Paper
    let selectBrush: (BrushPreset) -> Void

    @State private var family: BrushPreset.Family

    init(controls: CanvasControls, paper: Paper, selectBrush: @escaping (BrushPreset) -> Void) {
        self.controls = controls
        self.paper = paper
        self.selectBrush = selectBrush
        _family = State(initialValue: controls.brush.family)
    }

    private var availableFamilies: [BrushPreset.Family] {
        let families = Set(BrushPreset.available.map(\.family))
        return BrushPreset.Family.allCases.filter(families.contains)
    }

    private var choices: [BrushPreset] {
        BrushPreset.available.filter { $0.family == family }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            // Header
            HStack(spacing: 8) {
                Image(systemName: "paintbrush.pointed.fill")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(TrazoTheme.accentColor)
                    .frame(width: 30, height: 30)
                    .background(TrazoTheme.accentColor.opacity(0.14), in: RoundedRectangle(cornerRadius: 8))

                VStack(alignment: .leading, spacing: 1) {
                    Text("Biblioteca de pinceles")
                        .font(.subheadline.weight(.semibold))
                    Text("\(controls.brush.name) · \(controls.width.formatted(.number.precision(.fractionLength(1)))) pt")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }

                Spacer()
            }

            // Category Pills
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    ForEach(availableFamilies, id: \.self) { category in
                        let isSelected = family == category
                        Button {
                            withAnimation(.easeInOut(duration: 0.16)) {
                                family = category
                            }
                        } label: {
                            HStack(spacing: 5) {
                                Image(systemName: categorySymbol(for: category))
                                    .font(.caption2.weight(.semibold))
                                Text(category.rawValue)
                                    .font(.caption.weight(isSelected ? .semibold : .medium))
                            }
                            .foregroundStyle(isSelected ? TrazoTheme.accentColor : .primary)
                            .padding(.horizontal, 11)
                            .padding(.vertical, 7)
                            .background {
                                Capsule()
                                    .fill(isSelected ? TrazoTheme.accentColor.opacity(0.16) : Color.primary.opacity(0.06))
                            }
                            .overlay {
                                Capsule()
                                    .strokeBorder(isSelected ? TrazoTheme.accentColor.opacity(0.5) : .clear, lineWidth: 1)
                            }
                        }
                        .buttonStyle(.plain)
                        .accessibilityAddTraits(isSelected ? .isSelected : [])
                    }
                }
            }
            .accessibilityLabel("Categorías de pinceles")

            // Brush Cards with Curved Stroke Previews
            ScrollView {
                LazyVStack(spacing: 8) {
                    ForEach(choices) { brush in
                        brushCard(brush)
                    }
                }
                .padding(.vertical, 2)
            }
            .id(family)
            .frame(height: CGFloat(min(choices.count, 5)) * 66)
        }
        .padding(14)
        .frame(minWidth: 300, idealWidth: 350, maxWidth: 380)
    }

    private func categorySymbol(for family: BrushPreset.Family) -> String {
        switch family {
        case .ink: "pencil.tip"
        case .graphite: "pencil"
        case .marker: "highlighter"
        case .specialty: "paintbrush.pointed"
        }
    }

    private func brushCard(_ brush: BrushPreset) -> some View {
        let selected = controls.brush == brush && controls.mode == .ink
        let width = selected ? controls.width : brush.width
        let opacity = selected ? controls.opacity : brush.opacity

        return Button {
            selectBrush(brush)
        } label: {
            HStack(spacing: 12) {
                // Live curved stroke preview
                BrushStrokePreview(
                    paper: paper,
                    inkColor: controls.inkColor,
                    width: width,
                    opacity: opacity,
                    family: brush.family
                )
                .frame(width: 112, height: 40)
                .clipShape(RoundedRectangle(cornerRadius: 8))
                .overlay {
                    RoundedRectangle(cornerRadius: 8)
                        .strokeBorder(Color.primary.opacity(0.12), lineWidth: 1)
                }
                .accessibilityHidden(true)

                VStack(alignment: .leading, spacing: 3) {
                    Text(brush.name)
                        .font(.subheadline.weight(selected ? .semibold : .medium))
                        .foregroundStyle(.primary)
                        .lineLimit(1)

                    HStack(spacing: 6) {
                        Text("\(width.formatted(.number.precision(.fractionLength(1)))) pt")
                        Text("·")
                        Text("\(Int(opacity * 100))%")
                    }
                    .font(.caption2.monospacedDigit())
                    .foregroundStyle(.secondary)
                }

                Spacer(minLength: 4)

                if selected {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.system(size: 18))
                        .foregroundStyle(TrazoTheme.accentColor)
                }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 8)
            .background(
                selected ? TrazoTheme.accentColor.opacity(0.12) : Color.primary.opacity(0.04),
                in: RoundedRectangle(cornerRadius: 12)
            )
            .overlay {
                RoundedRectangle(cornerRadius: 12)
                    .strokeBorder(selected ? TrazoTheme.accentColor : .clear, lineWidth: 1.5)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

private struct BrushStrokePreview: View {
    let paper: Paper
    let inkColor: UIColor
    let width: Double
    let opacity: Double
    let family: BrushPreset.Family

    var body: some View {
        Canvas { context, size in
            context.fill(Path(CGRect(origin: .zero, size: size)), with: .color(Color(uiColor: paper.color)))

            var path = Path()
            let midY = size.height * 0.52
            let amp = size.height * 0.24
            path.move(to: CGPoint(x: 10, y: midY + amp * 0.5))
            path.addCurve(
                to: CGPoint(x: size.width - 10, y: midY - amp * 0.4),
                control1: CGPoint(x: size.width * 0.36, y: midY - amp * 1.4),
                control2: CGPoint(x: size.width * 0.64, y: midY + amp * 1.4)
            )

            let strokeWidth = max(1.4, min(16, sqrt(width) * 1.9))
            let style = StrokeStyle(
                lineWidth: strokeWidth,
                lineCap: family == .marker ? .butt : .round,
                lineJoin: .round
            )
            context.stroke(
                path,
                with: .color(Color(uiColor: inkColor).opacity(opacity)),
                style: style
            )
        }
    }
}

extension View {
    @ViewBuilder
    func trazoAnchoredPopover() -> some View {
        if #available(iOS 16.4, *) {
            presentationCompactAdaptation(.popover)
        } else {
            self
        }
    }
}
