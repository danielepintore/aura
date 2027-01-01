import SwiftUI

enum AppMotion {
    static let press = Animation.snappy(duration: 0.16, extraBounce: 0)
    static let state = Animation.snappy(duration: 0.24, extraBounce: 0)
    static let content = Animation.easeInOut(duration: 0.2)
    static let background = Animation.smooth(duration: 0.42)
    static let layout = Animation.smooth(duration: 0.36)
    static let recovery = Animation.spring(duration: 0.32, bounce: 0)

    static func settle(velocity: Double, recovering: Bool) -> Animation {
        .interpolatingSpring(duration: recovering ? 0.32 : 0.46, bounce: 0,
                             initialVelocity: min(5, max(0, velocity)))
    }
}

struct MotionPressStyle: ButtonStyle {
    @Environment(\.accessibilityReduceMotion) private var reduced

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .opacity(configuration.isPressed ? 0.82 : 1)
            .scaleEffect(configuration.isPressed && !reduced ? 0.975 : 1)
            .animation(reduced ? nil : AppMotion.press, value: configuration.isPressed)
    }
}

private struct PlaybackSymbol<Value: Equatable>: ViewModifier {
    let value: Value
    @Environment(\.accessibilityReduceMotion) private var reduced

    func body(content: Content) -> some View {
        content
            .contentTransition(reduced ? .opacity : .symbolEffect(.replace))
            .animation(reduced ? AppMotion.content : AppMotion.state, value: value)
    }
}

extension View {
    func playbackSymbol<Value: Equatable>(_ value: Value) -> some View {
        modifier(PlaybackSymbol(value: value))
    }
}
