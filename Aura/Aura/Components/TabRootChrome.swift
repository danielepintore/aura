import SwiftUI
import UIKit

// MARK: - Tab-root big title (in-content, scrolls away — exactly like Home)

/// Chrome for a tab root whose big title is placed as the FIRST scrolling row (via
/// `TabTitleRow`). Hides the native nav bar (no large-title gap), lets content scroll under
/// the status bar — like Home.
/// Because the title is part of the scroll content, content can never overlap it and any
/// trailing control (e.g. a `Menu`) lives in the real hierarchy, so it works normally.
/// Shared top-inset metrics for tab roots.
///
/// Tab roots deliberately opt OUT of the top safe area (`.ignoresSafeArea(.container,
/// edges: .top)`) so content dissolves under the glass strip, then re-add the space by
/// hand via `contentMargins`. A consequence that cost us two wrong fixes: a
/// `.safeAreaInset` for the ConnectionBanner — whether applied outside the TabView or
/// inside a tab — is simply ignored by these views. The banner floats as an overlay, so
/// tab roots must reserve its height HERE or it covers their big title.
///
/// Read these from a view body: they touch @Observable state, so the layout follows the
/// banner appearing/disappearing.
enum TabChrome {
    /// The window's own top safe area (status bar / island). An iPhone Duo keeps its status
    /// bar in a side column and reports none, which would set titles against the very edge.
    static var windowSafeTop: CGFloat {
        max(24, (UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .first?.windows.first(where: { $0.isKeyWindow })?.safeAreaInsets.top) ?? 59)
    }

    /// The window's own bottom safe area (home indicator).
    static var windowSafeBottom: CGFloat {
        (UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .first?.windows.first(where: { $0.isKeyWindow })?.safeAreaInsets.bottom) ?? 34
    }

    /// True when the tab bar stands in a side column (the iPhone Duo's wide screens), so
    /// nothing but the mini player sits along the foot of the screen.
    static var tabBarBeside: Bool {
        let insets = (UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .first?.windows.first(where: { $0.isKeyWindow })?.safeAreaInsets) ?? .zero
        return insets.left > 0 || insets.right > 0
    }

    /// Height to reserve for the floating ConnectionBanner (0 when it's hidden).
    static var bannerInset: CGFloat { ConnectionBanner.isVisible ? 44 : 0 }

    /// What a tab root should pass to `contentMargins(.top:)`.
    static var contentTop: CGFloat { windowSafeTop + bannerInset }
}

/// The fetch card's room above the mini player, 0 while it's hidden. Pages ignore a bottom
/// inset set around the tabs just as they ignore a top one, so each list ends this much
/// higher by itself, through `ListEndSpacer`.
@MainActor
@Observable
final class BottomChrome {
    static let shared = BottomChrome()
    var cardInset: CGFloat = 0
    /// An iPad keeps its tabs at the top: the bottom holds only the mini player, drawn larger.
    static let isPad = UIDevice.current.userInterfaceIdiom == .pad
}

/// Covers, circles and grid cells on an iPad: the phone's sizes, a third larger.
enum Pad {
    static let scale: CGFloat = BottomChrome.isPad ? 1.3 : 1
    /// A tab title's room above and below: on an iPad it clears the tab bar floating at the top.
    static let titleTop: CGFloat = BottomChrome.isPad ? 64 : 4
    static let titleBottom: CGFloat = BottomChrome.isPad ? 24 : 8
    /// A tab title's size: on an iPad it holds its own in the room around it.
    static let titleSize: CGFloat = BottomChrome.isPad ? 54 : 40
    /// The text size every tab title reads at on an iPad, rows of text or not, so all five match.
    static let titleType: ClosedRange<DynamicTypeSize> =
        BottomChrome.isPad ? .xxxLarge ... .accessibility5 : .xSmall ... .accessibility5
    /// How much further in from the screen's sides an iPad's tab roots stand.
    static let side: CGFloat = BottomChrome.isPad ? 24 : 0
}

extension View {
    /// On an iPad a tab root stands further in from the screen's sides, title and rows alike,
    /// and its rows' icons stand further from their labels.
    @ViewBuilder
    func padRoom() -> some View {
        if BottomChrome.isPad {
            contentMargins(.horizontal, Pad.side, for: .scrollContent)
                .labelStyle(RoomyLabelStyle())
        } else {
            self
        }
    }
}

private struct RoomyLabelStyle: LabelStyle {
    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: 20) {
            configuration.icon.frame(width: 36)
            configuration.title
                .alignmentGuide(.listRowSeparatorLeading) { $0[.leading] }
        }
    }
}

/// The end of a page's list: room for the mini player, and for the fetch card while it shows.
/// The rhythm of a page that opens on its artwork and lists songs — album, playlist, mix,
/// radar release: the first song sits as far below the buttons as the closing line sits
/// below the last song.
enum DetailListLayout {
    static let gap: CGFloat = 12
}

/// A page's header: on a phone the cover over the centred name and buttons; on a wide
/// screen (the open iPhone Duo) the cover at the left and the rest beside it, at its foot,
/// as on an album page. The playlist and album pages lay theirs out the same way inline.
struct DetailHeader<Cover: View, Titles: View, Controls: View>: View {
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @ViewBuilder var cover: Cover
    @ViewBuilder var titles: (_ wide: Bool) -> Titles
    @ViewBuilder var controls: Controls

    var body: some View {
        let wide = horizontalSizeClass == .regular
        let layout = wide ? AnyLayout(HStackLayout(alignment: .bottom, spacing: 24))
                          : AnyLayout(VStackLayout(spacing: 16))
        layout {
            cover
            VStack(alignment: wide ? .leading : .center, spacing: 16) {
                VStack(alignment: wide ? .leading : .center, spacing: 4) { titles(wide) }
                    .multilineTextAlignment(wide ? .leading : .center)
                    .padding(.horizontal, wide ? 0 : 16)
                controls
                    .frame(maxWidth: wide ? 360 : nil)
                    .padding(.horizontal, wide ? 0 : 16)
            }
            .frame(maxWidth: wide ? .infinity : nil, alignment: .leading)
        }
        .padding(.horizontal, wide ? 16 : 0)
        .scrollEnter()
    }
}

/// The line that closes a page's list — "2026 · 9 songs · 40 min" — as the back of a record
/// sleeve does, `DetailListLayout.gap` below the last song.
///
/// A list row is at least 44 points tall and centres anything shorter, which let these
/// words drift down. Lowering the list's minimum row height fixed that but squashed every
/// song row on the page with it, so the list keeps its minimum and the words are pinned
/// to the top of their row instead.
struct ListSummaryRow: View {
    let text: String

    /// A plain list's default minimum row height.
    private static let listRowMinimum: CGFloat = 44

    /// "2024 · 12 songs · 48 min" — whichever of them is known. The same words close every
    /// list, online or not.
    static func text(year: Int? = nil, songs: [Song], seconds: Int? = nil) -> String {
        let length = seconds ?? songs.compactMap(\.duration).reduce(0, +)
        return [
            year.map(String.init),
            songs.count == 1 ? String(localized: "1 song") : String(localized: "\(songs.count) songs"),
            length > 0 ? Duration.seconds(max(length, 60))
                .formatted(.units(allowed: [.hours, .minutes], width: .abbreviated)) : nil,
        ].compactMap { $0 }.joined(separator: " · ")
    }

    var body: some View {
        Text(text)
            .font(.footnote)
            .foregroundStyle(.secondary)
            .padding(.top, DetailListLayout.gap)
            .frame(maxWidth: .infinity, minHeight: Self.listRowMinimum, alignment: .topLeading)
            .scrollEnter()
            .listRowSeparator(.hidden)
            .listRowBackground(Color.clear)
            .listRowInsets(EdgeInsets(top: 0, leading: 16, bottom: 0, trailing: 16))
    }
}

struct ListEndSpacer: View {
    var height: CGFloat = 80

    var body: some View {
        Color.clear.frame(height: height + BottomChrome.shared.cardInset + (BottomChrome.isPad ? 16 : 0))
    }
}

extension View {
    /// The same room as `ListEndSpacer`, for a page that can't end on a row of its own — a
    /// `List(data)`, a grouped settings list, a scroll view of cards.
    func endsAboveBottomChrome(_ height: CGFloat = 80) -> some View {
        safeAreaInset(edge: .bottom, spacing: 0) { ListEndSpacer(height: height) }
    }
}

/// What every pull-to-refresh in the app does, so the gesture means the same thing on
/// every screen: re-check the server, let stuck artwork try again, reload the content,
/// then confirm with a haptic.
///
/// Order matters. Re-pinging comes first because it's what restores `isConnected` and
/// leaves auto-offline mode; the artwork retry and the reload both depend on the app
/// believing it's online. And the artwork retry has to be explicit — covers that failed
/// on a bad link are never re-requested on their own, so this gesture is the user's way
/// of saying "try again" without relaunching.
@MainActor
func refreshTabContent(_ reload: () async -> Void) async {
    await ServerManager.shared.testConnection()
    ArtworkRetry.shared.requestRetry()
    await reload()
    UIImpactFeedbackGenerator(style: .soft).impactOccurred()
}

// MARK: - Tab root layout

extension View {
    func tabRootGlass() -> some View {
        ignoresSafeArea(.container, edges: .top)
            .contentMargins(.top, TabChrome.contentTop, for: .scrollContent)
            .tabRootCanvas()
            .toolbar(.hidden, for: .navigationBar)
    }

    func tabRootCanvas() -> some View {
        background(Color.themeBg.ignoresSafeArea())
    }

    /// A `List` row with no insets, no separator and a clear background — for custom
    /// rows (titles, search fields, grids, footnotes) inside a tab-root `List`.
    func clearRow() -> some View {
        listRowInsets(EdgeInsets())
            .listRowSeparator(.hidden)
            .listRowBackground(Color.clear)
    }
}

/// The big, left-aligned title to drop in as the FIRST row of a tab root's List/ScrollView.
/// Being part of the scroll content, it scrolls away naturally (no overlap, no gap), and its
/// optional `trailing` control sits in the normal hierarchy so menus/buttons work.
struct TabTitleRow<Trailing: View>: View {
    let title: LocalizedStringKey
    @ViewBuilder var trailing: () -> Trailing

    init(_ title: LocalizedStringKey, @ViewBuilder trailing: @escaping () -> Trailing = { EmptyView() }) {
        self.title = title
        self.trailing = trailing
    }

    var body: some View {
        ZStack(alignment: .trailing) {
            Text(title)
                .auraDisplay(Pad.titleSize)
                .foregroundStyle(.primary)
                .frame(maxWidth: .infinity, alignment: .leading)
            trailing()
        }
        .padding(.horizontal, 16)
        .padding(.top, Pad.titleTop)
        .padding(.bottom, Pad.titleBottom)
        .scrollEnter()
    }
}

// MARK: - Reusable search field (for tabs with a custom big title)

/// A styled search box used where the native `.searchable` can't live (custom
/// headers hide the nav bar). Binds to a query string.
struct SearchFieldBar: View {
    @Binding var text: String
    var prompt: LocalizedStringKey = "Search"

    /// The whole box focuses the field, not just the glyphs in it — see `body`.
    @FocusState private var isFocused: Bool
    /// One height, typing or not. Sized by padding, the box grew by a third as soon as the
    /// Clear button — taller than a line of text — appeared with the first letter.
    @ScaledMetric(relativeTo: .body) private var height: CGFloat = 46

    var body: some View {
        HStack(spacing: 10) {
            HStack(spacing: 8) {
                Image(systemName: "magnifyingglass")
                    .foregroundStyle(.secondary)
                TextField(prompt, text: $text)
                    .focused($isFocused)
                    .autocorrectionDisabled()
                    .textInputAutocapitalization(.never)
                    .submitLabel(.search)
            }
            .padding(.horizontal, 12)
            .frame(height: height)
            .glassEffect(.regular, in: RoundedRectangle(cornerRadius: 12))
            // Only the text itself used to take a tap: the magnifier, the padding and every
            // gap between them were dead, so aiming at the box could leave the keyboard shut.
            // The whole box is one target, focused or not, and it clears 44pt tall.
            .contentShape(RoundedRectangle(cornerRadius: 12))
            .onTapGesture { isFocused = true }

            if isFocused || !text.isEmpty {
                // One button, a full-height circle beside the box: words in the field clear
                // and the keyboard stays for the next search; an empty field puts it away.
                Button {
                    if text.isEmpty { isFocused = false } else { text = ""; isFocused = true }
                } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 16, weight: .medium))
                        .foregroundStyle(.primary)
                        .frame(width: height, height: height)
                        .glassEffect(.regular.interactive(), in: Circle())
                        .contentShape(Circle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(text.isEmpty ? "Cancel" : "Clear search")
                .transition(.scale(scale: 0.8).combined(with: .opacity))
            }
        }
        .animation(.snappy(duration: 0.2), value: isFocused || !text.isEmpty)
        .padding(.horizontal, 16)
    }
}

// MARK: - Sheets

/// A sheet's big title, in the tabs' display face and at their left edge.
struct SheetTitle: View {
    let text: LocalizedStringKey
    init(_ text: LocalizedStringKey) { self.text = text }

    var body: some View {
        Text(text)
            .auraDisplay(34)
            .foregroundStyle(.primary)
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}

extension View {
    /// A sheet in the app's look: the page's canvas under the list instead of the system's
    /// grey, so grouped rows read as the same cards as in Settings. Goes on the list.
    func auraSheet() -> some View {
        scrollContentBackground(.hidden)
            .background(Color.themeBg)
            .presentationBackground(Color.themeBg)
    }
}
