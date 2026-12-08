import AppKit
import CoreGraphics
import Foundation
import PDFKit

/// The user-selected area on a PDF page, expressed in PDF page coordinates.
struct SignatureArea: Equatable {
    var pageIndex: Int
    var rect: CGRect

    init(pageIndex: Int, rect: CGRect) {
        self.pageIndex = pageIndex
        self.rect = rect
    }
}

/// A signature that has been drawn but not yet committed to the document.
struct PendingSignature {
    var signature: Signature
    var area: SignatureArea
    var image: NSImage?
}

/// A signature that has been committed to a PDF page as an ink annotation.
struct AppliedSignature {
    let pageIndex: Int
    let annotation: PDFAnnotation
}
