import SwiftUI
import Combine

/// Shared, observable state for the tracing overlay. The SwiftUI controls
/// mutate this; the AR view observes it and updates the placed image.
@MainActor
final class OverlayStore: ObservableObject {
    /// The user-selected reference image (original, unfiltered).
    @Published var sourceImage: UIImage?

    /// Currently selected look filter.
    @Published var filter: TraceFilter = .original

    /// Overlay opacity, 0...1.
    @Published var opacity: Double = 0.5

    /// When locked, gestures are disabled so the image won't drift while you draw.
    @Published var locked: Bool = false

    /// Whether an image has been anchored onto a detected surface yet.
    @Published var isPlaced: Bool = false

    /// True once ARKit reports a usable horizontal surface, so we can prompt
    /// the user to tap and place.
    @Published var surfaceReady: Bool = false

    /// Bumped whenever the user asks to remove the placed image and start over.
    @Published var resetToken: Int = 0

    /// The reference image with the active filter applied — what actually
    /// gets drawn on the surface.
    var processedImage: UIImage? {
        guard let sourceImage else { return nil }
        return ImageProcessor.apply(filter, to: sourceImage)
    }

    func reset() {
        isPlaced = false
        resetToken &+= 1
    }
}
