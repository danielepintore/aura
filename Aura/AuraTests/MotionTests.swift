import CoreGraphics
import Testing
@testable import Aura

@MainActor
@Suite("Now Playing interactions", .serialized)
struct MotionTests {
    @Test("A long pull or a decisive downward flick dismisses the player")
    func swipeDown() {
        let pull = CGSize(width: 8, height: 120)
        #expect(NowPlayingView.shouldDismiss(translation: pull, projected: pull, height: 800))
        #expect(NowPlayingView.shouldDismiss(translation: CGSize(width: 4, height: 32),
                                             projected: pull, height: 800))
    }

    @Test("Track swipes, short pulls and upward reversals keep the player open")
    func cancelledSwipe() {
        let short = CGSize(width: 0, height: 35)
        let sideways = CGSize(width: 180, height: 110)
        #expect(!NowPlayingView.shouldDismiss(translation: sideways, projected: sideways, height: 800))
        #expect(!NowPlayingView.shouldDismiss(translation: short, projected: short, height: 800))
        #expect(!NowPlayingView.shouldDismiss(translation: CGSize(width: 0, height: 130),
                                              projected: short, height: 800))
    }

    @Test("The first tap dismisses the cover; navigation runs once after dismissal")
    func repeatedTap() {
        let player = AudioPlayer.shared
        let original = player.isShowingNowPlaying
        defer { player.isShowingNowPlaying = original }
        let links = PlayerLinks()
        var actions: [String] = []
        player.isShowingNowPlaying = true
        links.dismiss(player) { _ in actions.append("album") }
        links.dismiss(player) { _ in actions.append("artist") }
        #expect(!player.isShowingNowPlaying)
        #expect(actions.isEmpty)
        links.finishDismissal(player)
        links.finishDismissal(player)
        #expect(actions == ["album"])
    }

    @Test("Reopening discards a stale dismissal action")
    func reopen() {
        let player = AudioPlayer.shared
        let original = player.isShowingNowPlaying
        defer { player.isShowingNowPlaying = original }
        let links = PlayerLinks()
        var navigated = false
        player.isShowingNowPlaying = true
        links.dismiss(player) { _ in navigated = true }
        player.isShowingNowPlaying = true
        links.finishDismissal(player)
        #expect(player.isShowingNowPlaying)
        player.isShowingNowPlaying = false
        links.finishDismissal(player)
        #expect(!navigated)
    }
}
