import SwiftUI
import Combine

struct LaserPoint: Identifiable {
    let id = UUID()
    let location: CGPoint
    let timestamp: Date
}

struct LaserOverlay: View {
    @State private var strokes: [[LaserPoint]] = []
    @State private var activeStroke: [LaserPoint] = []
    @State private var now = Date()

    private let fadeDuration: TimeInterval = 1.4
    private let timer = Timer.publish(every: 1.0 / 30.0, on: .main, in: .common).autoconnect()

    var body: some View {
        Canvas { context, _ in
            let all = strokes + (activeStroke.isEmpty ? [] : [activeStroke])
            for trail in all where trail.count > 1 {
                for i in 1..<trail.count {
                    let p0 = trail[i - 1]
                    let p1 = trail[i]
                    let age = now.timeIntervalSince(p1.timestamp)
                    let alpha = max(0, 1.0 - age / fadeDuration)
                    guard alpha > 0.01 else { continue }

                    var segment = Path()
                    segment.move(to: p0.location)
                    segment.addLine(to: p1.location)

                    // Outer glow
                    context.stroke(
                        segment,
                        with: .color(Color.red.opacity(alpha * 0.35)),
                        style: StrokeStyle(lineWidth: 12, lineCap: .round, lineJoin: .round)
                    )
                    // Inner bright core
                    context.stroke(
                        segment,
                        with: .color(Color(red: 1, green: 0.25, blue: 0.2).opacity(alpha)),
                        style: StrokeStyle(lineWidth: 4.5, lineCap: .round, lineJoin: .round)
                    )
                }
            }
            if let tip = activeStroke.last {
                let dotRect = CGRect(x: tip.location.x - 6, y: tip.location.y - 6, width: 12, height: 12)
                context.fill(Path(ellipseIn: dotRect), with: .color(.red))
            }
        }
        .contentShape(Rectangle())
        .gesture(
            DragGesture(minimumDistance: 0)
                .onChanged { value in
                    activeStroke.append(LaserPoint(location: value.location, timestamp: Date()))
                }
                .onEnded { _ in
                    if !activeStroke.isEmpty {
                        strokes.append(activeStroke)
                        activeStroke = []
                    }
                }
        )
        .onReceive(timer) { tick in
            now = tick
            strokes = strokes.compactMap { trail in
                let fresh = trail.filter { tick.timeIntervalSince($0.timestamp) < fadeDuration }
                return fresh.count > 1 ? fresh : nil
            }
        }
    }
}
