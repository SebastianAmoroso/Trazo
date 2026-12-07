import SwiftUI

struct PaperGuidePicker: View {
    let pattern: PaperPattern
    let select: (PaperPattern) -> Void

    private var patterns: [PaperPattern] {
        let options: [PaperPattern] = [.blank, .ruled, .grid]
        return options.contains(pattern) ? options : options + [pattern]
    }

    var body: some View {
        VStack(spacing: 2) {
            ForEach(patterns) { item in
                Button {
                    select(item)
                } label: {
                    HStack(spacing: 10) {
                        Image(systemName: item.symbol)
                            .frame(width: 20)
                            .foregroundStyle(.secondary)
                        Text(item.title)
                        Spacer(minLength: 10)
                        if item == pattern {
                            Image(systemName: "checkmark")
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(TrazoTheme.accentColor)
                        }
                    }
                    .padding(.horizontal, 8)
                    .frame(minHeight: 44)
                    .background(item == pattern ? TrazoTheme.accentColor.opacity(0.13) : .clear,
                                in: RoundedRectangle(cornerRadius: 7))
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(item == pattern ? .isSelected : [])
            }
        }
        .padding(8)
        .frame(width: 194)
        .background { TrazoGlassBackdrop() }
    }
}
