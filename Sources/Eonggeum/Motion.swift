import SwiftUI

// Tap animations for the flower and turtle artwork. Every step eases in and out,
// and nothing runs until the artwork is clicked.

private struct TapCountKey: EnvironmentKey { static let defaultValue = 0 }
extension EnvironmentValues {
    /// How many times the enclosing `PlayButtonStyle` button was clicked.
    var tapCount: Int {
        get { self[TapCountKey.self] }
        set { self[TapCountKey.self] = newValue }
    }
}

/// A plain button that plays the artwork inside it on each click.
struct PlayButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View { PlayButtonBody(configuration: configuration) }
}
private struct PlayButtonBody: View {
    let configuration: ButtonStyle.Configuration
    @ViewState private var taps = 0
    var body: some View {
        configuration.label
            .environment(\.tapCount, taps)
            .onChange(of: configuration.isPressed) { _, pressed in if !pressed { taps += 1 } }
    }
}

enum PlayKind { case flower, turtle }

extension View {
    /// Use `tappable` for artwork that is not already inside a `PlayButtonStyle` button.
    func playful(_ kind: PlayKind, tappable: Bool = false) -> some View {
        modifier(Playful(kind: kind, tappable: tappable))
    }
}
private struct Playful: ViewModifier {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.tapCount) private var buttonTaps
    @ViewState private var ownTaps = 0
    let kind: PlayKind
    let tappable: Bool

    func body(content: Content) -> some View {
        let trigger = reduceMotion ? 0 : buttonTaps + ownTaps
        if tappable {
            motion(content, trigger).contentShape(Rectangle()).onTapGesture { ownTaps += 1 }
        } else {
            motion(content, trigger)
        }
    }
    @ViewBuilder private func motion(_ content: Content, _ trigger: Int) -> some View {
        switch kind {
        case .flower: content.modifier(FlowerBoing(trigger: trigger))
        case .turtle: content.modifier(TurtleHop(trigger: trigger))
        }
    }
}

private struct Pose {
    var x: CGFloat = 1
    var y: CGFloat = 1
    var lift: CGFloat = 0
}
private func ease<Value: Animatable>(_ value: Value, _ duration: TimeInterval) -> LinearKeyframe<Value> {
    LinearKeyframe(value, duration: duration, timingCurve: .easeInOut)
}

// Width and height always move in opposite directions and each swing is smaller than
// the last, which is what makes the artwork feel soft.

/// A springy little "boing" in place, without turning.
private struct FlowerBoing: ViewModifier {
    let trigger: Int
    func body(content: Content) -> some View {
        content.keyframeAnimator(initialValue: Pose(), trigger: trigger) { view, pose in
            view.scaleEffect(x: pose.x, y: pose.y)
        } keyframes: { _ in
            KeyframeTrack(\.x) {
                MoveKeyframe(1); ease(1.1, 0.12); ease(0.92, 0.17); ease(1.06, 0.16); ease(0.98, 0.15); ease(1, 0.15)
            }
            KeyframeTrack(\.y) {
                MoveKeyframe(1); ease(0.87, 0.12); ease(1.12, 0.17); ease(0.95, 0.16); ease(1.02, 0.15); ease(1, 0.15)
            }
        }
    }
}
/// A small, calm bob: sinks slightly, lifts a little and settles.
private struct TurtleHop: ViewModifier {
    let trigger: Int
    func body(content: Content) -> some View {
        content.keyframeAnimator(initialValue: Pose(), trigger: trigger) { view, pose in
            view.scaleEffect(x: pose.x, y: pose.y, anchor: .bottom)
                .offset(y: pose.lift)
        } keyframes: { _ in
            KeyframeTrack(\.x) { MoveKeyframe(1); ease(1.05, 0.16); ease(0.97, 0.22); ease(1.03, 0.2); ease(1, 0.22) }
            KeyframeTrack(\.y) { MoveKeyframe(1); ease(0.93, 0.16); ease(1.04, 0.22); ease(0.97, 0.2); ease(1, 0.22) }
            KeyframeTrack(\.lift) { MoveKeyframe(0); ease(0, 0.12); ease(-2.5, 0.22); ease(0, 0.22) }
        }
    }
}
