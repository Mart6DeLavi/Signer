import XCTest
import AppKit
@testable import TrackSign

final class SignatureServiceTests: XCTestCase {

    func testRenderImageMatchesSignatureBounds() {
        let signature = makeSignature()
        guard let image = SignatureService.renderImage(for: signature, scale: 2.0) else {
            return XCTFail("Expected a rendered image")
        }

        XCTAssertEqual(image.size.width, signature.bounds.width, accuracy: 0.01)
        XCTAssertEqual(image.size.height, signature.bounds.height, accuracy: 0.01)
        XCTAssertNotNil(image.cgImage(forProposedRect: nil, context: nil, hints: nil))
    }

    func testRenderImageHasTransparentCorners() {
        let signature = makeSignature()
        guard let image = SignatureService.renderImage(for: signature, scale: 2.0),
              let tiff = image.tiffRepresentation,
              let bitmap = NSBitmapImageRep(data: tiff) else {
            return XCTFail("Expected a bitmap representation")
        }

        let corner = bitmap.colorAt(x: 0, y: 0)
        XCTAssertEqual(corner?.alphaComponent ?? 1.0, 0.0, accuracy: 0.01)
    }

    func testEmptySignatureDoesNotRender() {
        XCTAssertNil(SignatureService.renderImage(for: Signature()))
    }

    func testSignatureBoundsIncludeStrokeWidth() {
        let signature = Signature(
            strokes: [SignatureStroke(points: [
                CGPoint(x: 10, y: 20),
                CGPoint(x: 50, y: 60)
            ])],
            strokeWidth: 4.0
        )

        XCTAssertEqual(signature.bounds.minX, 8.0, accuracy: 0.001)
        XCTAssertEqual(signature.bounds.minY, 18.0, accuracy: 0.001)
        XCTAssertEqual(signature.bounds.width, 44.0, accuracy: 0.001)
        XCTAssertEqual(signature.bounds.height, 44.0, accuracy: 0.001)
    }

    private func makeSignature() -> Signature {
        Signature(
            strokes: [
                SignatureStroke(points: [
                    CGPoint(x: 20, y: 20),
                    CGPoint(x: 50, y: 80),
                    CGPoint(x: 90, y: 30)
                ])
            ],
            strokeWidth: 4.0
        )
    }
}
