import SwiftUI

// Each rendered occurrence owns a namespace. Two shelves can show the same
// album without competing on the return trip. Deep links keep their old types.
struct ArtworkRoute<Value: Hashable>: Hashable {
    let value: Value
    let source: Namespace.ID
}

extension EnvironmentValues {
    @Entry var artworkSource: Namespace.ID? = nil
}

struct ArtworkOccurrence<Content: View>: View {
    @Namespace private var source
    @ViewBuilder let content: (Namespace.ID) -> Content

    var body: some View {
        content(source).environment(\.artworkSource, source)
    }
}

struct ArtworkLink<Value: Hashable, Label: View>: View {
    let value: Value
    @ViewBuilder let label: () -> Label

    var body: some View {
        ArtworkOccurrence { source in
            NavigationLink(value: ArtworkRoute(value: value, source: source), label: label)
        }
    }
}

private struct ArtworkThumbnail: ViewModifier {
    @Environment(\.artworkSource) private var source

    func body(content: Content) -> some View {
        if let source {
            content.matchedTransitionSource(id: "artwork", in: source)
        } else {
            content
        }
    }
}

private struct ArtworkZoom: ViewModifier {
    let source: Namespace.ID
    @Environment(\.accessibilityReduceMotion) private var reduced

    func body(content: Content) -> some View {
        if reduced {
            content.environment(\.artworkSource, nil)
        } else {
            content.environment(\.artworkSource, nil)
                .navigationTransition(.zoom(sourceID: "artwork", in: source))
        }
    }
}

extension View {
    func artworkThumbnail() -> some View { modifier(ArtworkThumbnail()) }
    func artworkZoom(from source: Namespace.ID) -> some View { modifier(ArtworkZoom(source: source)) }

    func artworkDestinations() -> some View {
        navigationDestination(for: ArtworkRoute<Album>.self) { route in
            AlbumDetailView(albumId: route.value.id, preview: route.value)
                .artworkZoom(from: route.source)
        }
        .navigationDestination(for: ArtworkRoute<Artist>.self) { route in
            ArtistDetailView(artistId: route.value.id, artistName: route.value.name,
                             coverArt: route.value.coverArt)
                .artworkZoom(from: route.source)
        }
        .navigationDestination(for: ArtworkRoute<Playlist>.self) { route in
            PlaylistDetailView(playlistId: route.value.id, preview: route.value)
                .artworkZoom(from: route.source)
        }
        .navigationDestination(for: ArtworkRoute<Mix>.self) { route in
            MixDetailView(mix: route.value).artworkZoom(from: route.source)
        }
    }
}
