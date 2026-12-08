import XCTest
import AppKit
import PDFKit
@testable import TrackSign

final class PDFServiceTests: XCTestCase {

    func testAddSignatureCreatesInkAnnotationInsideSelection() throws {
        let document = try makeDocument(pageSizes: [CGSize(width: 612, height: 792)])
        guard let page = document.page(at: 0) else {
            return XCTFail("Missing page")
        }

        let signature = makeSignature()
        let target = CGRect(x: 100, y: 120, width: 240, height: 90)
        let applied = try PDFService.addSignature(
            signature,
            to: page,
            pageIndex: 0,
            in: target
        )

        let expected = PDFCoordinateConverter.fittedRect(for: signature.bounds.size, in: target)

        XCTAssertEqual(page.annotations.count, 1)
        XCTAssertEqual(applied.annotation.type, "Ink")
        XCTAssertTrue(applied.annotation.shouldDisplay)
        XCTAssertTrue(applied.annotation.shouldPrint)
        XCTAssertEqual(applied.annotation.bounds.minX, expected.minX, accuracy: 0.001)
        XCTAssertEqual(applied.annotation.bounds.minY, expected.minY, accuracy: 0.001)
        XCTAssertEqual(applied.annotation.bounds.width, expected.width, accuracy: 0.001)
        XCTAssertEqual(applied.annotation.bounds.height, expected.height, accuracy: 0.001)
        XCTAssertEqual(applied.annotation.bounds.midX, target.midX, accuracy: 0.001)
        XCTAssertEqual(applied.annotation.bounds.midY, target.midY, accuracy: 0.001)
        XCTAssertEqual(applied.annotation.paths?.count, signature.strokes.count)
        XCTAssertLessThanOrEqual(applied.annotation.bounds.width, target.width + 0.001)
        XCTAssertLessThanOrEqual(applied.annotation.bounds.height, target.height + 0.001)
    }

    func testAddEmptySignatureThrows() throws {
        let document = try makeDocument(pageSizes: [CGSize(width: 300, height: 400)])
        guard let page = document.page(at: 0) else {
            return XCTFail("Missing page")
        }

        XCTAssertThrowsError(try PDFService.addSignature(
            Signature(),
            to: page,
            pageIndex: 0,
            in: CGRect(x: 10, y: 10, width: 100, height: 40)
        ))
    }

    func testAddTinySelectionThrows() throws {
        let document = try makeDocument(pageSizes: [CGSize(width: 300, height: 400)])
        guard let page = document.page(at: 0) else {
            return XCTFail("Missing page")
        }

        XCTAssertThrowsError(try PDFService.addSignature(
            makeSignature(),
            to: page,
            pageIndex: 0,
            in: CGRect(x: 10, y: 10, width: 0.2, height: 0.2)
        ))
    }

    func testQuarterTurnAnnotationUsesSwappedFit() throws {
        let document = try makeDocument(
            pageSizes: [CGSize(width: 400, height: 600)],
            rotations: [90]
        )
        guard let page = document.page(at: 0) else {
            return XCTFail("Missing page")
        }

        let signature = makeSignature()
        // A 200x90 screen selection becomes a 90x200 page rectangle after a
        // quarter turn.
        let target = CGRect(x: 50, y: 100, width: 90, height: 200)
        let applied = try PDFService.addSignature(
            signature,
            to: page,
            pageIndex: 0,
            in: target
        )

        let expected = PDFCoordinateConverter.fittedSignatureRect(
            forSignatureSize: signature.bounds.size,
            in: target,
            pageRotation: 90
        )

        XCTAssertEqual(applied.annotation.bounds.minX, expected.minX, accuracy: 0.001)
        XCTAssertEqual(applied.annotation.bounds.minY, expected.minY, accuracy: 0.001)
        XCTAssertEqual(applied.annotation.bounds.width, expected.width, accuracy: 0.001)
        XCTAssertEqual(applied.annotation.bounds.height, expected.height, accuracy: 0.001)
        XCTAssertEqual(applied.annotation.bounds.midX, target.midX, accuracy: 0.001)
        XCTAssertEqual(applied.annotation.bounds.midY, target.midY, accuracy: 0.001)
        XCTAssertEqual(applied.annotation.paths?.count, signature.strokes.count)

        if let paths = applied.annotation.paths {
            for path in paths {
                XCTAssertLessThanOrEqual(path.bounds.maxX, applied.annotation.bounds.width + 0.5)
                XCTAssertLessThanOrEqual(path.bounds.maxY, applied.annotation.bounds.height + 0.5)
                XCTAssertGreaterThanOrEqual(path.bounds.minX, -0.5)
                XCTAssertGreaterThanOrEqual(path.bounds.minY, -0.5)
            }
        }
    }

    func testRemoveSignature() throws {
        let document = try makeDocument(pageSizes: [CGSize(width: 400, height: 500)])
        guard let page = document.page(at: 0) else {
            return XCTFail("Missing page")
        }

        let applied = try PDFService.addSignature(
            makeSignature(),
            to: page,
            pageIndex: 0,
            in: CGRect(x: 20, y: 20, width: 150, height: 60)
        )

        XCTAssertEqual(page.annotations.count, 1)
        PDFService.remove(applied, from: document)
        XCTAssertEqual(page.annotations.count, 0)
    }

    func testExportPreservesPagesRotationAndOtherPages() throws {
        let document = try makeDocument(
            pageSizes: [
                CGSize(width: 612, height: 792),
                CGSize(width: 500, height: 400)
            ],
            rotations: [0, 90]
        )

        guard let secondPage = document.page(at: 1) else {
            return XCTFail("Missing page")
        }

        let signature = makeSignature()
        let target = CGRect(x: 60, y: 70, width: 220, height: 90)
        let applied = try PDFService.addSignature(
            signature,
            to: secondPage,
            pageIndex: 1,
            in: target
        )

        let url = temporaryPDFURL()
        defer { try? FileManager.default.removeItem(at: url) }

        try PDFService.write(document, to: url)

        guard let reloaded = PDFDocument(url: url) else {
            return XCTFail("Exported PDF could not be reopened")
        }

        XCTAssertEqual(reloaded.pageCount, 2)
        XCTAssertEqual(reloaded.page(at: 0)?.rotation ?? 0, 0)
        XCTAssertEqual(reloaded.page(at: 1)?.rotation ?? 0, 90)
        XCTAssertEqual(reloaded.page(at: 0)?.annotations.count ?? -1, 0)
        XCTAssertEqual(reloaded.page(at: 1)?.annotations.count ?? -1, 1)

        guard let reloadedAnnotation = reloaded.page(at: 1)?.annotations.first else {
            return XCTFail("Missing exported annotation")
        }

        XCTAssertEqual(reloadedAnnotation.bounds.width, applied.annotation.bounds.width, accuracy: 0.5)
        XCTAssertEqual(reloadedAnnotation.bounds.height, applied.annotation.bounds.height, accuracy: 0.5)
        XCTAssertEqual(reloadedAnnotation.bounds.minX, applied.annotation.bounds.minX, accuracy: 0.5)
        XCTAssertEqual(reloadedAnnotation.bounds.minY, applied.annotation.bounds.minY, accuracy: 0.5)
        XCTAssertEqual(reloadedAnnotation.type, "Ink")
        XCTAssertEqual(reloadedAnnotation.paths?.count, signature.strokes.count)
    }

    func testExportDoesNotChangePageSizes() throws {
        let firstSize = CGSize(width: 612, height: 792)
        let secondSize = CGSize(width: 400, height: 400)
        let document = try makeDocument(pageSizes: [firstSize, secondSize])

        let url = temporaryPDFURL()
        defer { try? FileManager.default.removeItem(at: url) }

        try PDFService.write(document, to: url)

        guard let reloaded = PDFDocument(url: url) else {
            return XCTFail("Exported PDF could not be reopened")
        }

        XCTAssertEqual(reloaded.page(at: 0)?.bounds(for: .mediaBox).size.width ?? 0, firstSize.width, accuracy: 0.5)
        XCTAssertEqual(reloaded.page(at: 0)?.bounds(for: .mediaBox).size.height ?? 0, firstSize.height, accuracy: 0.5)
        XCTAssertEqual(reloaded.page(at: 1)?.bounds(for: .mediaBox).size.width ?? 0, secondSize.width, accuracy: 0.5)
        XCTAssertEqual(reloaded.page(at: 1)?.bounds(for: .mediaBox).size.height ?? 0, secondSize.height, accuracy: 0.5)
    }

    // MARK: - Helpers

    private func makeSignature() -> Signature {
        Signature(
            strokes: [
                SignatureStroke(points: [
                    CGPoint(x: 10, y: 10),
                    CGPoint(x: 40, y: 70),
                    CGPoint(x: 70, y: 20),
                    CGPoint(x: 100, y: 60)
                ]),
                SignatureStroke(points: [
                    CGPoint(x: 30, y: 40),
                    CGPoint(x: 90, y: 45)
                ])
            ],
            strokeWidth: 3.0
        )
    }

    private func temporaryPDFURL() -> URL {
        FileManager.default.temporaryDirectory
            .appendingPathComponent("TrackSignTests-\(UUID().uuidString).pdf")
    }

    private func makeDocument(pageSizes: [CGSize], rotations: [Int]? = nil) throws -> PDFDocument {
        let data = NSMutableData()
        var initialBox = CGRect(origin: .zero, size: pageSizes[0])

        guard let consumer = CGDataConsumer(data: data as CFMutableData),
              let context = CGContext(consumer: consumer, mediaBox: &initialBox, nil) else {
            throw TestError.contextCreationFailed
        }

        for size in pageSizes {
            let box = CGRect(origin: .zero, size: size)
            let boxData = withUnsafeBytes(of: box) { NSData(bytes: $0.baseAddress, length: $0.count) }
            context.beginPDFPage([kCGPDFContextMediaBox: boxData] as CFDictionary)
            context.setFillColor(NSColor.white.cgColor)
            context.fill(box)
            context.setFillColor(NSColor.red.cgColor)
            context.fill(CGRect(x: 20, y: 20, width: 120, height: 60))
            context.endPDFPage()
        }

        context.closePDF()

        guard let document = PDFDocument(data: data as Data) else {
            throw TestError.documentCreationFailed
        }

        if let rotations {
            for (index, rotation) in rotations.enumerated() {
                document.page(at: index)?.rotation = rotation
            }
        }

        return document
    }

    private enum TestError: Error {
        case contextCreationFailed
        case documentCreationFailed
    }
}
