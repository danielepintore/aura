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
        motion.displayed = 0.75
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
}
