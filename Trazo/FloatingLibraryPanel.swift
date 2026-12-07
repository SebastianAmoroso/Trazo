import SwiftUI

struct FloatingLibraryPanel<Content: View>: View {
    let canCreate: Bool
    let onCreate: () -> Void
    let onClose: () -> Void
    @ViewBuilder let content: () -> Content

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Image(systemName: "books.vertical.fill")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(Color.accentColor)
                    .frame(width: 34, height: 34)
                    .background(Color.accentColor.opacity(0.13), in: RoundedRectangle(cornerRadius: 9))
                    .accessibilityHidden(true)

                Text("Cuadernos")
                    .font(.headline)
                    .accessibilityAddTraits(.isHeader)

                Spacer(minLength: 2)

                Button(action: onCreate) {
                    Label("Nuevo cuaderno", systemImage: "plus")
                        .labelStyle(.iconOnly)
                        .font(.system(size: 17, weight: .semibold))
                        .frame(width: 44, height: 44)
                        .background {
                            Circle()
                                .fill(Color.accentColor.opacity(0.14))
                                .frame(width: 34, height: 34)
                        }
                }
                .buttonStyle(.plain)
                .foregroundStyle(Color.accentColor)
                .disabled(!canCreate)

                Button(action: onClose) {
                    Label("Cerrar biblioteca", systemImage: "xmark")
                        .labelStyle(.iconOnly)
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(.secondary)
                        .frame(width: 36, height: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
            Divider()
            content()
        }
        .padding(12)
        .frame(minWidth: 260, idealWidth: 300, maxWidth: 320)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Biblioteca de cuadernos")
    }
}
