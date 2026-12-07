import SwiftUI
import UIKit

/// Floating size/opacity HUD that the user can drag anywhere over the canvas
/// (by its grip) and collapse into a small button. Position (as a fraction of
/// the canvas, so it survives rotation) and collapsed state are remembered.
///
/// Its touch targets are UIKit views (`HUDTouchHandle`): SwiftUI gestures over
/// the PencilKit canvas compete with the canvas's own recognizers, which made
/// taps get lost and the canvas scroll while the HUD was being dragged.
struct MovableBrushAdjustments: View {
    @ObservedObject var controls: CanvasControls

    // -1 means "never moved": use the default spot on the trailing edge.
    @AppStorage("brushHUD.centerX") private var storedFractionX = -1.0
    @AppStorage("brushHUD.centerY") private var storedFractionY = -1.0
    @AppStorage("brushHUD.collapsed") private var collapsed = false

    @State private var dragTranslation: CGSize = .zero
    @State private var isMoving = false
    @State private var expandedSize = CGSize(width: 50, height: 300)

    private let edgeInset: CGFloat = 10
    private let collapsedDiameter: CGFloat = 44

    private var currentSize: CGSize {
        collapsed ? CGSize(width: collapsedDiameter, height: collapsedDiameter) : expandedSize
    }

    var body: some View {
        GeometryReader { geo in
            let container = geo.size
            let base = restingCenter(in: container)
            let center = clamp(
                CGPoint(x: base.x + dragTranslation.width, y: base.y + dragTranslation.height),
                in: container
            )

            content(container: container)
                .scaleEffect(isMoving ? 1.04 : 1)
                .position(center)
        }
    }

    @ViewBuilder
    private func content(container: CGSize) -> some View {
        if collapsed {
            Image(systemName: "slider.vertical.3")
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(isMoving ? TrazoTheme.accentColor : .primary)
                .frame(width: collapsedDiameter, height: collapsedDiameter)
                .trazoGlass(Circle())
                .overlay { touchHandle(container: container, onTap: expand) }
                .accessibilityElement()
                .accessibilityLabel("Mostrar grosor y opacidad")
                .accessibilityAddTraits(.isButton)
                .accessibilityAction { expand() }
        } else {
            BrushAdjustments(
                controls: controls,
                grip: AnyView(
                    Image(systemName: "line.3.horizontal")
                        .font(.system(size: 13, weight: .bold))
                        .foregroundStyle(isMoving ? TrazoTheme.accentColor : .secondary)
                        .frame(width: 44, height: 30)
                        .overlay { touchHandle(container: container, onTap: nil) }
                        .accessibilityLabel("Mover ajustes del pincel")
                ),
                collapseButton: AnyView(
                    Image(systemName: "chevron.down")
                        .font(.system(size: 12, weight: .bold))
                        .foregroundStyle(.secondary)
                        .frame(width: 44, height: 30)
                        .overlay { HUDTouchHandle(onTap: collapse, onPan: nil) }
                        .accessibilityElement()
                        .accessibilityLabel("Ocultar grosor y opacidad")
                        .accessibilityAddTraits(.isButton)
                        .accessibilityAction { collapse() }
                )
            )
            .background {
                GeometryReader { proxy in
                    Color.clear
                        .onAppear { expandedSize = proxy.size }
                        .onChange(of: proxy.size) { expandedSize = $0 }
                }
            }
        }
    }

    private func touchHandle(container: CGSize, onTap: (() -> Void)?) -> HUDTouchHandle {
        HUDTouchHandle(onTap: onTap) { phase, translation in
            var transaction = Transaction()
            transaction.disablesAnimations = true
            switch phase {
            case .changed:
                withTransaction(transaction) {
                    dragTranslation = translation
                    isMoving = true
                }
            case .ended:
                let base = restingCenter(in: container)
                let final = clamp(
                    CGPoint(x: base.x + translation.width, y: base.y + translation.height),
                    in: container
                )
                withTransaction(transaction) {
                    if container.width > 0, container.height > 0 {
                        storedFractionX = Double(final.x / container.width)
                        storedFractionY = Double(final.y / container.height)
                    }
                    dragTranslation = .zero
                    isMoving = false
                }
            case .cancelled:
                withTransaction(transaction) {
                    dragTranslation = .zero
                    isMoving = false
                }
            }
        }
    }

    private func restingCenter(in container: CGSize) -> CGPoint {
        let point: CGPoint
        if storedFractionX >= 0, storedFractionY >= 0 {
            point = CGPoint(x: storedFractionX * container.width, y: storedFractionY * container.height)
        } else {
            point = CGPoint(x: container.width - edgeInset - currentSize.width / 2, y: container.height / 2)
        }
        return clamp(point, in: container)
    }

    private func clamp(_ point: CGPoint, in container: CGSize) -> CGPoint {
        let halfW = currentSize.width / 2 + 6
        let halfH = currentSize.height / 2 + 6
        return CGPoint(
            x: min(max(point.x, halfW), max(halfW, container.width - halfW)),
            y: min(max(point.y, halfH), max(halfH, container.height - halfH))
        )
    }

    private func expand() {
        withAnimation(.spring(response: 0.3, dampingFraction: 0.85)) { collapsed = false }
    }

    private func collapse() {
        withAnimation(.spring(response: 0.3, dampingFraction: 0.85)) { collapsed = true }
    }
}

/// Transparent UIKit touch target with a real tap and/or pan recognizer. Being
/// the hit-tested view, it owns the touch, so the canvas below never sees it.
struct HUDTouchHandle: UIViewRepresentable {
    enum Phase { case changed, ended, cancelled }

    var onTap: (() -> Void)?
    var onPan: ((Phase, CGSize) -> Void)?

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeUIView(context: Context) -> UIView {
        let view = UIView()
        view.backgroundColor = .clear
        view.isUserInteractionEnabled = true

        let pan = UIPanGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.handlePan(_:)))
        pan.maximumNumberOfTouches = 1
        view.addGestureRecognizer(pan)
        context.coordinator.pan = pan

        let tap = UITapGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.handleTap))
        view.addGestureRecognizer(tap)
        context.coordinator.tap = tap

        update(context.coordinator)
        return view
    }

    func updateUIView(_ uiView: UIView, context: Context) {
        update(context.coordinator)
    }

    private func update(_ coordinator: Coordinator) {
        coordinator.onTap = onTap
        coordinator.onPan = onPan
        coordinator.tap?.isEnabled = onTap != nil
        coordinator.pan?.isEnabled = onPan != nil
    }

    final class Coordinator: NSObject {
        var onTap: (() -> Void)?
        var onPan: ((Phase, CGSize) -> Void)?
        weak var tap: UITapGestureRecognizer?
        weak var pan: UIPanGestureRecognizer?

        @objc func handleTap() {
            onTap?()
        }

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

struct BrushAdjustments: View {
    @ObservedObject var controls: CanvasControls
    var grip: AnyView? = nil
    var collapseButton: AnyView? = nil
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

            if let collapseButton {
                collapseButton
                    .padding(.top, -6)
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
