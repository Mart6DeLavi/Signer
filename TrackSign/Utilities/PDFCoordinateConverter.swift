import CoreGraphics
import Foundation
import PDFKit

/// Coordinate helpers shared by the viewer overlay and the signature inserter.
///
/// PDFKit performs the actual view <-> page conversion so that zoom, scrolling,
/// page selection and page rotation are all handled by the framework. The pure
/// geometry helpers below are kept separate so they can be unit tested.
enum PDFCoordinateConverter {

    /// Aspect-fit `contentSize` inside `container`, centered.
    static func fittedRect(for contentSize: CGSize, in container: CGRect) -> CGRect {
        guard contentSize.width > 0,
              contentSize.height > 0,
              container.width > 0,
              container.height > 0 else {
            return .zero
        }

        let scale = min(container.width / contentSize.width,
                        container.height / contentSize.height)
        let fittedSize = CGSize(
            width: contentSize.width * scale,
            height: contentSize.height * scale
        )

        return CGRect(
            x: container.midX - fittedSize.width / 2.0,
            y: container.midY - fittedSize.height / 2.0,
            width: fittedSize.width,
            height: fittedSize.height
        )
    }

    /// Normalizes and clips a rectangle to the page bounds. Returns `nil` for
    /// empty or fully out-of-bounds rectangles.
    static func clamped(_ rect: CGRect, to bounds: CGRect) -> CGRect? {
        let clipped = rect.standardized.intersection(bounds)
        guard !clipped.isNull, clipped.width > 0, clipped.height > 0 else {
            return nil
        }
        return clipped
    }

    /// Converts a rectangle in PDFView coordinates into PDF page coordinates.
    @MainActor
    static func pageRect(fromViewRect rect: CGRect, pdfView: PDFView, page: PDFPage) -> CGRect? {
        let converted = pdfView.convert(rect, to: page)
        return clamped(converted, to: page.bounds(for: pdfView.displayBox))
    }

    /// Converts a rectangle in PDF page coordinates into PDFView coordinates.
    @MainActor
    static func viewRect(fromPageRect rect: CGRect, pdfView: PDFView, page: PDFPage) -> CGRect {
        pdfView.convert(rect, from: page)
    }

    /// Aspect-fits a signature into `targetRect`, accounting for page rotation.
    ///
    /// PDFKit rotates annotations along with the page, and a quarter turn swaps
    /// the page-space width and height of a screen-space rectangle. Fitting the
    /// swapped size keeps the signature's on-screen aspect ratio correct.
    static func fittedSignatureRect(
        forSignatureSize size: CGSize,
        in targetRect: CGRect,
        pageRotation: Int
    ) -> CGRect {
        let rotation = DrawingUtilities.normalizedRotation(pageRotation)
        let swapsAxes = rotation == 90 || rotation == 270
        let fittingSize = swapsAxes
            ? CGSize(width: size.height, height: size.width)
            : size
        return fittedRect(for: fittingSize, in: targetRect)
    }
}
