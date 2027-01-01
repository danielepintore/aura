import SwiftUI

enum AppMotion {
    static let state = Animation.snappy(duration: 0.24, extraBounce: 0)
    static let content = Animation.easeInOut(duration: 0.2)
    static let background = Animation.smooth(duration: 0.42)
    static let layout = Animation.smooth(duration: 0.36)
    static let recovery = Animation.spring(duration: 0.32, bounce: 0)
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
