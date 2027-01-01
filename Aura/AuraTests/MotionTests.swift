import Foundation
import Testing
@testable import Aura

@Suite("Player motion")
struct MotionTests {
    @Test("The same drag distance reverses an opening gesture")
    func reversible() {
        let progress = PlayerGeometry.progress(from: 0, translation: -180, travel: 720)
        #expect(progress == 0.25)
        #expect(PlayerGeometry.progress(from: progress, translation: 180, travel: 720) == 0)
        #expect(PlayerGeometry.progress(from: 1, translation: -10, travel: 720) == 1)
        #expect(PlayerGeometry.progress(from: 0.4, translation: 100, travel: 0) == 0.4)
    }

    @Test("Velocity can reverse a partial gesture in either direction")
    func release() {
        #expect(PlayerGeometry.shouldExpand(progress: 0.65, velocity: 0, travel: 700))
        #expect(!PlayerGeometry.shouldExpand(progress: 0.65, velocity: 900, travel: 700))
        #expect(PlayerGeometry.shouldExpand(progress: 0.35, velocity: -900, travel: 700))
        #expect(!PlayerGeometry.shouldExpand(progress: 0.35, velocity: 0, travel: 700))
    }

    @Test("The mask follows both measured endpoints")
    func geometry() {
        let compact = CGRect(x: 24, y: 680, width: 342, height: 48)
        let expanded = CGRect(x: 0, y: 0, width: 390, height: 844)
        #expect(PlayerGeometry.interpolate(compact, expanded, progress: 0) == compact)
        #expect(PlayerGeometry.interpolate(compact, expanded, progress: 1) == expanded)
        #expect(PlayerGeometry.interpolate(compact, expanded, progress: 0.5)
                == CGRect(x: 12, y: 340, width: 366, height: 446))
    }

    @Test("Missing, offscreen and reduced-motion sources use a fade")
    @MainActor func fallback() {
        let motion = PlayerTransitionCoordinator()
        motion.bounds = CGRect(x: 0, y: 0, width: 400, height: 800)
        motion.compact[.surface] = CGRect(x: 20, y: 700, width: 360, height: 48)
        #expect(motion.source == nil)
        motion.compact[.artwork] = CGRect(x: 32, y: 708, width: 32, height: 32)
        #expect(motion.source != nil)
        motion.reduced = true
        #expect(motion.source == nil)
        motion.reduced = false
        motion.bounds = CGRect(x: 0, y: 0, width: 800, height: 400)
        #expect(motion.source == nil)
    }

    @Test("Cancelling before layout does not leave a player mounted")
    @MainActor func earlyCancellation() {
        let motion = PlayerTransitionCoordinator()
        motion.compact[.surface] = CGRect(x: 20, y: 700, width: 360, height: 48)
        motion.drag(-175, fromMini: true)
        #expect(motion.progress == 0.25)
        motion.release(fromMini: true, velocity: -2000, cancelled: true)
        #expect(!motion.mounted)
        #expect(!motion.wantsExpansion)
        motion.appeared()
        #expect(!motion.ready)
    }

    @Test("Interruptions resume from the displayed position and ignore a second recognizer")
    @MainActor func interrupted() {
        let motion = PlayerTransitionCoordinator()
        motion.bounds = CGRect(x: 0, y: 0, width: 400, height: 800)
        motion.request(true)
        motion.drag(-600, fromMini: true)
        motion.release(fromMini: true, velocity: 0)
        motion.drag(200, fromMini: false)
        motion.drag(-400, fromMini: true)
        #expect(motion.progress == 0.5)
        motion.release(fromMini: false, velocity: 1000, cancelled: true)
        #expect(motion.wantsExpansion)
    }

    @Test("Ending playback during a gesture clears the presentation")
    @MainActor func playbackEnds() {
        let motion = PlayerTransitionCoordinator()
        motion.request(true)
        motion.drag(120, fromMini: false)
        motion.playbackEnded()
        motion.release(fromMini: false, velocity: -1200)
        #expect(!motion.mounted)
        #expect(motion.draggingFromMini == nil)
        #expect(!motion.wantsExpansion)
    }

    @Test("A rendered cover alone cannot hand off the compact player")
    @MainActor func handoff() {
        let motion = PlayerTransitionCoordinator()
        motion.bounds = CGRect(x: 0, y: 0, width: 400, height: 800)
        motion.compact = [
            .surface: CGRect(x: 20, y: 700, width: 360, height: 48),
            .artwork: CGRect(x: 32, y: 708, width: 32, height: 32),
            .title: CGRect(x: 74, y: 708, width: 190, height: 32)
        ]
        motion.drag(-350, fromMini: true)
        motion.expanded[.artwork] = CGRect(x: 40, y: 94, width: 320, height: 320)
        motion.appeared()
        #expect(!motion.ready)
        motion.expanded[.title] = CGRect(x: 40, y: 450, width: 230, height: 52)
        motion.expanded[.play] = CGRect(x: 175, y: 600, width: 50, height: 50)
        motion.expanded[.next] = .null
        #expect(!motion.measured)
        motion.expanded[.next] = CGRect(x: 270, y: 610, width: 30, height: 30)
        motion.appeared()
        #expect(motion.ready)
        #expect(motion.progress == 0.5)
        let source = motion.source
        motion.compact.removeAll()
        #expect(motion.source == source)
        #expect(motion.origin[.artwork]?.width == 32)
        motion.drag(0, fromMini: true)
        motion.release(fromMini: true, velocity: 0, cancelled: true)
        #expect(!motion.mounted)
        #expect(motion.origin.isEmpty)
    }

    @Test("Artwork moves independently of the supporting page")
    func artAlignment() {
        let bounds = CGRect(x: 0, y: 0, width: 384, height: 848)
        let album = CGRect(x: 62, y: 125, width: 260, height: 260)
        let artist = CGRect(x: 0, y: 0, width: 384, height: 389)
        let start = CGRect(x: 0, y: 232, width: 384, height: 384)
        for hero in [album, artist] {
            #expect(ArtworkGeometry.rect(in: bounds, hero: hero, progress: 0) == start)
            #expect(ArtworkGeometry.rect(in: bounds, hero: hero, progress: 1) == hero)
        }
        #expect(ArtworkGeometry.supportingOpacity(0) == 0)
        #expect(ArtworkGeometry.supportingOpacity(0.5) < 0.5)
        #expect(ArtworkGeometry.supportingOpacity(1) == 1)
    }
}
