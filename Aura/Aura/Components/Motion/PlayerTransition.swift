import SwiftUI
import UIKit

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

    static func secondary(_ t: CGFloat) -> CGFloat { t * t * (3 - 2 * t) }

    static func valid(_ frame: CGRect?) -> Bool {
        guard let frame else { return false }
        return !frame.isEmpty && !frame.isInfinite && frame.midX.isFinite && frame.midY.isFinite
    }
}

/// One display link for the surface and all of its children. The coordinator's
/// progress is the *rendered* position, including while a spring is settling.
@MainActor
private final class PlayerSpringDriver: NSObject {
    weak var owner: PlayerTransitionCoordinator?
    private var link: CADisplayLink?
    private let spring: Spring
    private let start: CGFloat
    private let end: CGFloat
    private let velocity: CGFloat
    private let began = CACurrentMediaTime()

    init(owner: PlayerTransitionCoordinator, end: CGFloat, velocity: CGFloat, recovering: Bool) {
        self.owner = owner
        start = owner.progress
        self.end = end
        self.velocity = velocity
        spring = AppMotion.playerSpring(recovering: recovering)
        super.init()
        let link = CADisplayLink(target: self, selector: #selector(step(_:)))
        self.link = link
        link.add(to: .main, forMode: .common)
    }

    func stop() {
        link?.invalidate()
        link = nil
    }

    @objc private func step(_ link: CADisplayLink) {
        guard let owner else { stop(); return }
        let time = max(0, link.targetTimestamp - began)
        let value = spring.value(fromValue: start, toValue: end, initialVelocity: velocity, time: time)
        let finished = time >= spring.settlingDuration || abs(value - end) < 0.0005
        if finished { stop() }
        owner.render(finished ? end : value, finished: finished)
    }
}

/// One instance per window. Playback continues to own the presentation request;
/// the visual surface outlives that request until the closing spring has finished.
@MainActor @Observable
final class PlayerTransitionCoordinator {
    var compact: [PlayerPart: CGRect] = [:]
    var bounds = CGRect.zero
    var expanded: [PlayerPart: CGRect] = [:]
    private(set) var origin: [PlayerPart: CGRect] = [:]
    var reduced = false
    private(set) var mounted = false
    private(set) var ready = false
    private(set) var draggingFromMini: Bool?
    private(set) var progress: CGFloat = 0
    @ObservationIgnored private var driver: PlayerSpringDriver?
    @ObservationIgnored private var start: CGFloat = 0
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
        let frames = ready ? origin : compact
        guard !reduced, let frame = frames[.surface], PlayerGeometry.valid(frame),
              bounds.intersects(frame), let art = frames[.artwork], frame.intersects(art) else { return nil }
        return frame
    }

    var measured: Bool {
        guard PlayerGeometry.valid(bounds) else { return false }
        return PlayerGeometry.valid(expanded[.artwork]) && PlayerGeometry.valid(expanded[.title])
            && PlayerGeometry.valid(expanded[.play]) && PlayerGeometry.valid(expanded[.next])
    }

    private func captureSource() {
        origin = compact
        if !PlayerGeometry.valid(origin[.title]) { origin = [:] }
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
        draggingFromMini = nil
        navigation = nil
        reset()
    }

    func appeared() {
        guard mounted, !ready, measured else { return }
        captureSource()
        ready = true
        if draggingFromMini == nil { settle(target, velocity: pendingVelocity) }
    }

    func drag(_ translation: CGFloat, fromMini: Bool) {
        if draggingFromMini == nil {
            guard fromMini ? translation < 0 : (translation > 0 || progress < 1) else { return }
            if !fromMini && progress == 1 { captureSource() }
            driver?.stop()
            driver = nil
            start = progress
            draggingFromMini = fromMini
            mounted = true
        }
        guard draggingFromMini == fromMini else { return }
        render(PlayerGeometry.progress(from: start, translation: translation, travel: travel), finished: false)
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
        driver?.stop()
        driver = nil
        pendingVelocity = velocity
        guard ready else {
            if !expanded { reset() }
            return
        }
        if !expanded && progress == 1 { captureSource() }
        let end: CGFloat = expanded ? 1 : 0
        let distance = end - progress
        guard abs(distance) > 0.0005 else { render(end, finished: true); return }
        let speed = min(5, max(0, -velocity / (travel * distance))) * distance
        driver = PlayerSpringDriver(owner: self, end: end, velocity: speed, recovering: recovering)
    }

    fileprivate func render(_ value: CGFloat, finished: Bool) {
        var transaction = Transaction(animation: nil)
        transaction.disablesAnimations = true
        withTransaction(transaction) {
            progress = min(1, max(0, value))
            if finished {
                driver = nil
                if !target { reset() }
            }
        }
    }

    private func reset() {
        target = false
        driver?.stop()
        driver = nil
        origin = [:]
        expanded = [:]
        bounds = .zero
        mounted = false
        ready = false
        progress = 0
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
    @State private var localSize = CGSize.zero
    let part: PlayerPart
    let active: Bool

    private struct Measurement: Equatable {
        var rect: CGRect
        var size: CGSize
    }

    func body(content: Content) -> some View {
        // Always subscribe to progress, including the first layout pass before
        // the compact frame and expanded geometry are associated.
        let progress = motion.progress
        let source = motion.source == nil || !active ? nil : motion.origin[part]
        let origin = source ?? frame
        let remaining = source == nil || frame.isEmpty ? 0 : 1 - progress
        let ratio = origin.height / max(frame.height, 1)
        let dx = part == .title ? origin.minX - frame.minX : origin.midX - frame.midX
        // The fitted player and paused cover already have ancestor transforms.
        // Convert the window-space displacement back to local points.
        let x = dx * localSize.width / max(frame.width, 1)
        let y = (origin.midY - frame.midY) * localSize.height / max(frame.height, 1)
        ZStack {
            content
                .scaleEffect(1 + (ratio - 1) * remaining, anchor: part == .title ? .leading : .center)
                .offset(x: x * remaining, y: y * remaining)
                .opacity(source == nil && motion.source != nil ? PlayerGeometry.secondary(progress) : 1)
        }
        .onGeometryChange(for: Measurement.self) {
            Measurement(rect: $0.frame(in: .global), size: $0.size)
        } action: { measurement in
            frame = measurement.rect
            localSize = measurement.size
            if active { motion.expanded[part] = measurement.rect }
        }
    }
}

private struct SecondaryPlayerContent: ViewModifier {
    @Environment(PlayerTransitionCoordinator.self) private var motion
    func body(content: Content) -> some View {
        let progress = motion.progress
        content.opacity(motion.source == nil ? 1 : PlayerGeometry.secondary(progress))
    }
}

extension View {
    func compactFrame(_ part: PlayerPart) -> some View { modifier(CompactFrame(part: part)) }
    func expandedFrame(_ part: PlayerPart, active: Bool = true) -> some View {
        modifier(ExpandedFrame(part: part, active: active))
    }
    func playerSecondary() -> some View { modifier(SecondaryPlayerContent()) }
}

private struct PlayerPresentation: ViewModifier {
    @Environment(PlayerTransitionCoordinator.self) private var motion

    func body(content: Content) -> some View {
        content
            .opacity(motion.ready || motion.progress == 1 ? 1 : 1)
            .allowsHitTesting(motion.draggingFromMini != true)
            .accessibilityAddTraits(.isModal)
            .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { motion.bounds = $0 }
            .onChange(of: motion.measured) { _, measured in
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

            .fullScreenCover(isPresented: Binding(get: { player.isShowingNowPlaying }, set: { player.isShowingNowPlaying = $0 }), onDismiss: {
                player.isShowingNowPlaying = false
                motion.finishNavigation(player)
                onDismiss()
            }) {
                NowPlayingView()
                    .duoPreview()
                    .modifier(PlayerPresentation())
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
