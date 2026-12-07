import SwiftUI
import UIKit

enum TrazoTheme {
    static let accentUIColor = UIColor { trait in
        trait.userInterfaceStyle == .dark
            ? UIColor(red: 0.04, green: 0.52, blue: 1.00, alpha: 1)
            : UIColor(red: 0.00, green: 0.48, blue: 1.00, alpha: 1)
    }

    static var accentColor: Color {
        Color(uiColor: accentUIColor)
    }

    static func backdropColors(for scheme: ColorScheme) -> [Color] {
        scheme == .dark
            ? [Color(red: 0.07, green: 0.07, blue: 0.08), Color(red: 0.05, green: 0.05, blue: 0.06)]
            : [Color(red: 0.98, green: 0.98, blue: 0.99), Color(red: 0.95, green: 0.95, blue: 0.97)]
    }

    static func glassGradientColors(for scheme: ColorScheme) -> [Color] {
        scheme == .dark
            ? [Color(white: 0.16, opacity: 0.80), Color(white: 0.11, opacity: 0.74)]
            : [Color.white.opacity(0.88), Color.white.opacity(0.74)]
    }

    static func borderColors(for scheme: ColorScheme) -> [Color] {
        scheme == .dark
            ? [.white.opacity(0.18), .white.opacity(0.06)]
            : [.black.opacity(0.08), .black.opacity(0.04)]
    }
}

struct TrazoGlassBackdrop: View {
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        LinearGradient(
            colors: TrazoTheme.backdropColors(for: scheme),
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
        .ignoresSafeArea()
        .accessibilityHidden(true)
        .allowsHitTesting(false)
    }
}

enum GlassSurface {
    case floating, control, row
}

private struct TrazoGlassModifier<Outline: InsettableShape>: ViewModifier {
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    let outline: Outline
    let surface: GlassSurface

    func body(content: Content) -> some View {
        if #available(iOS 26.0, *), surface == .floating, !reduceTransparency {
            content.glassEffect(.regular, in: outline)
        } else {
            content
                .background {
                    fallback
                        .accessibilityHidden(true)
                        .allowsHitTesting(false)
                }
        }
    }

    private var fallback: some View {
        ZStack {
            if reduceTransparency {
                outline.fill(Color(uiColor: .secondarySystemBackground))
            } else {
                if surface == .floating {
                    outline.fill(.thinMaterial)
                }
                outline.fill(
                    LinearGradient(
                        colors: TrazoTheme.glassGradientColors(for: scheme),
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
            }

            outline.strokeBorder(
                LinearGradient(
                    colors: TrazoTheme.borderColors(for: scheme),
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                ),
                lineWidth: 1
            )
        }
        .shadow(color: surface == .floating ? .black.opacity(scheme == .dark ? 0.30 : 0.08) : .clear,
                radius: 10, y: 4)
    }
}

extension View {
    func trazoGlass(_ outline: some InsettableShape, surface: GlassSurface = .floating) -> some View {
        modifier(TrazoGlassModifier(outline: outline, surface: surface))
    }

    @ViewBuilder
    func trazoToolbarIcon() -> some View {
        if #available(iOS 26.0, *) {
            self
        } else {
            labelStyle(.iconOnly)
                .frame(minWidth: 33, minHeight: 33)
                .trazoGlass(Circle(), surface: .control)
        }
    }

    @ViewBuilder
    func trazoNavigationBar() -> some View {
        if #available(iOS 26.0, *) {
            self
        } else {
            toolbarBackground(.thinMaterial, for: .navigationBar)
                .toolbarBackground(.visible, for: .navigationBar)
        }
    }

    func trazoLibraryRow() -> some View {
        padding(.horizontal, 12)
            .padding(.vertical, 10)
            .frame(maxWidth: .infinity, alignment: .leading)
            .trazoGlass(RoundedRectangle(cornerRadius: 14), surface: .row)
    }
}
