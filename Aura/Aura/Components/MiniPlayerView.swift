import SwiftUI

private struct CompactMiniPlayerView: View {
    @Environment(AudioPlayer.self) private var player
    @Environment(PlayerTransitionCoordinator.self) private var motion
    @GestureState private var dragging = false
    @State private var vertical: Bool?
    @Environment(\.appAccentColor) private var accentColor
    @Environment(\.tabViewBottomAccessoryPlacement) private var placement

    var body: some View {
        if let song = player.currentSong {
            let inline = placement == .inline
            let coverSize: CGFloat = inline ? 26 : 32

            HStack(spacing: inline ? 8 : 10) {
                CoverArtAsyncImage(coverArt: song.coverArt ?? song.albumId,
                                   size: coverSize, fallbackCoverArt: song.albumId,
                                   placeholderName: song.title, placeholderKind: .song,
                                   cornerRadius: inline ? 6 : 7,
                                   replacementAnimation: AppMotion.content)
                    .compactFrame(.artwork)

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
                .contentTransition(.opacity)
                .animation(AppMotion.content, value: song.id)
                .compactFrame(.title)

                Button {
                    player.togglePlayPause()
                } label: {
                    Image(systemName: player.isPlaying ? "pause.fill" : "play.fill")
                        .playbackSymbol(player.isPlaying)
                        .font(inline ? .body : .title3)
                        .compactFrame(.play)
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
                            .compactFrame(.next)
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
            .compactFrame(.surface)
            .opacity(motion.ready && motion.source != nil ? 0 : 1)
            .contentShape(Rectangle())
            .onTapGesture { player.isShowingNowPlaying = true }
            .accessibilityAction(named: Text("Now Playing")) { player.isShowingNowPlaying = true }
            .highPriorityGesture(
                DragGesture(minimumDistance: 10, coordinateSpace: .global)
                    .updating($dragging) { _, active, _ in active = true }
                    .onChanged { value in
                        if vertical == nil { vertical = abs(value.translation.height) > abs(value.translation.width) }
                        if vertical == true { motion.drag(value.translation.height, fromMini: true) }
                    }
                    .onEnded { value in
                        defer { vertical = nil }
                        if vertical == true {
                            if motion.draggingFromMini == true {
                                motion.release(fromMini: true, velocity: value.velocity.height)
                                player.isShowingNowPlaying = motion.wantsExpansion
                            }
                        } else if value.translation.width < -50 {
                            player.next()
                        } else if value.translation.width > 50 {
                            player.previous(restartsFirst: false)
                        }
                    }
            )
            .onChange(of: dragging) { _, active in
                if !active {
                    vertical = nil
                    motion.release(fromMini: true, velocity: 0, cancelled: true)
                }
            }
        }
    }
}

extension View {
    @ViewBuilder
    func compactMiniPlayer(_ on: Bool, bottomGap: CGFloat) -> some View {
        if #available(iOS 26.1, *), !BottomChrome.isPad {
            tabViewBottomAccessory(isEnabled: on) {
                CompactMiniPlayerView()
            }
            .tabBarMinimizeBehavior(on ? .onScrollDown : .never)
        } else {
            overlay(alignment: .bottom) {
                if on {
                    CompactMiniPlayerView()
                        .frame(maxWidth: 520, minHeight: 48)
                        .glassEffect(.regular, in: Capsule())
                        .padding(.horizontal, 16)
                        .padding(.bottom, bottomGap)
                }
            }
        }
    }
}
