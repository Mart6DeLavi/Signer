import XCTest
import CoreGraphics
@testable import TrackSign

final class PDFCoordinateConverterTests: XCTestCase {

    func testFittedRectUsesWidthWhenWidthConstrained() {
        let container = CGRect(x: 0, y: 0, width: 200, height: 200)
        let fitted = PDFCoordinateConverter.fittedRect(
            for: CGSize(width: 2, height: 1),
            in: container
        )

        XCTAssertEqual(fitted.width, 200, accuracy: 0.001)
        XCTAssertEqual(fitted.height, 100, accuracy: 0.001)
        XCTAssertEqual(fitted.midX, container.midX, accuracy: 0.001)
        XCTAssertEqual(fitted.midY, container.midY, accuracy: 0.001)
    }

    func testFittedRectUsesHeightWhenHeightConstrained() {
        let container = CGRect(x: 10, y: 20, width: 100, height: 200)
        let fitted = PDFCoordinateConverter.fittedRect(
            for: CGSize(width: 2, height: 1),
            in: container
        )

        XCTAssertEqual(fitted.width, 100, accuracy: 0.001)
        XCTAssertEqual(fitted.height, 50, accuracy: 0.001)
        XCTAssertEqual(fitted.midX, container.midX, accuracy: 0.001)
        XCTAssertEqual(fitted.midY, container.midY, accuracy: 0.001)
    }

    func testFittedRectPreservesAspectRatio() {
        let signatureSize = CGSize(width: 320, height: 110)
        let container = CGRect(x: 40, y: 60, width: 180, height: 240)
        let fitted = PDFCoordinateConverter.fittedRect(for: signatureSize, in: container)

        let sourceAspect = signatureSize.width / signatureSize.height
        let fittedAspect = fitted.width / fitted.height
        XCTAssertEqual(sourceAspect, fittedAspect, accuracy: 0.0001)
        XCTAssertLessThanOrEqual(fitted.width, container.width + 0.001)
        XCTAssertLessThanOrEqual(fitted.height, container.height + 0.001)
    }

    func testFittedRectRejectsEmptySizes() {
        XCTAssertEqual(
            PDFCoordinateConverter.fittedRect(for: .zero, in: CGRect(x: 0, y: 0, width: 10, height: 10)),
            .zero
        )
        XCTAssertEqual(
            PDFCoordinateConverter.fittedRect(for: CGSize(width: 10, height: 10), in: .zero),
            .zero
        )
    }

    func testClampedRectClipsToPageBounds() {
        let clipped = PDFCoordinateConverter.clamped(
            CGRect(x: -20, y: -10, width: 80, height: 60),
            to: CGRect(x: 0, y: 0, width: 100, height: 100)
        )

        XCTAssertEqual(clipped, CGRect(x: 0, y: 0, width: 60, height: 50))
    }

    func testClampedRectReturnsNilWhenOutside() {
        XCTAssertNil(PDFCoordinateConverter.clamped(
            CGRect(x: 200, y: 200, width: 10, height: 10),
            to: CGRect(x: 0, y: 0, width: 100, height: 100)
        ))
    }

    func testClampedRectNormalizesNegativeExtents() {
        let clipped = PDFCoordinateConverter.clamped(
            CGRect(x: 80, y: 70, width: -40, height: -30),
            to: CGRect(x: 0, y: 0, width: 100, height: 100)
        )

        XCTAssertEqual(clipped, CGRect(x: 40, y: 40, width: 40, height: 30))
    }

    func testFittedSignatureRectSwapsAxesForQuarterTurn() {
        let target = CGRect(x: 0, y: 0, width: 90, height: 200)
        let fitted = PDFCoordinateConverter.fittedSignatureRect(
            forSignatureSize: CGSize(width: 300, height: 100),
            in: target,
            pageRotation: 90
        )

        XCTAssertEqual(fitted.width, 66.6667, accuracy: 0.01)
        XCTAssertEqual(fitted.height, 200, accuracy: 0.01)
        XCTAssertEqual(fitted.midX, target.midX, accuracy: 0.001)
        XCTAssertEqual(fitted.midY, target.midY, accuracy: 0.001)
    }

    func testFittedSignatureRectKeepsAspectForHalfTurn() {
        let target = CGRect(x: 10, y: 20, width: 200, height: 90)
        let fitted = PDFCoordinateConverter.fittedSignatureRect(
            forSignatureSize: CGSize(width: 300, height: 100),
            in: target,
            pageRotation: 180
        )

        XCTAssertEqual(fitted.width, 200, accuracy: 0.01)
        XCTAssertEqual(fitted.height, 66.6667, accuracy: 0.01)
        XCTAssertEqual(fitted.midX, target.midX, accuracy: 0.001)
        XCTAssertEqual(fitted.midY, target.midY, accuracy: 0.001)
    }

    func testNormalizedPointsForQuarterTurn() {
        let bounds = CGRect(x: 10, y: 20, width: 100, height: 50)
        let points = DrawingUtilities.normalizedPoints(
            [
                CGPoint(x: 10, y: 20),
                CGPoint(x: 110, y: 20),
                CGPoint(x: 10, y: 70)
            ],
            signatureBounds: bounds,
            pageRotation: 90
        )

        XCTAssertEqual(points[0].x, 50, accuracy: 0.001)
        XCTAssertEqual(points[0].y, 0, accuracy: 0.001)
        XCTAssertEqual(points[1].x, 50, accuracy: 0.001)
        XCTAssertEqual(points[1].y, 100, accuracy: 0.001)
        XCTAssertEqual(points[2].x, 0, accuracy: 0.001)
        XCTAssertEqual(points[2].y, 0, accuracy: 0.001)
    }

    func testNormalizedPointsForHalfTurn() {
        let bounds = CGRect(x: 10, y: 20, width: 100, height: 50)
        let points = DrawingUtilities.normalizedPoints(
            [CGPoint(x: 10, y: 20), CGPoint(x: 110, y: 70)],
            signatureBounds: bounds,
            pageRotation: 180
        )

        XCTAssertEqual(points[0].x, 100, accuracy: 0.001)
        XCTAssertEqual(points[0].y, 50, accuracy: 0.001)
        XCTAssertEqual(points[1].x, 0, accuracy: 0.001)
        XCTAssertEqual(points[1].y, 0, accuracy: 0.001)
    }

    func testNormalizedPointsForThreeQuarterTurn() {
        let bounds = CGRect(x: 10, y: 20, width: 100, height: 50)
        let points = DrawingUtilities.normalizedPoints(
            [CGPoint(x: 10, y: 20), CGPoint(x: 110, y: 20), CGPoint(x: 10, y: 70)],
            signatureBounds: bounds,
            pageRotation: 270
        )

        XCTAssertEqual(points[0].x, 0, accuracy: 0.001)
        XCTAssertEqual(points[0].y, 100, accuracy: 0.001)
        XCTAssertEqual(points[1].x, 0, accuracy: 0.001)
        XCTAssertEqual(points[1].y, 0, accuracy: 0.001)
        XCTAssertEqual(points[2].x, 50, accuracy: 0.001)
        XCTAssertEqual(points[2].y, 100, accuracy: 0.001)
    }
}
