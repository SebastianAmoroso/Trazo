import SwiftUI
import UIKit

enum TrazoDevice {
    static var isPhone: Bool {
        UIDevice.current.userInterfaceIdiom == .phone
    }
}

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
        content
            .background {
                frostedGlass
                    .accessibilityHidden(true)
                    .allowsHitTesting(false)
            }
    }

    private var frostedGlass: some View {
        ZStack {
            if reduceTransparency {
                outline.fill(Color(uiColor: .secondarySystemBackground))
            } else {
                outline
                    .fill(.ultraThinMaterial)

                outline.fill(
                    LinearGradient(
                        colors: scheme == .dark
                            ? [Color.white.opacity(0.14), Color(red: 0.50, green: 0.70, blue: 0.85).opacity(0.08)]
                            : [Color.white.opacity(0.45), Color.white.opacity(0.12)],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
            }

            outline.strokeBorder(
                LinearGradient(
                    colors: scheme == .dark
                        ? [.white.opacity(0.38), .white.opacity(0.08)]
                        : [.white.opacity(0.85), .black.opacity(0.08)],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                ),
                lineWidth: 0.9
            )
        }
        .shadow(
            color: surface == .floating ? .black.opacity(scheme == .dark ? 0.30 : 0.09) : .clear,
            radius: 14,
            y: 6
        )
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
