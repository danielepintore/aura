import SwiftUI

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
    var enableFineScrubbing = true
    var allowClickToSeek = false
    /// While true (track loading, not started), the track pulses like a skeleton.
    var loading = false

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @FocusState private var hasKeyboardFocus: Bool
    @GestureState private var gestureIsActive = false
    @State private var isPressing = false
    @State private var isScrubbing = false
    @State private var isHovered = false
    @State private var scrubTime: TimeInterval = 0
    @State private var scrubDidMove = false
    @State private var anchorX: CGFloat = 0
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
                #if os(macOS)
                .onHover { isHovered = $0 }
                #endif
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("Playback position")
                .accessibilityValue("\(elapsedLabel), \(remainingLabel) remaining")
                .accessibilityAdjustableAction { direction in
                    let step: TimeInterval = 5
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
                    let step: TimeInterval = press.modifiers.contains(.shift) ? 15 : 5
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
        .onChange(of: gestureIsActive) { wasActive, isActive in
            guard wasActive, !isActive else { return }
            withAnimation(animation) { isPressing = false }
            guard isScrubbing else { return }
            // Gesture cancellation still commits the last displayed position and restores the
            // resting presentation instead of leaving the control stuck in scrub mode.
            if scrubDidMove { onSeek(clamp(scrubTime)) }
            endScrub()
        }
    }

    private var animation: Animation {
        reduceMotion ? .easeOut(duration: 0.12) : .spring(response: 0.32, dampingFraction: 0.86)
    }

    private func updateScrub(_ value: DragGesture.Value, width: CGFloat) {
        let currentX = value.startLocation.x + value.translation.width

        if !isScrubbing {
            isScrubbing = true
            scrubTime = safeCurrentTime
            anchorX = value.startLocation.x
            anchorTime = safeCurrentTime
            speedMultiplier = 1
            scrubDidMove = false
            onScrubStart?()
        }

        if abs(value.translation.width) > 0.5 { scrubDidMove = true }
        let multiplier = enableFineScrubbing ? fineScrubMultiplier(for: abs(value.translation.height)) : 1
        if multiplier != speedMultiplier {
            // Re-anchor at the exact displayed position when a speed tier changes, so crossing
            // a threshold never causes the playhead to jump.
            anchorX = currentX
            anchorTime = scrubTime
            speedMultiplier = multiplier
        }

        let deltaX = currentX - anchorX
        let deltaTime = (Double(deltaX / width) * safeDuration) * speedMultiplier
        scrubTime = clamp(anchorTime + deltaTime)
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
