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

    var body: some View {
        content
            .tint(Color.accentColor)
            .fullScreenCover(isPresented: $showNowPlaying) {
                NowPlayingView(isPresented: $showNowPlaying)
                    .environmentObject(player)
                    .environmentObject(playlists)
                    .environmentObject(library)
            }
    }

    // Selection is held here so the current tab survives the mini player
    // appearing/disappearing (which otherwise rebuilds the TabView).
    private var tabs: some View {
        TabView(selection: $selection) {
            HomeView()
                .tabItem { Label("Home", systemImage: "house.fill") }.tag(0)
            LibraryView()
                .tabItem { Label("Library", systemImage: "square.stack.fill") }.tag(1)
            RadioView()
                .tabItem { Label("Radio", systemImage: "dot.radiowaves.left.and.right") }.tag(3)
            SearchView()
                .tabItem { Label("Search", systemImage: "magnifyingglass") }.tag(2)
        }
    }

    @ViewBuilder private var content: some View {
        let hasTrack = player.currentTrack != nil
        // The mini player rides above the tab bar; a hairline separates it from
        // the content, and it sits on a frosted bar like Apple Music's.
        tabs.safeAreaInset(edge: .bottom, spacing: 0) {
            if hasTrack {
                MiniPlayerView(showNowPlaying: $showNowPlaying)
                    .background(.ultraThinMaterial)
                    .overlay(alignment: .top) {
                        Rectangle().fill(Color.primary.opacity(0.08)).frame(height: 0.5)
                    }
            }
        }
    }
}
