import AppKit
import PDFKit
import UniformTypeIdentifiers

@MainActor
enum ExportService {

    /// Shows a save panel and returns the chosen destination URL.
    static func chooseDestination(defaultName: String, directory: URL?) -> URL? {
        let panel = NSSavePanel()
        panel.allowedContentTypes = [UTType.pdf]
        panel.canCreateDirectories = true
        panel.isExtensionHidden = false
        panel.nameFieldStringValue = defaultName
        if let directory {
            panel.directoryURL = directory
        }
        panel.message = "Save the signed PDF."
        panel.prompt = "Save"
        return panel.runModal() == .OK ? panel.url : nil
    }

    /// Writes the document. When replacing the file the document was opened
    /// from, the data is first written to a temporary file and then swapped in,
    /// so PDFKit never writes over a file it may still have mapped.
    static func write(_ document: PDFDocument, to url: URL, overwritingOriginal: Bool) throws {
        guard overwritingOriginal else {
            try PDFService.write(document, to: url)
            return
        }

        let temporaryURL = url.deletingLastPathComponent()
            .appendingPathComponent(".TrackSign-\(UUID().uuidString).pdf")
        defer { try? FileManager.default.removeItem(at: temporaryURL) }

        try PDFService.write(document, to: temporaryURL)

        guard try FileManager.default.replaceItemAt(url, withItemAt: temporaryURL) != nil else {
            throw PDFServiceError.cannotWrite(url)
        }
    }
}
