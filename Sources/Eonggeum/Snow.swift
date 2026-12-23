import SwiftUI

enum Snow {
    // Shared by every card and season, so changing tabs does not restart the pile.
    static let start = Date()
    static let growTime: TimeInterval = 180
    // Finite schedule: nothing keeps updating once the pile is full.
    static let updates = stride(from: 0, through: growTime, by: 3).map { start.addingTimeInterval($0) }

    static func pile(at date: Date) -> CGFloat {
        let grown = min(1, max(0, date.timeIntervalSince(start) / growTime))
        return 0.3 + 0.7 * grown
    }
}

/// A thin, uneven layer of snow resting on a card's top edge.
struct SnowCap: View {
    @Environment(\.palette) private var p
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @ViewState private var seed = Double.random(in: 0..<100)

    var body: some View {
        TimelineView(.explicit(Snow.updates)) { timeline in
            SnowCapShape(amount: reduceMotion ? 1 : Snow.pile(at: timeline.date), seed: seed)
                .fill(Color.white.opacity(p.dark ? 0.65 : 1))
                .shadow(color: p.dark ? .clear : Color.black.opacity(0.18), radius: 1.2, y: 0.5)
        }
        .frame(height: SnowCapShape.height)
        .offset(y: -SnowCapShape.rise)
        .allowsHitTesting(false).accessibilityHidden(true)
    }
}
struct SnowCapShape: Shape {
    static let rise: CGFloat = 8
    static let height: CGFloat = 12
    var amount: CGFloat
    var seed: Double

    func path(in rect: CGRect) -> Path {
        let left = rect.minX + 2, right = rect.maxX - 2
        guard right - left > 40 else { return Path() }
        let edge = rect.minY + Self.rise
        // Tapers to nothing at both ends so the pile follows the rounded corners.
        func taper(_ x: CGFloat) -> CGFloat {
            let t = min(1, min(x - left, right - x) / 26)
            return sin(t * .pi / 2)
        }
        func top(_ x: CGFloat) -> CGFloat {
            let v = Double(x)
            let bump = 0.62 + 0.2 * sin(v / 31 + seed) + 0.12 * sin(v / 13 + seed * 2.3) + 0.06 * sin(v / 71 + seed * 0.7)
            return edge - Self.rise * 0.9 * CGFloat(bump) * amount * taper(x)
        }
        func bottom(_ x: CGFloat) -> CGFloat {
            let v = Double(x)
            let drip = 0.5 + 0.3 * sin(v / 19 + seed * 1.7) + 0.2 * sin(v / 8 + seed)
            return edge + 0.6 + 2.6 * CGFloat(drip) * amount * taper(x)
        }
        let points = Array(stride(from: left, to: right, by: 3)) + [right]
        var path = Path()
        path.move(to: CGPoint(x: left, y: edge + 0.6))
        for x in points { path.addLine(to: CGPoint(x: x, y: top(x))) }
        for x in points.reversed() { path.addLine(to: CGPoint(x: x, y: bottom(x))) }
        path.closeSubpath()
        return path
    }
}
