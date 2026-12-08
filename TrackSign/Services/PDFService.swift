import AppKit
import CoreGraphics
import PDFKit

enum PDFServiceError: LocalizedError {
    case cannotOpen(URL)
    case lockedDocument
    case cannotWrite(URL)
    case emptySignature
    case invalidSelection

    var errorDescription: String? {
        switch self {
        case let .cannotOpen(url):
            return "The PDF “\(url.lastPathComponent)” could not be opened."
        case .lockedDocument:
            return "This PDF is password protected. Unlock it in Preview before signing."
        case let .cannotWrite(url):
            return "The signed PDF could not be written to “\(url.lastPathComponent)”."
        case .emptySignature:
            return "Draw a signature before applying it."
        case .invalidSelection:
            return "The selected area is too small. Drag a larger rectangle on the page."
        }
    }
}

enum PDFService {

    static func openDocument(at url: URL) throws -> PDFDocument {
        guard let document = PDFDocument(url: url) else {
            throw PDFServiceError.cannotOpen(url)
        }
        guard !document.isLocked else {
            throw PDFServiceError.lockedDocument
        }
        return document
    }

    /// Inserts the signature into `page` as a vector ink annotation.
    ///
    /// The annotation bounds are the aspect-fitted rectangle inside
    /// `targetRect`, so the signature is centered and never distorted.
    @discardableResult
    static func addSignature(
        _ signature: Signature,
        to page: PDFPage,
        pageIndex: Int,
        in targetRect: CGRect
    ) throws -> AppliedSignature {
        guard !signature.isEmpty else {
            throw PDFServiceError.emptySignature
        }

        let inkBounds = signature.bounds
        guard inkBounds.width > 0, inkBounds.height > 0 else {
            throw PDFServiceError.emptySignature
        }

        let fittedRect = PDFCoordinateConverter.fittedSignatureRect(
            forSignatureSize: inkBounds.size,
            in: targetRect,
            pageRotation: page.rotation
        )
        guard fittedRect.width >= 1.0, fittedRect.height >= 1.0 else {
            throw PDFServiceError.invalidSelection
        }

        let annotation = PDFAnnotation(bounds: fittedRect, forType: .ink, withProperties: nil)
        annotation.color = .black
        annotation.shouldDisplay = true
        annotation.shouldPrint = true
        annotation.contents = "TrackSign signature"

        let border = PDFBorder()
        let scaleX = fittedRect.width / (isQuarterTurn(page.rotation) ? inkBounds.height : inkBounds.width)
        let scaleY = fittedRect.height / (isQuarterTurn(page.rotation) ? inkBounds.width : inkBounds.height)
        border.lineWidth = max(0.4, signature.strokeWidth * min(scaleX, scaleY))
        annotation.border = border

        for stroke in signature.strokes {
            guard let path = DrawingUtilities.annotationPath(
                for: stroke.points,
                signatureBounds: inkBounds,
                annotationSize: fittedRect.size,
                pageRotation: page.rotation,
                lineWidth: border.lineWidth
            ) else {
                continue
            }
            annotation.add(path)
        }

        page.addAnnotation(annotation)
        return AppliedSignature(pageIndex: pageIndex, annotation: annotation)
    }

    private static func isQuarterTurn(_ rotation: Int) -> Bool {
        let normalized = DrawingUtilities.normalizedRotation(rotation)
        return normalized == 90 || normalized == 270
    }

    static func remove(_ signature: AppliedSignature, from document: PDFDocument) {
        document.page(at: signature.pageIndex)?.removeAnnotation(signature.annotation)
    }

    static func write(_ document: PDFDocument, to url: URL) throws {
        guard document.write(to: url) else {
            throw PDFServiceError.cannotWrite(url)
        }
    }

    static func suggestedFileName(for originalURL: URL) -> String {
        let baseName = originalURL.deletingPathExtension().lastPathComponent
        return "\(baseName)-signed.pdf"
    }
}
