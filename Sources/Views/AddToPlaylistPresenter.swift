import SwiftUI

/// Holds the one track whose "Add to a Playlist…" sheet is open. Every TrackRow used to
/// carry its own `.sheet(isPresented:)`; on a long list that is a presentation anchor per
/// visible row, rebuilt as rows recycle on scroll. Pointing the row's menu action here
/// instead lets a single `.sheet(item:)` at the app's top level present the picker, so the
/// rows themselves carry nothing.
@MainActor final class AddToPlaylistPresenter: ObservableObject {
    static let shared = AddToPlaylistPresenter()
    @Published var track: Track?
    private init() {}
}
