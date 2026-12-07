import SwiftUI
import UIKit

/// Floating size and opacity controls with a dedicated grip and a persistent toggle.
struct MovableBrushAdjustments: View {
    @ObservedObject var controls: CanvasControls
    @Environment(\.verticalSizeClass) private var verticalSizeClass
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    // -1 means "never moved": use the default spot on the trailing edge.
    @AppStorage("brushHUD.centerX") private var storedFractionX = -1.0
    @AppStorage("brushHUD.centerY") private var storedFractionY = -1.0
    @AppStorage("brushHUD.collapsed") private var collapsed = false

    @State private var dragTranslation: CGSize = .zero
    @State private var isMoving = false

    private let edgeInset: CGFloat = 10
    private let gripHeight: CGFloat = 30
    private let buttonSize: CGFloat = 44
    private let controlSpacing: CGFloat = 12
    private let controlPadding: CGFloat = 6

    private var trackHeight: CGFloat {
        if TrazoDevice.isPhone {
            return verticalSizeClass == .compact ? 60 : 84
        }
        return verticalSizeClass == .compact ? 74 : 108
    }

    private var controlsHeight: CGFloat {
        2 * VerticalHUDControl.height(forTrack: trackHeight) + 1 + 2 * controlSpacing + 2 * controlPadding
    }

    var body: some View {
        GeometryReader { geo in
            let container = geo.size
            let padding: CGFloat = collapsed ? 4 : 8
            let horizontalPadding: CGFloat = collapsed ? 3 : 8
            let visibleControlsHeight = collapsed ? 0 : controlsHeight
            let size = CGSize(width: buttonSize + 2 * horizontalPadding,
                              height: gripHeight + visibleControlsHeight + buttonSize + 2 * padding)
            let base = restingCenter(in: container, panelSize: size)
            let center = clamp(
                CGPoint(x: base.x + dragTranslation.width, y: base.y + dragTranslation.height),
                in: container, panelSize: size
            )

            VStack(spacing: 0) {
                gripView(container: container, panelSize: size)
                brushControls
                    .frame(height: controlsHeight)
                    .frame(height: visibleControlsHeight)
                    .clipped()
                    .opacity(collapsed ? 0 : 1)
                    .allowsHitTesting(!collapsed)
                    .accessibilityHidden(collapsed)
                HUDBrushToggle(collapsed: collapsed) { collapsed.toggle() }
                    .frame(width: buttonSize, height: buttonSize)
            }
            .frame(width: size.width, height: size.height)
            .trazoGlass(Capsule())
            .scaleEffect(isMoving ? 1.04 : 1)
            .position(center)
            .animation(reduceMotion ? nil : .easeInOut(duration: 0.22), value: collapsed)
            .accessibilityElement(children: .contain)
            .accessibilityLabel("Ajustes del pincel")
        }
    }

    private var brushControls: some View {
        VStack(spacing: controlSpacing) {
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
                .frame(width: 24, height: 1)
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
        }
        .padding(.vertical, controlPadding)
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

    private func gripView(container: CGSize, panelSize: CGSize) -> some View {
        Image(systemName: "line.3.horizontal")
            .font(.system(size: 13, weight: .bold))
            .foregroundStyle(isMoving ? TrazoTheme.accentColor : .secondary)
            .frame(width: buttonSize, height: gripHeight)
            .overlay { panHandle(container: container, panelSize: panelSize) }
            .accessibilityLabel("Mover ajustes del pincel")
    }

    private func panHandle(container: CGSize, panelSize: CGSize) -> HUDPanHandle {
        HUDPanHandle { phase, translation in
            var transaction = Transaction()
            transaction.disablesAnimations = true
            withTransaction(transaction) {
                switch phase {
                case .changed:
                    dragTranslation = translation
                    isMoving = true
                case .ended:
                    let base = restingCenter(in: container, panelSize: panelSize)
                    let final = clamp(
                        CGPoint(x: base.x + translation.width, y: base.y + translation.height),
                        in: container, panelSize: panelSize
                    )
                    if container.width > 0, container.height > 0 {
                        storedFractionX = Double(final.x / container.width)
                        storedFractionY = Double(final.y / container.height)
                    }
                    dragTranslation = .zero
                    isMoving = false
                case .cancelled:
                    dragTranslation = .zero
                    isMoving = false
                }
            }
        }
    }

    private func restingCenter(in container: CGSize, panelSize: CGSize) -> CGPoint {
        let point: CGPoint
        if storedFractionX >= 0, storedFractionY >= 0 {
            point = CGPoint(x: storedFractionX * container.width, y: storedFractionY * container.height)
        } else {
            point = CGPoint(x: container.width - edgeInset - panelSize.width / 2, y: container.height / 2)
        }
        return clamp(point, in: container, panelSize: panelSize)
    }

    private func clamp(_ point: CGPoint, in container: CGSize, panelSize: CGSize) -> CGPoint {
        let halfWidth = min(container.width / 2, panelSize.width / 2 + 6)
        let halfHeight = min(container.height / 2, panelSize.height / 2 + 6)
        return CGPoint(
            x: min(max(point.x, halfWidth), container.width - halfWidth),
            y: min(max(point.y, halfHeight), container.height - halfHeight)
        )
    }
}

/// A native button owns its touch above PencilKit, independently of the drag grip.
private struct HUDBrushToggle: UIViewRepresentable {
    let collapsed: Bool
    var onToggle: () -> Void

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeUIView(context: Context) -> UIButton {
        let button = UIButton(type: .system)
        button.accessibilityIdentifier = "brushHUD.toggle"
        button.addTarget(context.coordinator, action: #selector(Coordinator.toggle), for: .primaryActionTriggered)
        return button
    }

    func updateUIView(_ button: UIButton, context: Context) {
        context.coordinator.onToggle = onToggle
        let symbol = collapsed ? "slider.vertical.3" : "chevron.down"
        let configuration = UIImage.SymbolConfiguration(pointSize: collapsed ? 15 : 12,
                                                        weight: collapsed ? .semibold : .bold)
        button.setImage(UIImage(systemName: symbol, withConfiguration: configuration), for: .normal)
        button.tintColor = collapsed ? .label : .secondaryLabel
        button.accessibilityLabel = collapsed ? "Mostrar grosor y opacidad" : "Ocultar grosor y opacidad"
    }

    final class Coordinator: NSObject {
        var onToggle: (() -> Void)?

        @objc func toggle() {
            onToggle?()
        }
    }
}

/// Transparent UIKit drag target. Being the hit-tested view, it owns the touch,
/// so the canvas below never scrolls while the HUD is being moved.
struct HUDPanHandle: UIViewRepresentable {
    enum Phase { case changed, ended, cancelled }

    var onPan: (Phase, CGSize) -> Void

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeUIView(context: Context) -> UIView {
        let view = UIView()
        view.backgroundColor = .clear
        let pan = UIPanGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.handlePan(_:)))
        pan.maximumNumberOfTouches = 1
        view.addGestureRecognizer(pan)
        context.coordinator.onPan = onPan
        return view
    }

    func updateUIView(_ uiView: UIView, context: Context) {
        context.coordinator.onPan = onPan
    }

    final class Coordinator: NSObject {
        var onPan: ((Phase, CGSize) -> Void)?

        @objc func handlePan(_ recognizer: UIPanGestureRecognizer) {
            // Measure in the window: the handle itself moves with the finger.
            let t = recognizer.translation(in: recognizer.view?.window)
            let size = CGSize(width: t.x, height: t.y)
            switch recognizer.state {
            case .began, .changed:
                onPan?(.changed, size)
            case .ended:
                onPan?(.ended, size)
            case .cancelled, .failed:
                onPan?(.cancelled, size)
            default:
                break
            }
        }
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

    static let iconHeight: CGFloat = 18
    static let readingHeight: CGFloat = 12
    static let spacing: CGFloat = 6

    static func height(forTrack trackHeight: CGFloat) -> CGFloat {
        iconHeight + trackHeight + readingHeight + 2 * spacing
    }

    private var progress: CGFloat {
        let span = max(0.0001, range.upperBound - range.lowerBound)
        return CGFloat(min(1, max(0, (value - range.lowerBound) / span)))
    }

    var body: some View {
        VStack(spacing: Self.spacing) {
            Image(systemName: icon)
                .font(.system(size: 11, weight: .semibold))
                .scaleEffect(iconScale)
                .foregroundStyle(isDragging ? TrazoTheme.accentColor : .primary)
                .frame(width: 22, height: Self.iconHeight)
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
                .frame(width: 40, height: Self.readingHeight)
                .foregroundStyle(isDragging ? TrazoTheme.accentColor : .secondary)
                .accessibilityHidden(true)
        }
        .animation(.easeOut(duration: 0.12), value: isDragging)
    }
}
