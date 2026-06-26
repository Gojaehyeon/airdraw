import UIKit
import CoreImage
import CoreImage.CIFilterBuiltins

/// The set of look filters that can be applied to the reference image
/// to make it easier to trace onto paper.
enum TraceFilter: String, CaseIterable, Identifiable {
    case original = "원본"
    case mono = "흑백"
    case edges = "외곽선"
    case lineSketch = "스케치"

    var id: String { rawValue }

    var systemImage: String {
        switch self {
        case .original: return "photo"
        case .mono: return "circle.lefthalf.filled"
        case .edges: return "scribble"
        case .lineSketch: return "pencil.and.outline"
        }
    }
}

/// Applies `TraceFilter` looks using Core Image. A single shared `CIContext`
/// is reused because creating one is expensive.
enum ImageProcessor {
    private static let context = CIContext(options: [.useSoftwareRenderer: false])

    /// Returns a new `UIImage` with the given filter applied.
    /// Returns the input unchanged for `.original` or on any failure.
    static func apply(_ filter: TraceFilter, to image: UIImage) -> UIImage {
        guard filter != .original else { return image }
        guard let input = CIImage(image: image) else { return image }

        let output: CIImage?
        switch filter {
        case .original:
            output = input
        case .mono:
            let f = CIFilter.photoEffectMono()
            f.inputImage = input
            output = f.outputImage
        case .edges:
            // Detect edges, then invert so lines are dark on a light ground —
            // closer to a pencil drawing you trace over.
            let edge = CIFilter.edges()
            edge.inputImage = input
            edge.intensity = 8
            guard let edges = edge.outputImage else { output = nil; break }
            let invert = CIFilter.colorInvert()
            invert.inputImage = edges
            output = invert.outputImage
        case .lineSketch:
            // Convert to a high-contrast line drawing.
            let mono = CIFilter.photoEffectMono()
            mono.inputImage = input
            guard let grey = mono.outputImage else { output = nil; break }
            let line = CIFilter.lineOverlay()
            line.inputImage = grey
            line.nrNoiseLevel = 0.07
            line.nrSharpness = 0.71
            line.edgeIntensity = 1.0
            line.threshold = 0.1
            line.contrast = 50
            output = line.outputImage
        }

        guard let result = output,
              let cg = context.createCGImage(result, from: input.extent) else {
            return image
        }
        return UIImage(cgImage: cg, scale: image.scale, orientation: image.imageOrientation)
    }
}
