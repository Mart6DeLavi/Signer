import AppKit
import CoreGraphics

enum SignatureService {

    /// Renders the signature onto a transparent bitmap at `scale` pixels per point.
    /// The returned image has the same point size as the signature's ink bounds.
    static func renderImage(for signature: Signature, scale: CGFloat = 3.0) -> NSImage? {
        guard !signature.isEmpty else { return nil }

        let bounds = signature.bounds
        guard bounds.width > 0, bounds.height > 0 else { return nil }

        let pixelWidth = max(1, Int(ceil(bounds.width * scale)))
        let pixelHeight = max(1, Int(ceil(bounds.height * scale)))

        guard let bitmap = NSBitmapImageRep(
            bitmapDataPlanes: nil,
            pixelsWide: pixelWidth,
            pixelsHigh: pixelHeight,
            bitsPerSample: 8,
            samplesPerPixel: 4,
            hasAlpha: true,
            isPlanar: false,
            colorSpaceName: .deviceRGB,
            bytesPerRow: 0,
            bitsPerPixel: 0
        ) else {
            return nil
        }

        bitmap.size = bounds.size

        guard let graphicsContext = NSGraphicsContext(bitmapImageRep: bitmap) else {
            return nil
        }

        let previousContext = NSGraphicsContext.current
        defer { NSGraphicsContext.current = previousContext }

        NSGraphicsContext.current = graphicsContext
        NSGraphicsContext.saveGraphicsState()

        let context = graphicsContext.cgContext
        context.clear(CGRect(x: 0, y: 0, width: pixelWidth, height: pixelHeight))
        context.scaleBy(x: scale, y: scale)
        context.translateBy(x: -bounds.minX, y: -bounds.minY)

        for stroke in signature.strokes {
            let path = DrawingUtilities.path(for: stroke.points, lineWidth: signature.strokeWidth)
            NSColor.black.setStroke()
            NSColor.black.setFill()
            if stroke.points.count == 1 {
                path.fill()
            }
            path.stroke()
        }

        NSGraphicsContext.restoreGraphicsState()

        let image = NSImage(size: bounds.size)
        image.addRepresentation(bitmap)
        return image
    }
}
