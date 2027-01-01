import SwiftUI
#if os(iOS)
import UIKit
#endif

// MARK: - Buffered Progress Bar

struct BufferedProgressBar: View {
    let currentTime: TimeInterval
    let duration: TimeInterval
    var accentColor: Color = .white
    let onSeek: (TimeInterval) -> Void
    /// Optional format badge centred between the elapsed and remaining times.
    var badge: String? = nil
    var onBadgeTap: (() -> Void)? = nil
    var onScrubStart: (() -> Void)? = nil
    var onScrubEnd: (() -> Void)? = nil
    var onHitAreaChange: ((CGRect) -> Void)? = nil
    var enableFineScrubbing = true
    var allowClickToSeek = false
    /// While true (track loading, not started), the track pulses like a skeleton.
    var loading = false
    /// Volume uses a unit range, follows the drag continuously and has no timestamps.
    var isVolume = false

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @FocusState private var hasKeyboardFocus: Bool
    @GestureState private var gestureIsActive = false
    @State private var isPressing = false
    @State private var isScrubbing = false
    @State private var isHovered = false
    @State private var scrubTime: TimeInterval = 0
    @State private var scrubDidMove = false
    @State private var anchorX: CGFloat = 0
    @State private var gestureStartY: CGFloat = 0
    @State private var anchorTime: TimeInterval = 0
    @State private var speedMultiplier: Double = 1

    private let hitAreaHeight: CGFloat = 44
    private let touchTrackHeight: CGFloat = 7
    private let desktopTrackHeight: CGFloat = 4
    private let expandedTrackHeight: CGFloat = 13

    private var safeDuration: TimeInterval {
        duration.isFinite && duration > 0 ? duration : 0
    }

    private var safeCurrentTime: TimeInterval {
        guard currentTime.isFinite else { return 0 }
        return min(max(currentTime, 0), safeDuration)
    }

    private var displayTime: TimeInterval {
        isScrubbing ? scrubTime : safeCurrentTime
    }

    /// Expand as soon as the gesture is active, before horizontal movement changes the seek.
    /// Gesture state also guarantees the resting height is restored when touch ends or cancels.
    private var isExpanded: Bool { gestureIsActive || isPressing || isHovered }

    private var restingTrackHeight: CGFloat {
        #if os(macOS)
        desktopTrackHeight
        #else
        touchTrackHeight
        #endif
    }

    private var elapsedLabel: String { formatTime(displayTime) }
    private var remainingLabel: String { "-\(formatTime(max(0, safeDuration - displayTime)))" }

    var body: some View {
        VStack(spacing: 0) {
            GeometryReader { geo in
                let width = geo.size.width
                let trackHeight = isExpanded ? expandedTrackHeight : restingTrackHeight
                let fillWidth = safeDuration > 0 && width > 0
                    ? width * min(max(displayTime / safeDuration, 0), 1)
                    : 0

                ZStack(alignment: .leading) {
                    Capsule()
                        .fill(.white.opacity(isExpanded ? 0.26 : 0.20))
                        .frame(height: trackHeight)
                        .overlay {
                            if loading && !isScrubbing {
                                Capsule()
                                    .fill(accentColor.opacity(0.35))
                                    .shimmering()
                            }
                        }
                        .animation(animation, value: isExpanded)

                    Capsule()
                        .fill(accentColor.opacity(isExpanded ? 1 : 0.86))
                        .frame(height: trackHeight)
                        .animation(animation, value: isExpanded)
                        // The changing fill width is outside the expansion animation, so fast
                        // scrub updates stay immediate while the capsule height springs.
                        .frame(width: fillWidth, alignment: .leading)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .contentShape(Rectangle())
                #if os(iOS)
                .overlay {
                    SeekBarTouchSurface(
                        onTouchDown: { point, width in beginTouch(at: point, width: width) },
                        onTouchMove: { point, width in updateTouch(at: point, width: width) },
                        onTouchUp: { point, width, cancelled in
                            finishTouch(at: point, width: width, cancelled: cancelled)
                        }
                    )
                }
                #else
                .highPriorityGesture(
                    DragGesture(minimumDistance: 0)
                        .updating($gestureIsActive) { _, active, _ in active = true }
                        .onChanged { value in
                            if !isPressing {
                                withAnimation(animation) { isPressing = true }
                            }
                            guard safeDuration > 0, width > 0 else { return }
                            updateScrub(value, width: width)
                        }
                        .onEnded { value in
                            withAnimation(animation) { isPressing = false }
                            guard safeDuration > 0, width > 0 else {
                                endScrub()
                                return
                            }

                            let isClick = abs(value.translation.width) < 3 && abs(value.translation.height) < 3
                            if allowClickToSeek && isClick {
                                scrubTime = clamp(safeDuration * value.startLocation.x / width)
                                onSeek(scrubTime)
                            } else if scrubDidMove {
                                onSeek(clamp(scrubTime))
                            }
                            endScrub()
                        }
                )
                #endif
                #if os(macOS)
                .onHover { isHovered = $0 }
                #endif
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(isVolume ? Text("Volume") : Text("Playback position"))
                .accessibilityValue(isVolume
                    ? Text(displayTime, format: .percent.precision(.fractionLength(0)))
                    : Text("\(elapsedLabel), \(remainingLabel) remaining"))
                .accessibilityAdjustableAction { direction in
                    let step: TimeInterval = isVolume ? 0.05 : 5
                    switch direction {
                    case .increment: onSeek(clamp(displayTime + step))
                    case .decrement: onSeek(clamp(displayTime - step))
                    @unknown default: break
                    }
                }
                .focusable(safeDuration > 0)
                .focused($hasKeyboardFocus)
                .onKeyPress(keys: [.leftArrow, .rightArrow]) { press in
                    guard safeDuration > 0 else { return .ignored }
                    let step: TimeInterval = isVolume ? 0.05 : (press.modifiers.contains(.shift) ? 15 : 5)
                    switch press.key {
                    case .leftArrow: onSeek(clamp(displayTime - step))
                    case .rightArrow: onSeek(clamp(displayTime + step))
                    default: return .ignored
                    }
                    return .handled
                }
            }
            .frame(height: hitAreaHeight)
            .contentShape(Rectangle())
            .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { frame in
                onHitAreaChange?(frame)
            }

            if !isVolume { timeLabels }
        }
        .onChange(of: gestureIsActive) { wasActive, isActive in
            guard wasActive, !isActive else { return }
            withAnimation(animation) { isPressing = false }
            guard isScrubbing else { return }
            // Gesture cancellation still commits the last displayed position and restores the
            // resting presentation instead of leaving the control stuck in scrub mode.
            if scrubDidMove && !isVolume { onSeek(clamp(scrubTime)) }
            endScrub()
        }
    }

    private var timeLabels: some View {
        HStack(spacing: 0) {
            Text(elapsedLabel)
                .frame(maxWidth: .infinity, alignment: .leading)

            Text(remainingLabel)
                .frame(maxWidth: .infinity, alignment: .trailing)
        }
        .font(.caption2.monospacedDigit())
        .foregroundStyle(.white.opacity(0.5))
        .overlay {
            if let badge, !badge.isEmpty {
                if let onBadgeTap {
                    Button(action: onBadgeTap) {
                        Text(badge)
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(.white.opacity(0.72))
                            .padding(.horizontal, 7)
                            .padding(.vertical, 3)
                            .background(.white.opacity(0.10), in: Capsule())
                    }
                    .buttonStyle(.plain)
                } else {
                    Text(badge)
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(.white.opacity(0.55))
                }
            }
        }
        .padding(.top, 2)
    }

    private var animation: Animation {
        #if os(iOS)
        reduceMotion ? AppMotion.content : AppMotion.state
        #else
        reduceMotion ? .easeOut(duration: 0.12) : .spring(response: 0.32, dampingFraction: 0.86)
        #endif
    }

    private func updateScrub(_ value: DragGesture.Value, width: CGFloat) {
        let point = CGPoint(x: value.startLocation.x + value.translation.width,
                            y: value.startLocation.y + value.translation.height)
        if !isScrubbing { beginTouch(at: value.startLocation, width: width) }
        updateTouch(at: point, width: width)
    }

    private func beginTouch(at point: CGPoint, width: CGFloat) {
        withAnimation(animation) { isPressing = true }
        guard safeDuration > 0, width > 0 else { return }

        isScrubbing = true
        scrubTime = safeCurrentTime
        anchorX = point.x
        gestureStartY = point.y
        anchorTime = safeCurrentTime
        speedMultiplier = 1
        scrubDidMove = false
        onScrubStart?()
    }

    private func updateTouch(at point: CGPoint, width: CGFloat) {
        guard isScrubbing, safeDuration > 0, width > 0 else { return }
        if abs(point.x - (isScrubbing ? anchorX : point.x)) > 0.5 { scrubDidMove = true }

        let multiplier = enableFineScrubbing && !isVolume ? fineScrubMultiplier(for: abs(point.y - gestureStartY)) : 1
        if multiplier != speedMultiplier {
            // Re-anchor at the exact displayed position when a speed tier changes, so crossing
            // a threshold never causes the playhead to jump.
            anchorX = point.x
            anchorTime = scrubTime
            speedMultiplier = multiplier
        }

        let deltaX = point.x - anchorX
        let deltaTime = (Double(deltaX / width) * safeDuration) * speedMultiplier
        let next = clamp(anchorTime + deltaTime)
        if isVolume && next != scrubTime { onSeek(next) }
        scrubTime = next
    }

    private func finishTouch(at point: CGPoint, width: CGFloat, cancelled: Bool) {
        if !cancelled { updateTouch(at: point, width: width) }
        if safeDuration > 0 && !isVolume {
            if !cancelled, allowClickToSeek, !scrubDidMove, width > 0 {
                scrubTime = clamp(safeDuration * point.x / width)
                onSeek(scrubTime)
            } else if scrubDidMove {
                onSeek(clamp(scrubTime))
            }
        }
        withAnimation(animation) { isPressing = false }
        endScrub()
    }

    private func fineScrubMultiplier(for verticalDistance: CGFloat) -> Double {
        switch verticalDistance {
        case ..<60: 1
        case ..<130: 0.5
        case ..<220: 0.25
        default: 0.1
        }
    }

    private func endScrub() {
        guard isScrubbing else { return }
        isScrubbing = false
        scrubDidMove = false
        speedMultiplier = 1
        onScrubEnd?()
    }

    private func clamp(_ time: TimeInterval) -> TimeInterval {
        guard time.isFinite else { return 0 }
        return min(max(time, 0), safeDuration)
    }

    private func formatTime(_ time: TimeInterval) -> String {
        guard time.isFinite, safeDuration > 0 else {
            return safeDuration >= 3600 ? "0:00:00" : "0:00"
        }
        let total = Int(max(0, time))
        if safeDuration >= 3600 {
            return String(format: "%d:%02d:%02d", total / 3600, (total % 3600) / 60, total % 60)
        }
        return String(format: "%d:%02d", total / 60, total % 60)
    }
}

#if os(iOS)
/// Transparent hit surface that reports UIKit touch-down immediately, without waiting for a
/// SwiftUI drag or long-press recognizer to win gesture arbitration.
private struct SeekBarTouchSurface: UIViewRepresentable {
    let onTouchDown: (CGPoint, CGFloat) -> Void
    let onTouchMove: (CGPoint, CGFloat) -> Void
    let onTouchUp: (CGPoint, CGFloat, Bool) -> Void

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeUIView(context: Context) -> UIView {
        let view = UIView()
        view.backgroundColor = .clear
        let touch = ImmediateTouchGestureRecognizer(target: context.coordinator,
                                                    action: #selector(Coordinator.handleTouch(_:)))
        // Claim the touch before a parent pan can turn fine scrubbing into dismissal.
        touch.delaysTouchesBegan = false
        touch.delaysTouchesEnded = false
        view.addGestureRecognizer(touch)
        return view
    }

    func updateUIView(_ view: UIView, context: Context) {
        context.coordinator.onTouchDown = onTouchDown
        context.coordinator.onTouchMove = onTouchMove
        context.coordinator.onTouchUp = onTouchUp
    }

    @MainActor
    final class Coordinator: NSObject {
        var onTouchDown: ((CGPoint, CGFloat) -> Void)?
        var onTouchMove: ((CGPoint, CGFloat) -> Void)?
        var onTouchUp: ((CGPoint, CGFloat, Bool) -> Void)?

        @objc func handleTouch(_ recognizer: ImmediateTouchGestureRecognizer) {
            guard let view = recognizer.view else { return }
            let point = recognizer.location(in: view)
            switch recognizer.state {
            case .began: onTouchDown?(point, view.bounds.width)
            case .changed: onTouchMove?(point, view.bounds.width)
            case .ended: onTouchUp?(point, view.bounds.width, false)
            case .cancelled, .failed: onTouchUp?(point, view.bounds.width, true)
            default: break
            }
        }
    }

    final class ImmediateTouchGestureRecognizer: UIGestureRecognizer {
        override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
            guard touches.count == 1 else {
                state = .failed
                return
            }
            state = .began
        }

        override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
            state = .changed
        }

        override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
            state = .ended
        }

        override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
            state = .cancelled
        }

    }
}
#endif
