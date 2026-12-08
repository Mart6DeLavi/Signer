import CoreGraphics
import Foundation

/// A single continuous stroke captured on the signature canvas.
/// Points are stored in the canvas view coordinate system (origin at bottom-left).
struct SignatureStroke: Equatable {
    var points: [CGPoint]

    init(points: [CGPoint] = []) {
        self.points = points
    }
}

/// A complete handwritten signature.
struct Signature: Equatable {
    var strokes: [SignatureStroke]
    var strokeWidth: CGFloat

    init(strokes: [SignatureStroke] = [], strokeWidth: CGFloat = 3.0) {
        self.strokes = strokes
        self.strokeWidth = strokeWidth
    }

    var isEmpty: Bool {
        strokes.allSatisfy { $0.points.isEmpty }
    }

    /// Tight bounding box of all ink, including the stroke width.
    var bounds: CGRect {
        var minX = CGFloat.greatestFiniteMagnitude
        var minY = CGFloat.greatestFiniteMagnitude
        var maxX = -CGFloat.greatestFiniteMagnitude
        var maxY = -CGFloat.greatestFiniteMagnitude
        var foundPoint = false

        for stroke in strokes {
            for point in stroke.points {
                foundPoint = true
                minX = min(minX, point.x)
                minY = min(minY, point.y)
                maxX = max(maxX, point.x)
                maxY = max(maxY, point.y)
            }
        }

        guard foundPoint else { return .zero }

        let padding = max(strokeWidth, 0.5) / 2.0
        return CGRect(
            x: minX - padding,
            y: minY - padding,
            width: (maxX - minX) + padding * 2.0,
            height: (maxY - minY) + padding * 2.0
        )
    }
}
