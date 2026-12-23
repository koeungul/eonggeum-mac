import AppKit
import QuartzCore
import SwiftUI

/// The turtle seen from the side, built from separate parts so its legs and head can move.
/// Drawn in a 100 × 76 space with y pointing down, facing right.
final class PetBody: CALayer {
    static let space = CGSize(width: 100, height: 76)
    private enum Tone {
        static let skin = 0xFFF4E1, far = 0xF1DFC0, skinEdge = 0xE3CBA2, shellEdge = 0x55C24F
        static let ink = 0x544A3C
    }
    private let trunk = CALayer()
    private let head = CALayer()
    private let eye = CAShapeLayer()
    private let closedEye = CAShapeLayer()
    private var nearLegs: [CALayer] = []
    private var farLegs: [CALayer] = []
    private let food = CALayer()
    private let sprout = CALayer(), crown = CALayer(), scarf = CALayer(), blossom = CALayer()

    override init() {
        super.init()
        bounds = CGRect(origin: .zero, size: Self.space)
        anchorPoint = CGPoint(x: 0.5, y: 1)
        for layer in [trunk, head, food, sprout, crown, scarf, blossom] { cover(layer) }

        farLegs = [leg(at: 32, Tone.far), leg(at: 66, Tone.far)]
        nearLegs = [leg(at: 22, Tone.skin), leg(at: 57, Tone.skin)]
        farLegs.forEach(addSublayer)
        // Sits low over short legs.
        trunk.position = CGPoint(x: 0, y: 4)
        addSublayer(trunk)
        nearLegs.forEach(addSublayer)
        addSublayer(food)

        let tail = CGMutablePath()
        tail.move(to: CGPoint(x: 16, y: 49))
        tail.addQuadCurve(to: CGPoint(x: 3, y: 57), control: CGPoint(x: 6, y: 50))
        tail.addQuadCurve(to: CGPoint(x: 16, y: 60), control: CGPoint(x: 8, y: 62))
        trunk.addSublayer(shape(tail, fill: Tone.skin, stroke: Tone.skinEdge))
        addShell()
        trunk.addSublayer(blossom)
        trunk.addSublayer(head)
        // The scarf sits at the neck and stays still while the head dips.
        trunk.insertSublayer(scarf, above: head)

        pivot(head, at: CGPoint(x: 72, y: 50))
        addFace()
        addKeepsakes()
        addFood()
        setAsleep(false)
        show(level: 1)
    }
    override init(layer: Any) { super.init(layer: layer) }
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    // MARK: Drawing

    private func color(_ hex: Int) -> CGColor {
        CGColor(srgbRed: CGFloat(hex >> 16 & 255) / 255, green: CGFloat(hex >> 8 & 255) / 255, blue: CGFloat(hex & 255) / 255, alpha: 1)
    }
    private func cover(_ layer: CALayer) {
        layer.bounds = CGRect(origin: .zero, size: Self.space)
        layer.anchorPoint = .zero
        layer.position = .zero
    }
    /// Moves the turning point without moving the picture.
    private func pivot(_ layer: CALayer, at point: CGPoint) {
        layer.anchorPoint = CGPoint(x: point.x / Self.space.width, y: point.y / Self.space.height)
        layer.position = point
    }
    private func shape(_ path: CGPath, fill: Int?, stroke: Int? = nil, width: CGFloat = 1.4) -> CAShapeLayer {
        let layer = CAShapeLayer()
        layer.contentsScale = 4
        layer.path = path
        layer.fillColor = fill.map(color)
        layer.strokeColor = stroke.map(color)
        layer.lineWidth = width
        layer.lineCap = .round
        layer.lineJoin = .round
        return layer
    }
    private func oval(_ x: CGFloat, _ y: CGFloat, _ rx: CGFloat, _ ry: CGFloat, turn: CGFloat = 0) -> CGPath {
        var move = CGAffineTransform(translationX: x, y: y).rotated(by: turn * .pi / 180)
        return CGPath(ellipseIn: CGRect(x: -rx, y: -ry, width: rx * 2, height: ry * 2), transform: &move)
    }
    private func leg(at x: CGFloat, _ tone: Int) -> CALayer {
        let layer = CALayer()
        cover(layer)
        let path = CGPath(roundedRect: CGRect(x: x - 8, y: 50, width: 16, height: 24.5), cornerWidth: 8, cornerHeight: 8, transform: nil)
        layer.addSublayer(shape(path, fill: tone, stroke: Tone.skinEdge))
        pivot(layer, at: CGPoint(x: x, y: 55))
        return layer
    }
    private func addShell() {
        let path = CGMutablePath()
        path.move(to: CGPoint(x: 10, y: 54))
        path.addCurve(to: CGPoint(x: 44, y: 9), control1: CGPoint(x: 8, y: 26), control2: CGPoint(x: 24, y: 9))
        path.addCurve(to: CGPoint(x: 78, y: 54), control1: CGPoint(x: 64, y: 9), control2: CGPoint(x: 80, y: 26))
        path.addQuadCurve(to: CGPoint(x: 71, y: 61), control: CGPoint(x: 78, y: 61))
        path.addLine(to: CGPoint(x: 17, y: 61))
        path.addQuadCurve(to: CGPoint(x: 10, y: 54), control: CGPoint(x: 10, y: 61))
        path.closeSubpath()
        let fill = CAGradientLayer()
        cover(fill)
        fill.colors = [color(0xCBFD96), color(0x65DE5F)]
        fill.startPoint = CGPoint(x: 0.5, y: 0.1)
        fill.endPoint = CGPoint(x: 0.5, y: 0.8)
        let mask = shape(path, fill: 0)
        fill.mask = mask
        trunk.addSublayer(fill)
        trunk.addSublayer(shape(path, fill: nil, stroke: Tone.shellEdge))
    }
    private func addFace() {
        let face = oval(83, 42, 16, 15)
        head.addSublayer(shape(face, fill: Tone.skin, stroke: Tone.skinEdge))
        // The same white headband the turtle wears everywhere else, tied at the back.
        let band = CGPath(rect: CGRect(x: 60, y: 31, width: 45, height: 5), transform: nil).intersection(face)
        head.addSublayer(shape(band, fill: 0xFFFFFF))
        let knot = CGMutablePath()
        knot.addPath(oval(64, 29, 6, 3, turn: 28))
        knot.addPath(oval(63, 35.5, 6, 3, turn: -14))
        head.addSublayer(shape(knot, fill: 0xFFFFFF, stroke: 0xE3EBDD, width: 0.7))
        eye.contentsScale = 4
        eye.path = oval(0, 0, 2.3, 2.5)
        eye.fillColor = color(Tone.ink)
        eye.position = CGPoint(x: 90, y: 42)
        head.addSublayer(eye)
        let lid = CGMutablePath()
        lid.move(to: CGPoint(x: 86.8, y: 42))
        lid.addQuadCurve(to: CGPoint(x: 93.2, y: 42), control: CGPoint(x: 90, y: 45.4))
        let line = shape(lid, fill: nil, stroke: Tone.ink, width: 1.7)
        closedEye.addSublayer(line)
        head.addSublayer(closedEye)
        head.addSublayer(sprout)
        head.addSublayer(crown)
    }
    private func addKeepsakes() {
        let stem = CGMutablePath()
        stem.move(to: CGPoint(x: 82, y: 28))
        stem.addQuadCurve(to: CGPoint(x: 81, y: 18), control: CGPoint(x: 83, y: 23))
        sprout.addSublayer(shape(stem, fill: nil, stroke: 0x4DB548, width: 1.8))
        sprout.addSublayer(shape(oval(76, 16, 5.6, 3.2, turn: 24), fill: 0x7BE374, stroke: 0x4DB548, width: 1))
        sprout.addSublayer(shape(oval(86, 15.5, 5.6, 3.2, turn: -24), fill: 0x7BE374, stroke: 0x4DB548, width: 1))

        let gold = CGMutablePath()
        gold.addLines(between: [CGPoint(x: 73, y: 29), CGPoint(x: 71, y: 15), CGPoint(x: 77.5, y: 21), CGPoint(x: 82, y: 12),
                                CGPoint(x: 86.5, y: 21), CGPoint(x: 93, y: 15), CGPoint(x: 91, y: 29)])
        gold.closeSubpath()
        crown.addSublayer(shape(gold, fill: 0xFFD65A, stroke: 0xE0A92E))
        crown.addSublayer(shape(oval(82, 24.5, 1.9, 1.9), fill: 0xFF8FA3))

        let tail = CGMutablePath()
        tail.addRoundedRect(in: CGRect(x: 67, y: 53, width: 6.5, height: 11), cornerWidth: 2.5, cornerHeight: 2.5)
        scarf.addSublayer(shape(tail, fill: 0x7FB2FF, stroke: 0x5D93E6, width: 1))
        let wrap = CGMutablePath()
        wrap.move(to: CGPoint(x: 66.5, y: 48))
        wrap.addQuadCurve(to: CGPoint(x: 82, y: 58.5), control: CGPoint(x: 70, y: 57))
        scarf.addSublayer(shape(wrap, fill: nil, stroke: 0x5D93E6, width: 7))
        scarf.addSublayer(shape(wrap, fill: nil, stroke: 0x91BFFF, width: 5))

        for step in 0..<5 {
            let turn = CGFloat(step) * 72 * .pi / 180
            blossom.addSublayer(shape(oval(34 + sin(turn) * 5, 29 - cos(turn) * 5, 3.9, 3.9), fill: 0xFFB3CB, stroke: 0xF48DAE, width: 0.8))
        }
        blossom.addSublayer(shape(oval(34, 29, 3, 3), fill: 0xFFE08A))
    }
    private func addFood() {
        let leaf = CGMutablePath()
        leaf.move(to: CGPoint(x: 97, y: 73))
        leaf.addCurve(to: CGPoint(x: 119, y: 66), control1: CGPoint(x: 99, y: 58), control2: CGPoint(x: 112, y: 56))
        leaf.addCurve(to: CGPoint(x: 97, y: 73), control1: CGPoint(x: 119, y: 75), control2: CGPoint(x: 106, y: 78))
        food.addSublayer(shape(leaf, fill: 0x8FE07A, stroke: 0x4DB548))
        let vein = CGMutablePath()
        vein.move(to: CGPoint(x: 99, y: 72)); vein.addLine(to: CGPoint(x: 114, y: 67))
        food.addSublayer(shape(vein, fill: nil, stroke: 0xE2FBD6, width: 1.2))
        pivot(food, at: CGPoint(x: 104, y: 74))
        food.opacity = 0
    }

    // MARK: State

    /// Keepsakes from each step of the friendship: a sprout, a scarf, a blossom and finally a crown.
    func show(level: Int) {
        sprout.isHidden = level < 2 || level >= 5
        scarf.isHidden = level < 3
        blossom.isHidden = level < 4
        crown.isHidden = level < 5
    }
    func setAsleep(_ asleep: Bool) {
        eye.isHidden = asleep
        closedEye.isHidden = !asleep
        head.setAffineTransform(asleep ? CGAffineTransform(rotationAngle: 0.2) : .identity)
    }

    // MARK: Motion

    private func swing(_ path: String, _ from: Double, _ to: Double, _ duration: Double, delay: Double = 0) -> CABasicAnimation {
        let animation = CABasicAnimation(keyPath: path)
        animation.fromValue = from
        animation.toValue = to
        animation.duration = duration
        animation.autoreverses = true
        animation.repeatCount = .infinity
        animation.timeOffset = delay
        animation.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
        animation.preferredFrameRateRange = CAFrameRateRange(minimum: 15, maximum: 30, preferred: 30)
        return animation
    }
    func stopMoving() {
        for layer in nearLegs + farLegs + [trunk, head, eye, food] { layer.removeAllAnimations() }
    }
    func breathe() {
        stopMoving()
        trunk.add(swing("transform.translation.y", 0, 0.9, 1.7), forKey: "breathe")
        let blink = CAKeyframeAnimation(keyPath: "transform.scale.y")
        blink.values = [1, 1, 0.1, 1, 1]
        blink.keyTimes = [0, 0.93, 0.955, 0.98, 1]
        blink.duration = 4.2
        blink.repeatCount = .infinity
        blink.preferredFrameRateRange = CAFrameRateRange(minimum: 15, maximum: 30, preferred: 30)
        eye.add(blink, forKey: "blink")
    }
    func walk() {
        stopMoving()
        let step = 0.62
        // Diagonal pairs move together, as a real turtle's do.
        for (index, pair) in [nearLegs, farLegs].enumerated() {
            for (side, leg) in pair.enumerated() {
                leg.add(swing("transform.rotation.z", -0.34, 0.34, step, delay: (index + side) % 2 == 0 ? 0 : step), forKey: "step")
            }
        }
        trunk.add(swing("transform.translation.y", 0.6, -1.2, step / 2), forKey: "bob")
        head.add(swing("transform.rotation.z", -0.03, 0.06, step), forKey: "nod")
    }
    /// Legs paddling slowly in the air while the turtle is held up.
    func dangle() {
        stopMoving()
        let beat = 0.52
        for (index, pair) in [nearLegs, farLegs].enumerated() {
            for (side, leg) in pair.enumerated() {
                leg.add(swing("transform.rotation.z", -0.55, 0.55, beat, delay: beat * (Double(side) + Double(index) * 0.5)), forKey: "paddle")
                let hang = CABasicAnimation(keyPath: "transform.translation.y")
                hang.fromValue = 3
                hang.toValue = 3
                hang.duration = 1
                hang.repeatCount = .infinity
                leg.add(hang, forKey: "hang")
            }
        }
        trunk.add(swing("transform.translation.y", -0.8, 0.8, beat), forKey: "bob")
        head.add(swing("transform.rotation.z", -0.12, 0.08, beat * 2), forKey: "look")
    }
    static let mealTime = 2.6
    func eat() {
        stopMoving()
        let nod = CAKeyframeAnimation(keyPath: "transform.rotation.z")
        nod.values = [0, 0.5, 0.36, 0.5, 0.36, 0.5, 0.36, 0]
        nod.duration = Self.mealTime
        nod.timingFunctions = Array(repeating: CAMediaTimingFunction(name: .easeInEaseOut), count: 7)
        head.add(nod, forKey: "eat")
        let shrink = CAKeyframeAnimation(keyPath: "transform.scale")
        shrink.values = [0.3, 1, 1, 0.66, 0.66, 0.33, 0.33, 0]
        shrink.keyTimes = [0, 0.08, 0.2, 0.26, 0.48, 0.54, 0.74, 0.84]
        let appear = CAKeyframeAnimation(keyPath: "opacity")
        appear.values = [0, 1, 1, 0]
        appear.keyTimes = [0, 0.06, 0.83, 0.84]
        let meal = CAAnimationGroup()
        meal.animations = [shrink, appear]
        for part in [shrink, appear] { part.duration = Self.mealTime }
        meal.duration = Self.mealTime
        food.add(meal, forKey: "meal")
    }
    /// A small, happy bounce.
    func cheer() {
        let hop = CAKeyframeAnimation(keyPath: "transform.translation.y")
        hop.values = [0, 1.6, -4, 0.8, -1.4, 0]
        hop.duration = 0.9
        hop.timingFunctions = Array(repeating: CAMediaTimingFunction(name: .easeInEaseOut), count: 5)
        trunk.add(hop, forKey: "cheer")
    }
}

/// Holds one turtle and plays its reaction whenever the saved pet changes.
class PetCanvas: NSView {
    let turtle = PetBody()
    private(set) var pet: Pet?
    var dark = false
    var still = false
    override var isFlipped: Bool { true }

    init() {
        super.init(frame: .zero)
        wantsLayer = true
        layer?.addSublayer(turtle)
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    var turtleScale: CGFloat { 1 }
    func willReact() {}
    func didReact() {}

    func quietly(_ changes: () -> Void) {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        changes()
        CATransaction.commit()
    }
    func update(_ next: Pet) {
        let previous = pet
        guard previous != next else { return }
        pet = next
        quietly { turtle.show(level: next.level) }
        guard let previous else { return }
        let gained = next.affection - previous.affection
        // Larger jumps come from loading a backup, not from something just done.
        guard (1...30).contains(gained), window != nil else { return }
        let text = next.level > previous.level ? "더 친해졌어요!" : "친밀감 +\(gained)"
        willReact()
        quietly { turtle.setAsleep(false) }
        if still { float(text); return didReact() }
        if next.snacks < previous.snacks {
            turtle.eat()
            after(PetBody.mealTime) { [weak self] in self?.celebrate(text) }
        } else { celebrate(text) }
    }
    private var pending: [DispatchWorkItem] = []
    func after(_ delay: TimeInterval, _ action: @escaping () -> Void) {
        let item = DispatchWorkItem(block: action)
        pending.append(item)
        DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: item)
    }
    func cancelPending() {
        pending.forEach { $0.cancel() }
        pending = []
    }
    private func celebrate(_ text: String) {
        turtle.breathe()
        turtle.cheer()
        float(text)
        after(1.8) { [weak self] in self?.didReact() }
    }
    /// One heart and a short note that rise a little and fade.
    private func float(_ text: String) {
        guard let layer else { return }
        let label = CATextLayer()
        label.contentsScale = window?.backingScaleFactor ?? 2
        let string = NSMutableAttributedString(string: "♥ ", attributes: [
            .font: NSFont.systemFont(ofSize: 12, weight: .bold), .foregroundColor: NSColor(srgbRed: 1, green: 0.45, blue: 0.56, alpha: 1)])
        string.append(NSAttributedString(string: text, attributes: [
            .font: NSFont.systemFont(ofSize: 12, weight: .semibold), .foregroundColor: dark ? NSColor.white : NSColor(white: 0.25, alpha: 1)]))
        label.string = string
        let size = string.size()
        let width = ceil(size.width) + 2
        let half = width / 2
        let top = turtle.position.y - PetBody.space.height * turtleScale
        label.bounds = CGRect(x: 0, y: 0, width: width, height: ceil(size.height))
        label.position = CGPoint(x: min(max(half + 4, turtle.position.x), max(half + 4, bounds.width - half - 4)), y: top - 8)
        label.opacity = 0
        layer.addSublayer(label)
        let rise = CABasicAnimation(keyPath: "transform.translation.y")
        rise.fromValue = still ? 0 : 8
        rise.toValue = still ? 0 : -6
        let fade = CAKeyframeAnimation(keyPath: "opacity")
        fade.values = [0, 1, 1, 0]
        fade.keyTimes = [0, 0.15, 0.7, 1]
        let group = CAAnimationGroup()
        group.animations = [rise, fade]
        group.duration = 1.8
        for part in [rise, fade] { part.duration = 1.8 }
        group.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
        label.add(group, forKey: "float")
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.8) { label.removeFromSuperlayer() }
    }
}

/// The turtle strolling along the bottom of the page.
final class PetStageView: PetCanvas {
    static let height: CGFloat = 92
    var onTap: ((CGRect) -> Void)?
    private var awake = false
    private var held = false
    private var reacting = false
    private var facing: CGFloat = 1
    private var placed = false
    // Where the pointer took hold, and whether the turtle is off the ground.
    private var grab: (start: CGPoint, offset: CGPoint)?
    private var carried = false
    private var falling = false
    private let snore = CATextLayer()

    override init() {
        super.init()
        snore.string = NSAttributedString(string: "z", attributes: [
            .font: NSFont.systemFont(ofSize: 13, weight: .semibold), .foregroundColor: NSColor.gray])
        snore.bounds = CGRect(x: 0, y: 0, width: 12, height: 17)
        snore.contentsScale = 2
        snore.opacity = 0
        layer?.addSublayer(snore)
        setAccessibilityElement(true)
        setAccessibilityRole(.button)
        turtle.breathe()
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    // Grows a little with each level.
    override var turtleScale: CGFloat { 0.62 + CGFloat((pet?.level ?? 1) - 1) * 0.05 }
    private var margin: CGFloat { 58 * turtleScale }
    private func place(_ x: CGFloat) {
        let x = min(max(margin, x), max(margin, bounds.width - margin))
        quietly {
            turtle.position = CGPoint(x: x, y: bounds.height)
            turtle.setAffineTransform(CGAffineTransform(scaleX: facing * turtleScale, y: turtleScale))
        }
    }
    override func layout() {
        super.layout()
        guard bounds.width > 0, !carried, !falling else { return }
        if !placed { placed = true; place(bounds.width * .random(in: 0.12...0.4)); return }
        if turtle.position.x > bounds.width - margin || turtle.position.y != bounds.height { restart() }
    }
    override func update(_ next: Pet) {
        let level = pet?.level
        super.update(next)
        setAccessibilityLabel("반려거북이 \(next.name) 돌보기")
        if level != next.level, placed, !carried, !falling { place(turtle.position.x) }
    }

    /// `awake` is false while another app is in use; `held` while the care panel is open.
    func set(awake: Bool, held: Bool) {
        guard awake != self.awake || held != self.held else { return }
        self.awake = awake
        self.held = held
        if !reacting, !carried, !falling { restart() }
    }
    private func restart() {
        halt()
        guard awake, !still else { return turtle.stopMoving() }
        turtle.breathe()
        if !held { after(.random(in: 1...2.5)) { [weak self] in self?.wander() } }
    }
    /// Stops where the turtle is seen right now, not where it was heading.
    private func halt() {
        cancelPending()
        let x = turtle.presentation()?.position.x ?? turtle.position.x
        turtle.removeAnimation(forKey: "walk")
        snore.removeAllAnimations()
        quietly { turtle.setAsleep(false) }
        if placed { place(x) }
    }
    override func willReact() { if carried { NSCursor.pop() }; reacting = true; carried = false; falling = false; grab = nil; halt() }
    override func didReact() { reacting = false; restart() }

    private func wander() {
        let hungry = pet?.hungry() ?? false
        let choice = Double.random(in: 0..<1)
        if choice < (hungry ? 0.3 : 0.62) { stroll() }
        else if choice < (hungry ? 0.4 : 0.85) {
            turtle.breathe()
            after(.random(in: 3...7)) { [weak self] in self?.wander() }
        } else { nap() }
    }
    private func stroll() {
        let from = turtle.position.x
        let low = margin, high = max(margin, bounds.width - margin)
        var target = from + .random(in: 70...300) * (Bool.random() ? 1 : -1)
        if target < low || target > high { target = 2 * from - target }
        target = min(max(low, target), high)
        guard abs(target - from) > 20 else { return after(2) { [weak self] in self?.wander() } }
        facing = target > from ? 1 : -1
        place(target)
        turtle.walk()
        let walk = CABasicAnimation(keyPath: "position.x")
        walk.fromValue = from
        walk.toValue = target
        walk.duration = Double(abs(target - from)) / 17
        walk.preferredFrameRateRange = CAFrameRateRange(minimum: 15, maximum: 30, preferred: 30)
        turtle.add(walk, forKey: "walk")
        after(walk.duration) { [weak self] in
            guard let self else { return }
            turtle.breathe()
            after(.random(in: 1.5...4)) { [weak self] in self?.wander() }
        }
    }
    private func nap() {
        turtle.breathe()
        quietly {
            turtle.setAsleep(true)
            snore.position = CGPoint(x: turtle.position.x + facing * 40 * turtleScale, y: bounds.height - 60 * turtleScale)
        }
        let rise = CABasicAnimation(keyPath: "transform.translation.y")
        rise.fromValue = 4; rise.toValue = -14
        let fade = CAKeyframeAnimation(keyPath: "opacity")
        fade.values = [0, 0.9, 0]
        let group = CAAnimationGroup()
        group.animations = [rise, fade]
        group.duration = 2.6
        for part in [rise, fade] { part.duration = 2.6 }
        group.repeatCount = .infinity
        group.preferredFrameRateRange = CAFrameRateRange(minimum: 10, maximum: 20, preferred: 15)
        snore.add(group, forKey: "snore")
        after(.random(in: 9...18)) { [weak self] in
            guard let self else { return }
            snore.removeAllAnimations()
            quietly { self.turtle.setAsleep(false) }
            turtle.breathe()
            after(1.5) { [weak self] in self?.wander() }
        }
    }

    // MARK: Clicks

    private var turtleFrame: CGRect {
        let x = turtle.presentation()?.position.x ?? turtle.position.x
        let size = CGSize(width: PetBody.space.width * turtleScale, height: PetBody.space.height * turtleScale)
        return CGRect(x: x - size.width / 2, y: turtle.position.y - size.height, width: size.width, height: size.height)
    }
    /// Only the turtle itself takes clicks; everything around it reaches the page below.
    override func hitTest(_ point: NSPoint) -> NSView? {
        turtleFrame.contains(convert(point, from: superview)) ? self : nil
    }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func mouseDown(with event: NSEvent) {
        guard !falling, !reacting else { return }
        let point = convert(event.locationInWindow, from: nil)
        let x = turtle.presentation()?.position.x ?? turtle.position.x
        grab = (point, CGPoint(x: x - point.x, y: bounds.height - point.y))
    }
    override func mouseDragged(with event: NSEvent) {
        guard let grab else { return }
        let point = convert(event.locationInWindow, from: nil)
        if !carried {
            guard hypot(point.x - grab.start.x, point.y - grab.start.y) > 4 else { return }
            halt()
            carried = true
            if !still { turtle.dangle() }
            NSCursor.closedHand.push()
        }
        let ceiling = convert(CGPoint(x: 0, y: window?.contentLayoutRect.maxY ?? 0), from: nil).y + PetBody.space.height * turtleScale
        quietly {
            turtle.position = CGPoint(x: min(max(margin, point.x + grab.offset.x), max(margin, bounds.width - margin)),
                                      y: min(bounds.height, max(ceiling, point.y + grab.offset.y)))
        }
    }
    override func mouseUp(with event: NSEvent) {
        guard grab != nil else { return }
        grab = nil
        if carried { drop() }
        else if turtleFrame.contains(convert(event.locationInWindow, from: nil)) { onTap?(turtleFrame) }
    }
    /// Lets go: the turtle falls to the ground below, lands softly and walks on from there.
    private func drop() {
        NSCursor.pop()
        carried = false
        let from = turtle.position.y
        let height = bounds.height - from
        place(turtle.position.x)
        guard !still, height > 1 else { return restart() }
        falling = true
        let fall = CABasicAnimation(keyPath: "position.y")
        fall.fromValue = from
        fall.toValue = bounds.height
        fall.duration = min(0.75, 0.1 + sqrt(Double(height)) / 40)
        fall.timingFunction = CAMediaTimingFunction(name: .easeIn)
        turtle.add(fall, forKey: "fall")
        after(fall.duration) { [weak self] in
            guard let self else { return }
            falling = false
            turtle.breathe()
            turtle.cheer()
            after(1) { [weak self] in self?.restart() }
        }
    }
    override func accessibilityPerformPress() -> Bool { onTap?(turtleFrame); return true }
    override func accessibilityFrame() -> NSRect {
        window?.convertToScreen(convert(turtleFrame, to: nil)) ?? .zero
    }
}
private struct PetStroll: NSViewRepresentable {
    let pet: Pet
    let dark: Bool
    let still: Bool
    let awake: Bool
    let held: Bool
    let onTap: (CGRect) -> Void
    func makeNSView(context: Context) -> PetStageView { PetStageView() }
    func updateNSView(_ view: PetStageView, context: Context) {
        view.dark = dark
        view.still = still
        view.onTap = onTap
        view.update(pet)
        view.set(awake: awake, held: held)
    }
}
struct PetStage: View {
    @EnvironmentObject var store: NotebookStore
    @Environment(\.palette) private var p
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.controlActiveState) private var active
    @ViewState private var caring = false
    @ViewState private var spot = CGRect.zero
    var body: some View {
        PetStroll(pet: store.pet, dark: p.dark, still: reduceMotion, awake: active != .inactive, held: caring) { frame in
            spot = frame
            caring = true
        }
        .frame(height: PetStageView.height)
        .popover(isPresented: $caring, attachmentAnchor: .rect(.rect(spot)), arrowEdge: .top) {
            PetPanel().environmentObject(store).environment(\.palette, p)
        }
    }
}

/// The larger, resting turtle in the care panel.
private final class PetPortraitView: PetCanvas {
    override var turtleScale: CGFloat { 1.15 }
    override func layout() {
        super.layout()
        quietly {
            turtle.position = CGPoint(x: bounds.midX, y: bounds.height - 6)
            turtle.setAffineTransform(CGAffineTransform(scaleX: turtleScale, y: turtleScale))
        }
    }
    override func viewDidMoveToWindow() { if window != nil, !still { turtle.breathe() } }
    override func willReact() { cancelPending() }
}
private struct PetPortrait: NSViewRepresentable {
    let pet: Pet
    let dark: Bool
    let still: Bool
    func makeNSView(context: Context) -> PetPortraitView { PetPortraitView() }
    func updateNSView(_ view: PetPortraitView, context: Context) {
        view.dark = dark
        view.still = still
        view.update(pet)
    }
}
struct PetPanel: View {
    @EnvironmentObject var store: NotebookStore
    @Environment(\.palette) private var p
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @ViewState private var naming = false
    @ViewState private var name = ""
    @FocusState private var nameFocused: Bool
    private var pet: Pet { store.pet }

    var body: some View {
        VStack(spacing: 14) {
            PetPortrait(pet: pet, dark: p.dark, still: reduceMotion)
                .frame(height: 132).accessibilityHidden(true)
            VStack(spacing: 2) {
                if naming {
                    TextField("이름", text: $name).textFieldStyle(.roundedBorder).font(.eong(18))
                        .multilineTextAlignment(.center).frame(width: 150)
                        .focused($nameFocused).onSubmit(rename)
                } else {
                    Button { name = pet.name; naming = true; nameFocused = true } label: {
                        HStack(spacing: 5) {
                            Text(pet.name).font(.eong(20, .semibold))
                            Image(systemName: "pencil").font(.system(size: 12)).foregroundStyle(p.icon)
                        }.contentShape(Rectangle())
                    }.buttonStyle(.plain).help("이름 바꾸기").accessibilityLabel("\(pet.name), 이름 바꾸기")
                }
                Text(pet.title).font(.eong(16, .medium)).foregroundStyle(p.greenText)
            }
            VStack(spacing: 10) {
                meter("친밀감", value: pet.progress, tint: Color(hex: 0xFF7F96),
                      note: pet.nextLevel.map { "\(pet.affection) / \($0)" } ?? "\(pet.affection)")
                meter("배부름", value: pet.fullness() / 100, tint: p.green, note: "\(Int(pet.fullness().rounded()))%")
            }
            HStack(spacing: 8) {
                careButton("먹이 주기", note: pet.full() ? "배불러요" : "\(pet.snacks)개 있어요", icon: "leaf",
                           enabled: pet.snacks > 0 && !pet.full()) { store.pet { $0.feed() } }
                careButton("쓰다듬기", note: pet.strokesLeft() > 0 ? "오늘 \(pet.strokesLeft())번 남음" : "내일 또 만나요", icon: "hand.raised",
                           enabled: pet.strokesLeft() > 0) { store.pet { $0.stroke() } }
            }
            Text("계획이나 목표를 끝내고 일기를 쓰면\n먹이가 생기고 더 친해져요.")
                .font(.eong(15)).foregroundStyle(p.muted).multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(18).frame(width: 290)
        .foregroundStyle(p.text).background(p.card)
        .onDisappear { if naming { rename() } }
    }
    private func rename() {
        naming = false
        let clean = String(name.cleaned.prefix(12))
        if !clean.isEmpty { store.pet { $0.name = clean } }
    }
    private func meter(_ title: String, value: Double, tint: Color, note: String) -> some View {
        VStack(spacing: 5) {
            HStack { Text(title); Spacer(); Text(note).foregroundStyle(p.muted).monospacedDigit() }.font(.eong(15, .medium))
            Capsule().fill(p.control).frame(height: 8)
                .overlay(alignment: .leading) {
                    GeometryReader { area in
                        Capsule().fill(tint).frame(width: value <= 0 ? 0 : max(8, area.size.width * min(1, value)))
                    }
                }
                .animation(.easeInOut(duration: 0.4), value: value)
        }
        .accessibilityElement(children: .ignore).accessibilityLabel(title).accessibilityValue(note)
    }
    private func careButton(_ title: String, note: String, icon: String, enabled: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 3) {
                Label(title, systemImage: icon).font(.eong(16, .semibold))
                Text(note).font(.eong(14)).foregroundStyle(p.muted)
            }
            .frame(maxWidth: .infinity).frame(height: 56)
            .background(p.control, in: .rect(cornerRadius: 8)).contentShape(Rectangle())
        }.buttonStyle(.plain).disabled(!enabled).opacity(enabled ? 1 : 0.55)
    }
}
