import Foundation
import Combine

/// Playback position, split out of PlayerEngine deliberately. It moves ~4 times a
/// second, and on a shared ObservableObject every @Published change fires the whole
/// object's objectWillChange — which would re-run the body of every row and tab that
/// observes the player, four times a second, mid-scroll. Isolated here, only the
/// views that read the position (the progress bar, the scrubber, the lyric cursor)
/// redraw on each tick. This is what @Observable did per-read-property for free on
/// iOS 17; on the 15 floor we do it by hand.
@MainActor
final class Playhead: ObservableObject {
    @Published var time: Double = 0
    @Published var duration: Double = 0
}
