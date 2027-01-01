import SwiftUI

@available(iOS 26.1, *)
private struct CompactMiniPlayerView: View {
    @Environment(AudioPlayer.self) private var player
    @Environment(\.appAccentColor) private var accentColor
    @Environment(\.tabViewBottomAccessoryPlacement) private var placement

    var body: some View {
        if let song = player.currentSong {
            let inline = placement == .inline
            let coverSize: CGFloat = inline ? 26 : 32

            HStack(spacing: inline ? 8 : 10) {
                CoverArtImage(coverArt: song.coverArt ?? song.albumId,
                              size: coverSize,
                              cornerRadius: inline ? 6 : 7,
                              fallbackCoverArt: song.albumId,
                              placeholderName: song.title,
                              placeholderKind: .song)
                    .id("compact-\(song.id)-\(song.coverArt ?? "")")

                VStack(alignment: .leading, spacing: 1) {
                    MarqueeText(text: song.title,
                                font: inline ? .footnote.weight(.semibold) : .subheadline.weight(.semibold),
                                color: .primary,
                                alignment: .leading,
                                isActive: !player.isShowingNowPlaying)
                    if !inline {
                        if let band = RemoteLink.shared.bandText {
                            Label(band.text, systemImage: band.symbol)
                                .font(.caption2.weight(.semibold))
                                .foregroundStyle(RemoteLink.shared.accent ?? accentColor)
                                .lineLimit(1)
                        } else {
                            Text(song.artist ?? String(localized: "Unknown Artist"))
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                        }
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                Button {
                    player.togglePlayPause()
                } label: {
                    Image(systemName: player.isPlaying ? "pause.fill" : "play.fill")
                        .font(inline ? .body : .title3)
                        .frame(width: inline ? 34 : 40,
                               height: inline ? 34 : 40)
                        .contentShape(Rectangle())
                }
                .accessibilityLabel(player.isPlaying ? "Pause" : "Play")

                if !inline {
                    Button {
                        player.next()
                    } label: {
                        Image(systemName: "forward.fill")
                            .font(.body)
                            .frame(width: 40,
                                   height: 40)
                            .contentShape(Rectangle())
                    }
                    .accessibilityLabel("Next track")
                }
            }
            .buttonStyle(.plain)
            .foregroundStyle(.primary)
            .padding(.leading, inline ? 10 : 12)
            .padding(.trailing, inline ? 4 : 6)
            .contentShape(Rectangle())
            .onTapGesture { player.isShowingNowPlaying = true }
            .highPriorityGesture(
                DragGesture(minimumDistance: 30)
                    .onEnded { value in
                        if value.translation.width < -50 {
                            player.next()
                        } else if value.translation.width > 50 {
                            player.previous(restartsFirst: false)
                        }
                    }
            )
        }
    }
}

extension View {
    @ViewBuilder
    func compactMiniPlayer(_ on: Bool) -> some View {
        if #available(iOS 26.1, *) {
            tabViewBottomAccessory(isEnabled: on) {
                CompactMiniPlayerView()
            }
            .tabBarMinimizeBehavior(on ? .onScrollDown : .never)
        } else {
            self
        }
    }
}
