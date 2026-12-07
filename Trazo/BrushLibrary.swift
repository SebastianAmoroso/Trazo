import SwiftUI
import PencilKit

struct BrushLibrary: View {
    @ObservedObject var controls: CanvasControls
    let paper: Paper
    let selectBrush: (BrushPreset) -> Void

    @State private var family: BrushPreset.Family
    @Environment(\.horizontalSizeClass) private var sizeClass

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

    private var isCompact: Bool {
        sizeClass == .compact
    }

    var body: some View {
        Group {
            if isCompact {
                compactLayout
            } else {
                procreateSplitLayout
            }
        }
        .background { TrazoGlassBackdrop() }
    }

    // MARK: - Procreate-style Two-Column Layout (iPad / Regular)

    private var procreateSplitLayout: some View {
        HStack(spacing: 0) {
            // Left Sidebar: Brush Sets
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 6) {
                    Image(systemName: "paintbrush.pointed.fill")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(TrazoTheme.accentColor)
                    Text("Pinceles")
                        .font(.subheadline.weight(.semibold))
                }
                .padding(.horizontal, 10)
                .padding(.top, 4)
                .padding(.bottom, 6)

                ForEach(availableFamilies, id: \.self) { category in
                    categorySidebarRow(category)
                }

                Spacer(minLength: 0)
            }
            .padding(10)
            .frame(width: 148)
            .background(Color.primary.opacity(0.03))
            .accessibilityLabel("Categorías de pinceles")

            Rectangle()
                .fill(Color.primary.opacity(0.08))
                .frame(width: 1)

            // Right Pane: Brush Cards with Expressive Stroke Previews
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Text(family.rawValue)
                        .font(.subheadline.weight(.semibold))
                    Spacer()
                    Text("\(controls.brush.name) · \(controls.width.formatted(.number.precision(.fractionLength(1)))) pt")
                        .font(.caption2.monospacedDigit())
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                .padding(.horizontal, 4)

                ScrollView {
                    LazyVStack(spacing: 10) {
                        ForEach(choices) { brush in
                            brushCard(brush)
                        }
                    }
                    .padding(.vertical, 2)
                }
                .id(family)
            }
            .padding(12)
            .frame(width: 340)
        }
        .frame(height: 410)
    }

    private func categorySidebarRow(_ category: BrushPreset.Family) -> some View {
        let isSelected = family == category
        return Button {
            withAnimation(.easeInOut(duration: 0.16)) {
                family = category
            }
        } label: {
            HStack(spacing: 8) {
                Image(systemName: categorySymbol(for: category))
                    .font(.caption.weight(.semibold))
                    .frame(width: 18)
                Text(category.rawValue)
                    .font(.subheadline.weight(isSelected ? .semibold : .medium))
                    .lineLimit(1)
                Spacer(minLength: 0)
            }
            .foregroundStyle(isSelected ? TrazoTheme.accentColor : .primary)
            .padding(.horizontal, 10)
            .padding(.vertical, 9)
            .background {
                RoundedRectangle(cornerRadius: 10)
                    .fill(isSelected ? TrazoTheme.accentColor.opacity(0.15) : .clear)
            }
            .overlay(alignment: .leading) {
                if isSelected {
                    Capsule()
                        .fill(TrazoTheme.accentColor)
                        .frame(width: 3, height: 18)
                        .padding(.leading, 2)
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    // MARK: - Compact Layout (iPhone)

    private var compactLayout: some View {
        VStack(alignment: .leading, spacing: 12) {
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
                        }
                        .buttonStyle(.plain)
                        .accessibilityAddTraits(isSelected ? .isSelected : [])
                    }
                }
            }
            .accessibilityLabel("Categorías de pinceles")

            ScrollView {
                LazyVStack(spacing: 10) {
                    ForEach(choices) { brush in
                        brushCard(brush)
                    }
                }
                .padding(.vertical, 2)
            }
            .id(family)
            .frame(height: CGFloat(min(choices.count, 4)) * 92)
        }
        .padding(14)
        .frame(minWidth: 300, idealWidth: 340, maxWidth: 360)
    }

    private func categorySymbol(for family: BrushPreset.Family) -> String {
        switch family {
        case .ink: "pencil.tip"
        case .graphite: "pencil"
        case .marker: "highlighter"
        case .specialty: "paintbrush.pointed"
        }
    }

    // MARK: - Procreate-style Brush Card

    private func brushCard(_ brush: BrushPreset) -> some View {
        let selected = controls.brush == brush && controls.mode == .ink
        let width = selected ? controls.width : brush.width
        let opacity = selected ? controls.opacity : brush.opacity

        return Button {
            selectBrush(brush)
        } label: {
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 6) {
                    Text(brush.name)
                        .font(.subheadline.weight(selected ? .semibold : .medium))
                        .foregroundStyle(.primary)
                        .lineLimit(1)

                    Spacer(minLength: 4)

                    Text("\(width.formatted(.number.precision(.fractionLength(1)))) pt · \(Int(opacity * 100))%")
                        .font(.caption2.monospacedDigit())
                        .foregroundStyle(.secondary)

                    if selected {
                        Image(systemName: "checkmark.circle.fill")
                            .font(.system(size: 16))
                            .foregroundStyle(TrazoTheme.accentColor)
                    }
                }

                BrushStrokePreview(
                    brush: brush,
                    paper: paper,
                    inkColor: controls.inkColor,
                    width: width,
                    opacity: opacity
                )
                .frame(height: 48)
                .clipShape(RoundedRectangle(cornerRadius: 10))
                .overlay {
                    RoundedRectangle(cornerRadius: 10)
                        .strokeBorder(Color.primary.opacity(0.10), lineWidth: 1)
                }
                .accessibilityHidden(true)
            }
            .padding(10)
            .background(
                selected ? TrazoTheme.accentColor.opacity(0.14) : Color.primary.opacity(0.04),
                in: RoundedRectangle(cornerRadius: 14)
            )
            .overlay {
                RoundedRectangle(cornerRadius: 14)
                    .strokeBorder(selected ? TrazoTheme.accentColor : Color.primary.opacity(0.06), lineWidth: selected ? 1.5 : 1)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

// MARK: - Real PencilKit Stroke Preview

private struct BrushStrokePreview: View {
    let brush: BrushPreset
    let paper: Paper
    let inkColor: UIColor
    let width: Double
    let opacity: Double

    @Environment(\.displayScale) private var displayScale

    var body: some View {
        GeometryReader { geo in
            let size = geo.size
            let image = BrushPreviewRenderer.shared.preview(
                brush: brush,
                inkColor: inkColor,
                width: width,
                opacity: opacity,
                size: size,
                scale: displayScale
            )
            ZStack {
                Color(uiColor: paper.color)
                if let image, let bitmap = image.cgImage {
                    Image(decorative: bitmap, scale: image.scale)
                        .resizable()
                        .scaledToFill()
                }
            }
        }
    }
}

private final class BrushPreviewRenderer {
    static let shared = BrushPreviewRenderer()
    private let cache = NSCache<NSString, UIImage>()

    private init() {
        cache.countLimit = 120
    }

    func preview(
        brush: BrushPreset,
        inkColor: UIColor,
        width: Double,
        opacity: Double,
        size: CGSize,
        scale: CGFloat
    ) -> UIImage? {
        guard size.width > 20, size.height > 10 else { return nil }

        let roundedW = Int(size.width.rounded())
        let roundedH = Int(size.height.rounded())
        let colorKey = inkColor.cgColor.components?.map { String(format: "%.2f", $0) }.joined(separator: ",") ?? "0"
        let key = "\(brush.rawValue)|\(colorKey)|\(String(format: "%.1f", width))|\(String(format: "%.2f", opacity))|\(roundedW)x\(roundedH)|\(scale)" as NSString

        if let cached = cache.object(forKey: key) {
            return cached
        }

        let ink = PKInk(brush.ink, color: inkColor.withAlphaComponent(opacity))
        let visualWidth = max(2.2, min(20.0, sqrt(width) * 2.5))

        // Build a smooth Procreate-style S-curve with natural pressure taper & calligraphic angle
        let steps = 40
        let padX: CGFloat = 18
        let usableW = size.width - padX * 2
        let midY = size.height * 0.5
        let amp = size.height * 0.30

        var points: [PKStrokePoint] = []
        points.reserveCapacity(steps + 1)

        for i in 0...steps {
            let t = CGFloat(i) / CGFloat(steps)
            let x = padX + usableW * t
            // Smooth S-curve wave
            let y = midY - sin(t * .pi * 2.0) * amp * sin(t * .pi)
            // Pressure bell curve: thin entry -> full body -> tapered exit
            let taper = 0.28 + 0.72 * sin(t * .pi)
            let pointWidth = visualWidth * taper
            let point = PKStrokePoint(
                location: CGPoint(x: x, y: y),
                timeOffset: TimeInterval(t * 0.45),
                size: CGSize(width: pointWidth, height: pointWidth),
                opacity: 1.0,
                force: 0.35 + 0.65 * sin(t * .pi),
                azimuth: .pi * 0.25,
                altitude: .pi * 0.35
            )
            points.append(point)
        }

        let path = PKStrokePath(controlPoints: points, creationDate: Date())
        let stroke = PKStroke(ink: ink, path: path)
        let drawing = PKDrawing(strokes: [stroke])
        let rendered = drawing.image(from: CGRect(origin: .zero, size: size), scale: scale)

        cache.setObject(rendered, forKey: key)
        return rendered
    }
}

extension View {
    @ViewBuilder
    func trazoAnchoredPopover() -> some View {
        if #available(iOS 16.4, *) {
            presentationCompactAdaptation(.popover)
                .presentationBackground {
                    ZStack {
                        Rectangle().fill(.ultraThinMaterial)
                        LinearGradient(
                            colors: [Color.white.opacity(0.18), Color(red: 0.50, green: 0.70, blue: 0.85).opacity(0.10)],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    }
                }
        } else {
            self
        }
    }
}
