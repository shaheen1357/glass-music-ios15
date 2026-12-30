import SwiftUI
import UIKit

/// The app's content dimensions were drawn for a ~390pt-wide phone. On the 4-inch SE
/// (320pt) those overrun the ~288pt content budget and read as "zoomed." `Layout.s`
/// scales a reference size to the real screen width, clamped at the reference so
/// larger phones keep the original design and nothing ever scales UP.
///
/// Scale ONLY decorative content — artwork, covers, shelf cards. Tap targets keep
/// their fixed sizes so they never fall under the 44pt touch floor.
enum Layout {
    static let referenceWidth: CGFloat = 390

    static var scale: CGFloat {
        let w = min(UIScreen.main.bounds.width, referenceWidth)
        return max(0.5, w / referenceWidth)      // never below half, just in case
    }

    /// A reference dimension scaled to the current screen width (rounded to a pixel).
    static func s(_ value: CGFloat) -> CGFloat { (value * scale).rounded() }
}
