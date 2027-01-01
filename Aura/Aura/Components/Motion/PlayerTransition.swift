import SwiftUI

enum PlayerPart: Hashable {
    case surface, artwork, title, play, next
}

enum PlayerGeometry {
    static func progress(from start: CGFloat, translation: CGFloat, travel: CGFloat) -> CGFloat {
        guard travel > 0 else { return start }
        return min(1, max(0, start - translation / travel))
    }

    static func shouldExpand(progress: CGFloat, velocity: CGFloat, travel: CGFloat) -> Bool {
        // Project a short distance so a decisive flick can reverse a partial drag.
        self.progress(from: progress, translation: velocity * 0.18, travel: travel) >= 0.5
    }

    static func interpolate(_ a: CGRect, _ b: CGRect, progress t: CGFloat) -> CGRect {
        CGRect(x: a.minX + (b.minX - a.minX) * t, y: a.minY + (b.minY - a.minY) * t,
               width: a.width + (b.width - a.width) * t, height: a.height + (b.height - a.height) * t)
    }
}

/// One instance per window. Playback continues to own the presentation request;
/// the visual surface outlives that request until the closing spring has finished.
@MainActor @Observable
final class PlayerTransitionCoordinator {
    var compact: [PlayerPart: CGRect] = [:]
    var bounds = CGRect.zero
    var hasArtwork = false
    var reduced = false
    private(set) var mounted = false
    private(set) var ready = false
    private(set) var draggingFromMini: Bool?
    private(set) var progress: CGFloat = 0
    @ObservationIgnored var displayed: CGFloat = 0
    @ObservationIgnored private var start: CGFloat = 0
    @ObservationIgnored private var generation = 0
    @ObservationIgnored private var target = false
    @ObservationIgnored private var pendingVelocity: CGFloat = 0
    @ObservationIgnored private var navigation: (@MainActor (AudioPlayer) -> Void)?
    var wantsExpansion: Bool { target }

    func dismiss(_ player: AudioPlayer, then action: @escaping @MainActor (AudioPlayer) -> Void) {
        navigation = action
        player.isShowingNowPlaying = false
    }

    func finishNavigation(_ player: AudioPlayer) {
        let action = navigation
        navigation = nil
        action?(player)
    }

    var source: CGRect? {
        guard !reduced, let frame = compact[.surface], !frame.isEmpty,
              bounds.intersects(frame), let art = compact[.artwork], frame.intersects(art) else { return nil }
        return frame
    }

    private var travel: CGFloat {
        // A mini-player swipe can arrive before the full-screen host's first layout.
        if bounds.isEmpty { return max(1, compact[.surface]?.minY ?? 1) }
        return max(1, (source?.minY ?? bounds.maxY) - bounds.minY)
    }

    func request(_ expanded: Bool) {
        guard target != expanded else { return }
        target = expanded
        if expanded {
            navigation = nil
            mounted = true
        }
        guard draggingFromMini == nil else { return }
        settle(expanded)
    }

    func playbackEnded() {
        generation += 1
        draggingFromMini = nil
        navigation = nil
        reset()
    }

    func appeared() {
        guard mounted, !ready else { return }
        ready = true
        if draggingFromMini == nil { settle(target, velocity: pendingVelocity) }
    }

    func drag(_ translation: CGFloat, fromMini: Bool) {
        if draggingFromMini == nil {
            guard fromMini ? translation < 0 : (translation > 0 || displayed < 1) else { return }
            generation += 1
            start = displayed
            draggingFromMini = fromMini
            mounted = true
        }
        guard draggingFromMini == fromMini else { return }
        progress = PlayerGeometry.progress(from: start, translation: translation, travel: travel)
        displayed = progress
    }

    func release(fromMini: Bool, velocity: CGFloat, cancelled: Bool = false) {
        guard draggingFromMini == fromMini else { return }
        draggingFromMini = nil
        let expanded = cancelled ? !fromMini : PlayerGeometry.shouldExpand(
            progress: progress, velocity: velocity, travel: travel)
        target = expanded
        if expanded { navigation = nil }
        settle(expanded, velocity: cancelled ? 0 : velocity, recovering: expanded != fromMini)
    }

    private func settle(_ expanded: Bool, velocity: CGFloat = 0, recovering: Bool = false) {
        generation += 1
        let token = generation
        pendingVelocity = velocity
        guard ready else {
            if !expanded { reset() }
            return
        }
        let distance = (expanded ? 1 : 0) - displayed
        let speed = abs(distance) > 0.01 ? -velocity / (travel * distance) : 0
        let animation = source == nil ? AppMotion.content : AppMotion.settle(
            velocity: Double(speed), recovering: recovering)
        withAnimation(animation, completionCriteria: .removed) {
            progress = expanded ? 1 : 0
        } completion: { [weak self] in
            guard let self, self.generation == token else { return }
            self.displayed = expanded ? 1 : 0
            if !expanded { self.reset() }
        }
    }

    private func reset() {
        target = false
        hasArtwork = false
        bounds = .zero
        mounted = false
        ready = false
        progress = 0
        displayed = 0
        pendingVelocity = 0
    }
}

private struct CompactFrame: ViewModifier {
    @Environment(PlayerTransitionCoordinator.self) private var motion
    let part: PlayerPart
    @State private var lastFrame = CGRect.null

    func body(content: Content) -> some View {
        content.onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { frame in
            lastFrame = frame
            motion.compact[part] = frame
        }
        .onDisappear {
            if motion.compact[part] == lastFrame { motion.compact[part] = nil }
        }
    }
}

/// Measure the untransformed layout outside the visual modifiers. Only these
/// small leaves observe drag progress; the lyrics and navigation trees stay put.
private struct ExpandedFrame: ViewModifier {
    @Environment(PlayerTransitionCoordinator.self) private var motion
    @State private var frame = CGRect.zero
    let part: PlayerPart

    func body(content: Content) -> some View {
        let source = motion.source == nil ? nil : motion.compact[part]
        let origin = source ?? frame
        let remaining = source == nil || frame.isEmpty ? 0 : 1 - motion.progress
        let ratio = origin.height / max(frame.height, 1)
        let dx = part == .title ? origin.minX - frame.minX : origin.midX - frame.midX
        ZStack {
            content
                .scaleEffect(1 + (ratio - 1) * remaining, anchor: part == .title ? .leading : .center)
                .offset(x: dx * remaining, y: (origin.midY - frame.midY) * remaining)
                .opacity(source == nil && motion.source != nil ? motion.progress : 1)
        }
        .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { rect in
            frame = rect
            if part == .artwork, !rect.isEmpty { motion.hasArtwork = true }
        }
    }
}

private struct SecondaryPlayerContent: ViewModifier {
    @Environment(PlayerTransitionCoordinator.self) private var motion
    func body(content: Content) -> some View {
        content.opacity(motion.source == nil ? 1 : motion.progress)
    }
}

extension View {
    func compactFrame(_ part: PlayerPart) -> some View { modifier(CompactFrame(part: part)) }
    func expandedFrame(_ part: PlayerPart) -> some View { modifier(ExpandedFrame(part: part)) }
    func playerSecondary() -> some View { modifier(SecondaryPlayerContent()) }
}

/// Clip the fixed full-screen layout instead of resizing the navigation stack
/// and recomputing its safe areas on each frame of the gesture.
private struct PlayerClip: Shape {
    let source: CGRect?
    let progress: CGFloat

    func path(in rect: CGRect) -> Path {
        guard let source else { return Path(rect) }
        let t = min(1, max(0, progress))
        let frame = PlayerGeometry.interpolate(source, rect, progress: t)
        let radius = min(frame.height / 2, 48, (1 - t) * 180)
        return RoundedRectangle(cornerRadius: radius, style: .continuous).path(in: frame)
    }
}

private struct PlayerSurface: ViewModifier, Animatable {
    var progress: CGFloat
    let source: CGRect?
    let motion: PlayerTransitionCoordinator
    var animatableData: CGFloat {
        get { progress }
        set { progress = newValue }
    }

    func body(content: Content) -> some View {
        content
            .clipShape(PlayerClip(source: source, progress: progress))
            .opacity(source == nil ? progress : 1)
            .onChange(of: progress) { _, value in motion.displayed = value }
    }
}

private struct PlayerPresentation: ViewModifier {
    @Environment(PlayerTransitionCoordinator.self) private var motion

    func body(content: Content) -> some View {
        let local = motion.source?.offsetBy(dx: -motion.bounds.minX, dy: -motion.bounds.minY)
        content
            .modifier(PlayerSurface(progress: motion.progress, source: local, motion: motion))
            .opacity(motion.ready ? 1 : 0)
            .allowsHitTesting(motion.draggingFromMini != true)
            .accessibilityAddTraits(.isModal)
            .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { motion.bounds = $0 }
            .onChange(of: motion.hasArtwork && !motion.bounds.isEmpty) { _, measured in
                if measured { motion.appeared() }
            }
            .ignoresSafeArea()
    }
}

struct PlayerTransitionHost: ViewModifier {
    @Environment(AudioPlayer.self) private var player
    @Environment(\.accessibilityReduceMotion) private var reduced
    @State private var motion = PlayerTransitionCoordinator()
    let onDismiss: () -> Void

    func body(content: Content) -> some View {
        content
            .accessibilityHidden(motion.mounted)
            .overlay {
                if motion.mounted {
                    NowPlayingView()
                        .duoPreview()
                        .modifier(PlayerPresentation())
                        .transition(.identity)
                }
            }
            .environment(motion)
            .onChange(of: reduced, initial: true) { _, value in motion.reduced = value }
            .onChange(of: player.isShowingNowPlaying && player.currentSong != nil, initial: true) { _, value in
                motion.request(value)
            }
            .onChange(of: motion.mounted) { _, mounted in
                if !mounted {
                    player.isShowingNowPlaying = false
                    motion.finishNavigation(player)
                    onDismiss()
                }
            }
            .onChange(of: player.currentSong == nil) { _, empty in
                if empty {
                    motion.playbackEnded()
                    player.isShowingNowPlaying = false
                }
            }
    }
}
