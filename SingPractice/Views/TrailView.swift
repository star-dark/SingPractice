import SwiftUI

struct TrailView: View {
    let pitchHistory: [PitchPoint]
    let geometry: GeometryProxy

    var body: some View {
        Canvas { context, size in
            let currentTime = Date()

            for (index, point) in pitchHistory.enumerated() {
                let age = currentTime.timeIntervalSince(point.timestamp)
                let opacity = max(0, 1.0 - age / 3.0)

                if opacity > 0 {
                    let x = size.width - CGFloat(pitchHistory.count - index) * 3 - 250
                    let y = size.height * (1 - point.y)
                    let color = Color.blue.opacity(opacity * 0.6)
                    let radius = 3.0 + (opacity * 2.0)

                    context.fill(
                        Path(ellipseIn: CGRect(x: x - radius / 2, y: y - radius / 2, width: radius, height: radius)),
                        with: .color(color)
                    )
                }
            }

            if pitchHistory.count > 1 {
                var path = Path()
                let firstPoint = pitchHistory[0]
                let firstX = size.width - CGFloat(pitchHistory.count) * 3 - 250
                let firstY = size.height * (1 - firstPoint.y)
                path.move(to: CGPoint(x: firstX, y: firstY))

                for (index, point) in pitchHistory.enumerated().dropFirst() {
                    let x = size.width - CGFloat(pitchHistory.count - index) * 3 - 250
                    let y = size.height * (1 - point.y)
                    path.addLine(to: CGPoint(x: x, y: y))
                }

                context.stroke(path, with: .color(Color.blue.opacity(0.3)), lineWidth: 2)
            }
        }
    }
}
