import Testing
@testable import Aura

@MainActor
@Suite("Now Playing links", .serialized)
struct MotionTests {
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
