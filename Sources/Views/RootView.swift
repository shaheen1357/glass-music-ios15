import SwiftUI

extension View {
    /// Re-injects the app's shared stores. SwiftUI usually carries the environment
    /// into a sheet or cover on iOS 15, but not dependably; applying this at a
    /// presentation's root guarantees an @EnvironmentObject read never meets an
    /// empty environment and traps. The stores are process-wide singletons, so
    /// re-injecting the same instances is cheap and changes nothing.
    func appStores() -> some View {
        let s = AppServices.shared
        return self
            .environmentObject(s.player)
            .environmentObject(s.player.playhead)
            .environmentObject(s.library)
            .environmentObject(s.playlists)
            .environmentObject(s.stats)
            .environmentObject(s.recents)
            .environmentObject(s.sync)
            .environmentObject(s.subsonic)
            .environmentObject(s.radio)
    }
}

struct RootView: View {
    @EnvironmentObject private var player: PlayerEngine
    @EnvironmentObject var playlists: PlaylistStore
    @EnvironmentObject var library: LibraryStore
    @State private var showNowPlaying = false
    @State private var selection = 0
    @ObservedObject private var addTo = AddToPlaylistPresenter.shared

    var body: some View {
        tabs
            .tint(Color.accentColor)
            .overlay(alignment: .bottomLeading) {
                PerfOverlay().padding(.leading, 10).padding(.bottom, 96)
            }
            // The single Add-to-Playlist sheet for every row across the tabs, replacing the
            // per-row sheet each TrackRow used to carry. Held back while the Now Playing
            // cover is up — the cover sits above the tabs and carries its own copy below, so
            // the two never try to present the same track at once.
            .sheet(item: Binding(get: { showNowPlaying ? nil : addTo.track },
                                 set: { addTo.track = $0 })) { t in
                AddToPlaylistView(track: t).appStores()
            }
            .fullScreenCover(isPresented: $showNowPlaying) {
                NowPlayingView(isPresented: $showNowPlaying)
                    .environmentObject(player)
                    .environmentObject(player.playhead)
                    .environmentObject(playlists)
                    .environmentObject(library)
                    // The same sheet for the queue rows inside Now Playing, which presents
                    // above the tabs and so needs its own anchor.
                    .sheet(item: $addTo.track) { t in
                        AddToPlaylistView(track: t).appStores()
                    }
            }
    }

    // Selection is held here so the current tab survives the mini player
    // appearing/disappearing (which otherwise rebuilds the TabView).
    private var tabs: some View {
        TabView(selection: $selection) {
            tab(HomeView(),    "Home",    "house.fill",                       0)
            tab(LibraryView(), "Library", "square.stack.fill",                1)
            tab(RadioView(),   "Radio",   "dot.radiowaves.left.and.right",    3)
            tab(SearchView(),  "Search",  "magnifyingglass",                  2)
        }
    }

    // The mini player is inset into EACH tab's own content, so it rides just above
    // the native tab bar and leaves it tappable — insetting the whole TabView
    // instead (iOS 26's dock trick) drops the mini player on top of the tab bar on
    // iOS 15 and swallows it. safeAreaInset also reserves the space, so the tab's
    // list never hides its last row behind the strip.
    @ViewBuilder private func tab<V: View>(_ content: V, _ title: String, _ icon: String, _ tag: Int) -> some View {
        content
            // A little spacing so the list's last row clears the mini player instead
            // of resting tight against (or under) it at the scroll limit.
            .safeAreaInset(edge: .bottom, spacing: 10) {
                if player.currentTrack != nil {
                    MiniPlayerView(showNowPlaying: $showNowPlaying)
                        .background(.ultraThinMaterial)
                        .overlay(alignment: .top) {
                            Rectangle().fill(Color.primary.opacity(0.08)).frame(height: 0.5)
                        }
                }
            }
            .perfScreen(title)
            .tabItem { Label(title, systemImage: icon) }
            .tag(tag)
    }
}
