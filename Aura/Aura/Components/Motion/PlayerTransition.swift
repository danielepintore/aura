import SwiftUI

/// A link in the player can target a different tab. Consume it once, after
/// UIKit has returned control to the tab stack. This owns no presentation state.
@MainActor @Observable
final class PlayerLinks {
    private var pending: (@MainActor (AudioPlayer) -> Void)?

    func dismiss(_ player: AudioPlayer, then action: @escaping @MainActor (AudioPlayer) -> Void) {
        guard player.isShowingNowPlaying else { return }
        pending = action
        player.isShowingNowPlaying = false
    }

    func finishDismissal(_ player: AudioPlayer) {
        let action = pending
        pending = nil
        guard !player.isShowingNowPlaying else { return }
        action?(player)
    }
}

struct NowPlayingPresentation: ViewModifier {
    @Environment(AudioPlayer.self) private var player
    @State private var links = PlayerLinks()
    let onDismiss: () -> Void

    func body(content: Content) -> some View {
        content
            .fullScreenCover(isPresented: Binding(
                get: { player.isShowingNowPlaying && player.currentSong != nil },
                set: { player.isShowingNowPlaying = $0 }
            ), onDismiss: {
                // A new presentation may have superseded this dismissal.
                links.finishDismissal(player)
                guard !player.isShowingNowPlaying else { return }
                onDismiss()
            }) {
                NowPlayingContainer()
                    .environment(links)
                    .duoPreview()
            }
            .onChange(of: player.isShowingNowPlaying && player.currentSong == nil, initial: true) { _, invalid in
                if invalid { player.isShowingNowPlaying = false }
            }
    }
}
