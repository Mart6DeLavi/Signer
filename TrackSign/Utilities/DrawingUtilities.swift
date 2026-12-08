import AppKit
import CoreGraphics

/// Utilities for turning sampled pointer points into smooth Bézier strokes.
enum DrawingUtilities {

    /// Builds a smooth Catmull-Rom style Bézier path through the supplied points.
    /// A one-point stroke is rendered as a round dot so a simple tap leaves a mark.
    static func path(for points: [CGPoint], lineWidth: CGFloat) -> NSBezierPath {
        let path = NSBezierPath()
        path.lineWidth = lineWidth
        path.lineCapStyle = .round
        path.lineJoinStyle = .round

        guard let first = points.first else { return path }

        if points.count == 1 {
            let radius = max(lineWidth, 0.5) / 2.0
            path.appendOval(in: CGRect(
                x: first.x - radius,
                y: first.y - radius,
                width: radius * 2.0,
                height: radius * 2.0
            ))
            return path
        }

        path.move(to: first)

        for index in 0..<(points.count - 1) {
            let p0 = points[max(index - 1, 0)]
            let p1 = points[index]
            let p2 = points[index + 1]
            let p3 = points[min(index + 2, points.count - 1)]

            let control1 = CGPoint(
                x: p1.x + (p2.x - p0.x) / 6.0,
                y: p1.y + (p2.y - p0.y) / 6.0
            )
            let control2 = CGPoint(
                x: p2.x - (p3.x - p1.x) / 6.0,
                y: p2.y - (p3.y - p1.y) / 6.0
            )

            path.curve(to: p2, controlPoint1: control1, controlPoint2: control2)
        }

        return path
    }

    /// Maps stroke points from signature-canvas space into annotation space.
    ///
    /// PDF page rotation is applied to annotations along with the page. To keep
    /// the signature upright on screen, the path is rotated in the opposite
    /// direction and the fitting size swaps width and height for quarter turns.
    static func annotationPath(
        for points: [CGPoint],
        signatureBounds: CGRect,
        annotationSize: CGSize,
        pageRotation: Int,
        lineWidth: CGFloat
    ) -> NSBezierPath? {
        guard !points.isEmpty,
              signatureBounds.width > 0,
              signatureBounds.height > 0,
              annotationSize.width > 0,
              annotationSize.height > 0 else {
            return nil
        }

        let rotation = normalizedRotation(pageRotation)
        let swapsAxes = rotation == 90 || rotation == 270
        let fittingWidth = swapsAxes ? signatureBounds.height : signatureBounds.width
        let fittingHeight = swapsAxes ? signatureBounds.width : signatureBounds.height

        let scaleX = annotationSize.width / fittingWidth
        let scaleY = annotationSize.height / fittingHeight

        let transformed = normalizedPoints(
            points,
            signatureBounds: signatureBounds,
            pageRotation: rotation
        ).map { point in
            CGPoint(x: point.x * scaleX, y: point.y * scaleY)
        }

        return path(for: transformed, lineWidth: lineWidth)
    }

    /// Returns points translated so the signature's ink bounds start at the
    /// origin, then rotated to compensate for the page's display rotation.
    static func normalizedPoints(
        _ points: [CGPoint],
        signatureBounds: CGRect,
        pageRotation: Int
    ) -> [CGPoint] {
        let rotation = normalizedRotation(pageRotation)
        let width = signatureBounds.width
        let height = signatureBounds.height

        return points.map { point in
            let x = point.x - signatureBounds.minX
            let y = point.y - signatureBounds.minY

            switch rotation {
            case 90:
                return CGPoint(x: height - y, y: x)
            case 180:
                return CGPoint(x: width - x, y: height - y)
            case 270:
                return CGPoint(x: y, y: width - x)
            default:
                return CGPoint(x: x, y: y)
            }
        }
    }

    static func normalizedRotation(_ rotation: Int) -> Int {
        let value = rotation % 360
        return value < 0 ? value + 360 : value
    }
}
