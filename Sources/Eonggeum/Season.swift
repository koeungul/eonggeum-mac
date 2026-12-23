import SwiftUI
import QuartzCore

private struct SeasonKey: EnvironmentKey { static let defaultValue = Season.basic }
extension EnvironmentValues {
    var season: Season {
        get { self[SeasonKey.self] }
        set { self[SeasonKey.self] = newValue }
    }
}

/// What drifts down behind the page in each season.
enum Falling {
    case snow, petals, leaves
    var sprites: [CGImage] {
        switch self { case .snow: []; case .petals: Sprite.petals; case .leaves: Sprite.leaves }
    }
}

/// The seasonal scene behind the page. Core Animation moves everything on the GPU,
/// so the app itself draws nothing per frame. It rests while another app is in use.
struct SeasonBackdrop: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.controlActiveState) private var active
    let season: Season
    let dark: Bool

    var body: some View {
        Group {
            switch season {
            case .basic: EmptyView()
            case .summer: layers { SunView(dark: dark) }
            case .spring: if !reduceMotion { layers { FallView(.petals, dark: dark) } }
            case .autumn: if !reduceMotion { layers { FallView(.leaves, dark: dark) } }
            case .winter: if !reduceMotion { layers { FallView(.snow, dark: dark) } }
            }
        }
        .allowsHitTesting(false).accessibilityHidden(true)
    }
    private func layers(_ make: @escaping () -> SceneView) -> some View {
        SceneLayers(dark: dark, paused: reduceMotion || active == .inactive, make: make).id(season)
    }
}
private struct SceneLayers: NSViewRepresentable {
    let dark: Bool
    let paused: Bool
    let make: () -> SceneView
    func makeNSView(context: Context) -> SceneView { make() }
    func updateNSView(_ view: SceneView, context: Context) {
        view.setDark(dark)
        view.setPaused(paused)
    }
}

private class SceneView: NSView {
    private(set) var dark: Bool
    private var paused = false
    override var isFlipped: Bool { true }
    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    init(dark: Bool) {
        self.dark = dark
        super.init(frame: .zero)
        wantsLayer = true
        layer?.masksToBounds = true
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    func applyTheme() {}
    func setDark(_ value: Bool) {
        guard value != dark else { return }
        dark = value
        applyTheme()
    }
    func setPaused(_ value: Bool) {
        guard value != paused, let layer else { return }
        paused = value
        if value {
            let now = layer.convertTime(CACurrentMediaTime(), from: nil)
            layer.speed = 0
            layer.timeOffset = now
        } else {
            let stopped = layer.timeOffset
            layer.speed = 1
            layer.timeOffset = 0
            layer.beginTime = 0
            layer.beginTime = layer.convertTime(CACurrentMediaTime(), from: nil) - stopped
        }
    }
    func withoutFades(_ changes: () -> Void) {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        changes()
        CATransaction.commit()
    }
}

/// Snow, petals or leaves.
private final class FallView: SceneView {
    private struct Flake { let layer: CALayer; let depth: CGFloat }
    private let kind: Falling
    private var flakes: [Flake] = []

    init(_ kind: Falling, dark: Bool) {
        self.kind = kind
        super.init(dark: dark)
        // Laid out for the largest screen, so resizing the window never restarts the scene.
        let frames = NSScreen.screens.map(\.frame.size)
        let area = CGSize(width: frames.map(\.width).max() ?? 1920, height: frames.map(\.height).max() ?? 1200)
        // Petals and leaves are larger than snowflakes, so fewer of them look just as light.
        let (limit, spacing): (Int, CGFloat) = switch kind {
        case .snow: (220, 13000)
        case .petals: (170, 15000)
        case .leaves: (120, 21000)
        }
        for _ in 0..<min(limit, Int(area.width * area.height / spacing)) { addFlake(in: area) }
        applyTheme()
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    private func addFlake(in area: CGSize) {
        let depth = CGFloat.random(in: 0...1)
        let flake = CALayer()
        let size: CGFloat = switch kind {
        case .snow: 2 + depth * 3.2
        case .petals: 8 + depth * 5
        case .leaves: 9 + depth * 6
        }
        flake.bounds = CGRect(x: 0, y: 0, width: size, height: size)
        if let sprite = kind.sprites.randomElement() {
            flake.contents = sprite
            flake.minificationFilter = .trilinear
        } else {
            flake.cornerRadius = size / 2
            flake.backgroundColor = CGColor(red: 1, green: 1, blue: 1, alpha: 1)
        }
        let drift: CGFloat = kind == .snow ? 0 : 90 + depth * 120
        flake.position = CGPoint(x: .random(in: -drift...area.width), y: -20)

        let fall = CABasicAnimation(keyPath: "position.y")
        fall.fromValue = -20
        fall.toValue = area.height + 20
        fall.duration = Double(area.height + 40) / Double(12 + depth * 20)
        let fallStart = Double.random(in: 0..<fall.duration)
        run(fall, on: flake, key: "fall", from: fallStart)

        let swing = kind == .snow ? 6 + depth * 8 : 12 + depth * 14
        let sway = CABasicAnimation(keyPath: "position.x")
        sway.isAdditive = true
        sway.fromValue = -swing
        sway.toValue = swing
        sway.duration = .random(in: 5...10)
        sway.autoreverses = true
        sway.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
        run(sway, on: flake, key: "sway")

        if kind != .snow {
            // A light breeze carries them sideways while they turn and flutter.
            let breeze = CABasicAnimation(keyPath: "position.x")
            breeze.isAdditive = true
            breeze.fromValue = 0
            breeze.toValue = drift
            breeze.duration = fall.duration
            run(breeze, on: flake, key: "breeze", from: fallStart)

            let turn = CABasicAnimation(keyPath: "transform.rotation.z")
            let first = Double.random(in: 0..<(2 * .pi))
            turn.fromValue = first
            turn.toValue = first + (Bool.random() ? 2 : -2) * .pi
            turn.duration = .random(in: 14...26)
            run(turn, on: flake, key: "turn")

            let flutter = CABasicAnimation(keyPath: "transform.rotation.x")
            flutter.fromValue = -0.9
            flutter.toValue = 0.9
            flutter.duration = .random(in: 2.5...5)
            flutter.autoreverses = true
            flutter.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
            run(flutter, on: flake, key: "flutter")
        }
        layer?.addSublayer(flake)
        flakes.append(Flake(layer: flake, depth: depth))
    }
    /// A random starting point fills the page from the first frame.
    private func run(_ animation: CABasicAnimation, on flake: CALayer, key: String, from start: Double? = nil) {
        animation.timeOffset = start ?? .random(in: 0..<animation.duration)
        animation.repeatCount = .infinity
        animation.isRemovedOnCompletion = false
        animation.preferredFrameRateRange = CAFrameRateRange(minimum: 15, maximum: 30, preferred: 30)
        flake.add(animation, forKey: key)
    }
    override func applyTheme() {
        withoutFades {
            for flake in flakes {
                let depth = flake.depth
                flake.layer.opacity = Float(kind == .snow
                    ? (dark ? 0.12 + depth * 0.24 : 0.75 + depth * 0.25)
                    : (dark ? 0.3 + depth * 0.3 : 0.6 + depth * 0.35))
            }
        }
    }
}

/// Soft sunlight from the top right corner: one glow and a few beams that slowly brighten and dim.
private final class SunView: SceneView {
    private let glow = CAGradientLayer()
    private var beams: [CALayer] = []
    // Angle from straight down (towards the left), and width relative to the length.
    private static let rays: [(angle: Double, width: CGFloat, period: Double)] =
        [(16, 0.2, 9), (34, 0.3, 12), (51, 0.2, 8), (68, 0.32, 11)]

    override init(dark: Bool) {
        super.init(dark: dark)
        glow.type = .radial
        glow.startPoint = CGPoint(x: 0.5, y: 0.5)
        glow.endPoint = CGPoint(x: 1, y: 1)
        layer?.addSublayer(glow)
        for ray in Self.rays {
            let beam = CALayer()
            beam.contents = Sprite.beam
            beam.anchorPoint = CGPoint(x: 0.5, y: 0)
            let breathe = CABasicAnimation(keyPath: "opacity")
            breathe.duration = ray.period
            breathe.autoreverses = true
            breathe.repeatCount = .infinity
            breathe.isRemovedOnCompletion = false
            breathe.timeOffset = .random(in: 0..<ray.period)
            breathe.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
            breathe.preferredFrameRateRange = CAFrameRateRange(minimum: 10, maximum: 20, preferred: 15)
            breathe.fromValue = 0.35
            breathe.toValue = 1
            beam.add(breathe, forKey: "breathe")
            // The holder carries the theme strength, so changing it leaves the animation alone.
            let holder = CALayer()
            holder.addSublayer(beam)
            layer?.addSublayer(holder)
            beams.append(beam)
        }
        applyTheme()
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    override func applyTheme() {
        withoutFades {
            let strength = dark ? 0.2 : 0.75
            glow.colors = [1, 0.5, 0.16, 0].map {
                CGColor(red: 1, green: dark ? 0.8 : 0.87, blue: dark ? 0.48 : 0.56, alpha: strength * $0)
            }
            glow.locations = [0, 0.3, 0.65, 1]
            for beam in beams { beam.superlayer?.opacity = dark ? 0.16 : 0.8 }
        }
    }
    override func layout() {
        super.layout()
        withoutFades {
            let sun = CGPoint(x: bounds.maxX - 30, y: -40)
            let reach = max(500, hypot(bounds.width, bounds.height))
            glow.frame = CGRect(x: sun.x - reach * 0.6, y: sun.y - reach * 0.6, width: reach * 1.2, height: reach * 1.2)
            for (beam, ray) in zip(beams, Self.rays) {
                beam.bounds = CGRect(x: 0, y: 0, width: reach * ray.width, height: reach)
                beam.position = sun
                beam.setAffineTransform(CGAffineTransform(rotationAngle: ray.angle * .pi / 180))
            }
        }
    }
}

/// What gathers on a card's top edge in each season.
struct SeasonCap: View {
    @Environment(\.season) private var season
    var body: some View {
        switch season {
        case .basic, .summer: EmptyView()
        case .winter: SnowCap()
        case .spring: LitterCap(sprites: Sprite.petals, size: 9.5, spacing: 5.5).id(season)
        case .autumn: LitterCap(sprites: Sprite.leaves, size: 11.5, spacing: 9).id(season)
        }
    }
}
/// Petals or leaves resting on a card. A few are there at once and more settle over time.
private struct LitterCap: View {
    @Environment(\.palette) private var p
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @ViewState private var seed = UInt64.random(in: 1...UInt64.max)
    let sprites: [CGImage]
    let size: CGFloat
    let spacing: CGFloat
    private let height: CGFloat = 26
    private let edge: CGFloat = 16

    var body: some View {
        TimelineView(.explicit(Snow.updates)) { timeline in
            let amount = reduceMotion ? 1 : Snow.pile(at: timeline.date)
            Canvas { context, area in draw(in: &context, width: area.width, amount: amount) }
        }
        .frame(height: height)
        .offset(y: -edge)
        .allowsHitTesting(false).accessibilityHidden(true)
    }
    private func draw(in context: inout GraphicsContext, width: CGFloat, amount: CGFloat) {
        guard width > 40 else { return }
        var random = Seeded(state: seed)
        let phase = Double.random(in: 0..<100, using: &random)
        let images = sprites.map { context.resolve(Image(decorative: $0, scale: 1)) }
        context.opacity = p.dark ? 0.7 : 0.95
        // Each piece keeps its place; `turn` only decides how early it lands.
        for x in stride(from: 8, to: width - 8, by: spacing) {
            let jitter = CGFloat.random(in: -spacing...spacing, using: &random)
            let turn = CGFloat.random(in: 0...1, using: &random)
            let angle = Double.random(in: 0..<360, using: &random)
            let scale = CGFloat.random(in: 0.75...1.1, using: &random)
            let height = CGFloat.random(in: 0...1, using: &random)
            let image = images[Int.random(in: 0..<images.count, using: &random)]
            // Slow waves gather the pieces into small drifts with gaps between them.
            let drift = 0.5 + 0.32 * sin(Double(x) / 47 + phase) + 0.18 * sin(Double(x) / 19 + phase * 2.1)
            guard turn < amount * CGFloat(0.25 + 0.75 * drift) else { continue }
            let side = size * scale
            let lift = side * 0.22 + height * CGFloat(drift) * 4.5 * amount
            var piece = context
            piece.translateBy(x: min(width - 8, max(8, x + jitter)), y: edge - lift)
            piece.rotate(by: .degrees(angle))
            // Lying down, so seen a little from the side.
            piece.scaleBy(x: 1, y: 0.8)
            piece.draw(image, in: CGRect(x: -side / 2, y: -side / 2, width: side, height: side))
        }
    }
}
private struct Seeded: RandomNumberGenerator {
    var state: UInt64
    mutating func next() -> UInt64 {
        state &+= 0x9E3779B97F4A7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58476D1CE4E5B9
        z = (z ^ (z >> 27)) &* 0x94D049BB133111EB
        return z ^ (z >> 31)
    }
}

/// Small pictures drawn once and shared by the falling pieces and the piles.
private enum Sprite {
    static let petals = [(0xFFB3CB, 0xFFDCE7), (0xFFA3C0, 0xFFCFDE), (0xFFC4D6, 0xFFEAF0)].compactMap { petal($0.0, $0.1) }
    static let leaves = [maple(0xD9573B), maple(0xE8823A), ginkgo(0xF2BE45), ginkgo(0xE9AC35), oval(0xC9793C), oval(0xDE9A3F)]
        .compactMap { $0 }

    private static func color(_ hex: Int, _ alpha: CGFloat = 1) -> CGColor {
        CGColor(red: CGFloat(hex >> 16 & 255) / 255, green: CGFloat(hex >> 8 & 255) / 255, blue: CGFloat(hex & 255) / 255, alpha: alpha)
    }
    /// Draws in a 100 × 100 space with y pointing up.
    private static func draw(_ body: (CGContext) -> Void) -> CGImage? {
        let side = 40
        guard let context = CGContext(data: nil, width: side, height: side, bitsPerComponent: 8, bytesPerRow: 0,
                                      space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        context.scaleBy(x: CGFloat(side) / 100, y: CGFloat(side) / 100)
        context.setLineCap(.round); context.setLineJoin(.round)
        body(context)
        return context.makeImage()
    }
    private static func point(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: x, y: y) }

    /// A cherry blossom petal, deeper pink at its base, with the small notch at its tip.
    private static func petal(_ base: Int, _ tip: Int) -> CGImage? {
        draw { c in
            let path = CGMutablePath()
            path.move(to: point(50, 4))
            path.addCurve(to: point(36, 95), control1: point(14, 26), control2: point(8, 74))
            path.addQuadCurve(to: point(50, 82), control: point(45, 92))
            path.addQuadCurve(to: point(64, 95), control: point(55, 92))
            path.addCurve(to: point(50, 4), control1: point(92, 74), control2: point(86, 26))
            c.addPath(path); c.clip()
            let shade = CGGradient(colorsSpace: nil, colors: [color(base), color(tip)] as CFArray, locations: [0, 1])!
            c.drawLinearGradient(shade, start: point(50, 4), end: point(50, 95), options: [])
        }
    }
    private static func maple(_ hex: Int) -> CGImage? {
        draw { c in
            let half: [(CGFloat, CGFloat)] = [(50, 98), (59, 78), (68, 83), (66, 60), (82, 74), (84, 64), (97, 63),
                                              (88, 51), (93, 45), (70, 34), (72, 25), (52, 29)]
            let path = CGMutablePath()
            path.addLines(between: half.map { point($0.0, $0.1) } + half.reversed().map { point(100 - $0.0, $0.1) })
            path.closeSubpath()
            c.setFillColor(color(hex)); c.setStrokeColor(color(hex)); c.setLineWidth(5)
            c.addPath(path); c.drawPath(using: .fillStroke)
            c.move(to: point(50, 32)); c.addLine(to: point(50, 5)); c.strokePath()
        }
    }
    private static func ginkgo(_ hex: Int) -> CGImage? {
        draw { c in
            let path = CGMutablePath()
            path.move(to: point(50, 28))
            path.addQuadCurve(to: point(4, 62), control: point(32, 40))
            path.addCurve(to: point(47, 92), control1: point(10, 84), control2: point(30, 94))
            path.addLine(to: point(50, 72))
            path.addLine(to: point(53, 92))
            path.addCurve(to: point(96, 62), control1: point(70, 94), control2: point(90, 84))
            path.addQuadCurve(to: point(50, 28), control: point(68, 40))
            c.setFillColor(color(hex)); c.addPath(path); c.fillPath()
            c.setStrokeColor(color(hex)); c.setLineWidth(6)
            c.move(to: point(50, 32)); c.addQuadCurve(to: point(57, 5), control: point(50, 16)); c.strokePath()
        }
    }
    private static func oval(_ hex: Int) -> CGImage? {
        draw { c in
            let path = CGMutablePath()
            path.move(to: point(50, 97))
            path.addCurve(to: point(50, 20), control1: point(16, 74), control2: point(18, 34))
            path.addCurve(to: point(50, 97), control1: point(82, 34), control2: point(84, 74))
            c.setFillColor(color(hex)); c.addPath(path); c.fillPath()
            c.setStrokeColor(color(hex)); c.setLineWidth(6)
            c.move(to: point(50, 22)); c.addLine(to: point(50, 4)); c.strokePath()
            c.setStrokeColor(color(0xFFFFFF, 0.35)); c.setLineWidth(4)
            c.move(to: point(50, 26)); c.addLine(to: point(50, 78)); c.strokePath()
        }
    }
    /// One beam with soft edges, widening and fading away from the sun at its top.
    static let beam: CGImage? = {
        let width = 96, height = 192
        var pixels = [UInt8](repeating: 0, count: width * height * 4)
        for row in 0..<height {
            let away = Double(row) / Double(height - 1)
            let spread = 0.06 + 0.32 * away
            for column in 0..<width {
                let side = (Double(column) + 0.5) / Double(width) * 2 - 1
                let alpha = 0.6 * pow(1 - away, 1.2) * exp(-pow(side / spread, 2))
                let i = (row * width + column) * 4
                for (offset, value) in [1, 0.89, 0.6, 1].enumerated() { pixels[i + offset] = UInt8(alpha * value * 255) }
            }
        }
        guard let data = CGDataProvider(data: Data(pixels) as CFData) else { return nil }
        return CGImage(width: width, height: height, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: width * 4,
                       space: CGColorSpace(name: CGColorSpace.sRGB)!,
                       bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue),
                       provider: data, decode: nil, shouldInterpolate: true, intent: .defaultIntent)
    }()
}
