import SwiftUI

/// Floating size/opacity HUD that the user can drag anywhere over the canvas
/// (by its grip) and collapse into a small button. Position and collapsed
/// state are remembered between launches.
struct MovableBrushAdjustments: View {
    @ObservedObject var controls: CanvasControls

    @AppStorage("brushHUD.offsetX") private var storedX = 0.0
    @AppStorage("brushHUD.offsetY") private var storedY = 0.0
    @AppStorage("brushHUD.collapsed") private var collapsed = false

    @GestureState private var dragTranslation: CGSize = .zero
    @State private var hudSize = CGSize(width: 50, height: 260)

    private let edgeInset: CGFloat = 10

    var body: some View {
        GeometryReader { geo in
            let container = geo.size
            let defaultCenter = CGPoint(x: container.width - edgeInset - hudSize.width / 2,
                                        y: container.height / 2)
            let center = clampedCenter(
                CGPoint(x: defaultCenter.x + storedX + dragTranslation.width,
                        y: defaultCenter.y + storedY + dragTranslation.height),
                in: container
            )

            content(container: container, defaultCenter: defaultCenter)
                .background {
                    GeometryReader { proxy in
                        Color.clear
                            .onAppear { hudSize = proxy.size }
                            .onChange(of: proxy.size) { hudSize = $0 }
                    }
                }
                .position(center)
                .animation(.spring(response: 0.3, dampingFraction: 0.85), value: collapsed)
        }
    }

    @ViewBuilder
    private func content(container: CGSize, defaultCenter: CGPoint) -> some View {
        if collapsed {
            Image(systemName: "slider.vertical.3")
                .font(.system(size: 15, weight: .semibold))
                .frame(width: 42, height: 42)
                .contentShape(Circle())
                .trazoGlass(Circle())
                .onTapGesture { collapsed = false }
                .gesture(moveGesture(container: container, defaultCenter: defaultCenter, minimumDistance: 6))
                .accessibilityElement()
                .accessibilityLabel("Mostrar grosor y opacidad")
                .accessibilityAddTraits(.isButton)
                .accessibilityAction { collapsed = false }
                .transition(.scale.combined(with: .opacity))
        } else {
            BrushAdjustments(
                controls: controls,
                grip: AnyView(
                    Image(systemName: "line.3.horizontal")
                        .font(.system(size: 12, weight: .bold))
                        .foregroundStyle(.secondary)
                        .frame(width: 40, height: 22)
                        .contentShape(Rectangle())
                        .gesture(moveGesture(container: container, defaultCenter: defaultCenter, minimumDistance: 0))
                        .accessibilityLabel("Mover ajustes del pincel")
                ),
                onCollapse: { collapsed = true }
            )
            .transition(.scale.combined(with: .opacity))
        }
    }

    private func moveGesture(container: CGSize, defaultCenter: CGPoint, minimumDistance: CGFloat) -> some Gesture {
        DragGesture(minimumDistance: minimumDistance, coordinateSpace: .global)
            .updating($dragTranslation) { value, state, _ in
                state = value.translation
            }
            .onEnded { value in
                let proposed = CGPoint(x: defaultCenter.x + storedX + value.translation.width,
                                       y: defaultCenter.y + storedY + value.translation.height)
                let final = clampedCenter(proposed, in: container)
                storedX = final.x - defaultCenter.x
                storedY = final.y - defaultCenter.y
            }
    }

    private func clampedCenter(_ point: CGPoint, in container: CGSize) -> CGPoint {
        let halfW = hudSize.width / 2 + 6
        let halfH = hudSize.height / 2 + 6
        let x = min(max(point.x, halfW), max(halfW, container.width - halfW))
        let y = min(max(point.y, halfH), max(halfH, container.height - halfH))
        return CGPoint(x: x, y: y)
    }
}

struct BrushAdjustments: View {
    @ObservedObject var controls: CanvasControls
    var grip: AnyView? = nil
    var onCollapse: (() -> Void)? = nil
    @Environment(\.verticalSizeClass) private var verticalSizeClass

    private var trackHeight: CGFloat {
        if TrazoDevice.isPhone {
            return verticalSizeClass == .compact ? 60 : 84
        }
        return verticalSizeClass == .compact ? 74 : 108
    }

    var body: some View {
        VStack(spacing: 12) {
            if let grip {
                grip
                    .padding(.bottom, -6)
            }

            VerticalHUDControl(
                title: "Grosor",
                icon: "circle.fill",
                iconScale: min(1.3, max(0.55, sqrt(controls.width) * 0.28)),
                value: brushValue(\CanvasControls.width),
                range: controls.widthRange,
                reading: controls.width.formatted(.number.precision(.fractionLength(1))) + " pt",
                trackHeight: trackHeight
            )

            Divider()
                .frame(width: 24)
                .opacity(0.6)

            VerticalHUDControl(
                title: "Opacidad",
                icon: "drop.fill",
                iconScale: 1.0,
                value: brushValue(\CanvasControls.opacity),
                range: 0.05...1.0,
                reading: controls.opacity.formatted(.percent.precision(.fractionLength(0))),
                trackHeight: trackHeight
            )

            if let onCollapse {
                Button(action: onCollapse) {
                    Image(systemName: "chevron.down")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(.secondary)
                        .frame(width: 34, height: 22)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .padding(.top, -6)
                .accessibilityLabel("Ocultar grosor y opacidad")
            }
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 12)
        .trazoGlass(Capsule())
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Ajustes del pincel")
    }

    private func brushValue(_ property: ReferenceWritableKeyPath<CanvasControls, Double>) -> Binding<Double> {
        Binding(
            get: { controls[keyPath: property] },
            set: { value in
                controls.useTrazoBrush()
                controls[keyPath: property] = value
            }
        )
    }
}

private struct VerticalHUDControl: View {
    let title: String
    let icon: String
    let iconScale: CGFloat
    @Binding var value: Double
    let range: ClosedRange<Double>
    let reading: String
    let trackHeight: CGFloat

    @State private var isDragging = false

    private var progress: CGFloat {
        let span = max(0.0001, range.upperBound - range.lowerBound)
        return CGFloat(min(1, max(0, (value - range.lowerBound) / span)))
    }

    var body: some View {
        VStack(spacing: 6) {
            Image(systemName: icon)
                .font(.system(size: 11, weight: .semibold))
                .scaleEffect(iconScale)
                .foregroundStyle(isDragging ? TrazoTheme.accentColor : .primary)
                .frame(width: 22, height: 18)
                .accessibilityHidden(true)

            GeometryReader { geo in
                let height = geo.size.height
                let knobSize: CGFloat = isDragging ? 18 : 15
                let usableHeight = max(1, height - knobSize)
                let fillHeight = knobSize / 2 + progress * usableHeight
                let knobY = height - fillHeight

                ZStack(alignment: .bottom) {
                    Capsule()
                        .fill(Color.primary.opacity(0.14))
                        .frame(width: 6)

                    Capsule()
                        .fill(TrazoTheme.accentColor)
                        .frame(width: 6, height: fillHeight)

                    Circle()
                        .fill(.white)
                        .frame(width: knobSize, height: knobSize)
                        .shadow(color: .black.opacity(0.24), radius: 3, y: 1)
                        .overlay {
                            Circle()
                                .strokeBorder(TrazoTheme.accentColor.opacity(0.35), lineWidth: 1)
                        }
                        .position(x: geo.size.width / 2, y: knobY)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .contentShape(Rectangle())
                .gesture(
                    DragGesture(minimumDistance: 0)
                        .onChanged { drag in
                            isDragging = true
                            let clampedY = min(max(0, drag.location.y - knobSize / 2), usableHeight)
                            let fraction = 1.0 - Double(clampedY / usableHeight)
                            value = range.lowerBound + fraction * (range.upperBound - range.lowerBound)
                        }
                        .onEnded { _ in
                            isDragging = false
                        }
                )
            }
            .frame(width: 34, height: trackHeight)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(title)
            .accessibilityValue(reading)
            .accessibilityAdjustableAction { direction in
                let step = (range.upperBound - range.lowerBound) * 0.08
                switch direction {
                case .increment:
                    value = min(range.upperBound, value + step)
                case .decrement:
                    value = max(range.lowerBound, value - step)
                @unknown default:
                    break
                }
            }

            Text(reading)
                .font(.system(size: 10, weight: .semibold).monospacedDigit())
                .lineLimit(1)
                .minimumScaleFactor(0.75)
                .frame(width: 40)
                .foregroundStyle(isDragging ? TrazoTheme.accentColor : .secondary)
                .accessibilityHidden(true)
        }
        .animation(.easeOut(duration: 0.12), value: isDragging)
    }
}
