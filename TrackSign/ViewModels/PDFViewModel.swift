import AppKit
import Combine
import PDFKit
import UniformTypeIdentifiers

@MainActor
final class PDFViewModel: ObservableObject {

    @Published private(set) var document: PDFDocument?
    @Published private(set) var documentURL: URL?
    @Published private(set) var pageCount = 0
    @Published private(set) var currentPageIndex = 0
    @Published var isSelectingArea = false
    @Published var selection: SignatureArea?
    @Published var pendingSignature: PendingSignature?
    @Published private(set) var signatureCount = 0
    @Published private(set) var isDocumentModified = false
    @Published var statusMessage = "Open a PDF to start signing."
    @Published var errorMessage: String?

    weak var containerView: PDFContainerView?

    private var appliedSignatures: [AppliedSignature] = []

    var isDocumentOpen: Bool {
        document != nil
    }

    var canSave: Bool {
        document != nil && documentURL != nil
    }

    var canUndoSignature: Bool {
        !appliedSignatures.isEmpty
    }

    /// Size of the current selection as it appears on screen. Quarter-turn
    /// pages swap width and height in page space.
    var selectionDisplaySize: CGSize? {
        guard let area = selection else { return nil }
        guard let page = document?.page(at: area.pageIndex) else { return area.rect.size }
        let rotation = DrawingUtilities.normalizedRotation(page.rotation)
        if rotation == 90 || rotation == 270 {
            return CGSize(width: area.rect.height, height: area.rect.width)
        }
        return area.rect.size
    }

    // MARK: - Document lifecycle

    func attach(container: PDFContainerView) {
        containerView = container
    }

    func detach(container: PDFContainerView) {
        if containerView === container {
            containerView = nil
        }
    }

    func openPDF() {
        if (isDocumentModified || pendingSignature != nil), !confirmDiscardChanges() {
            return
        }

        let panel = NSOpenPanel()
        panel.allowedContentTypes = [UTType.pdf]
        panel.allowsMultipleSelection = false
        panel.canChooseDirectories = false
        panel.canChooseFiles = true
        panel.message = "Choose a PDF document to sign."
        panel.prompt = "Open"

        guard panel.runModal() == .OK, let url = panel.url else { return }
        loadDocument(at: url)
    }

    func loadDocument(at url: URL) {
        do {
            let document = try PDFService.openDocument(at: url)
            self.document = document
            documentURL = url
            pageCount = document.pageCount
            currentPageIndex = 0
            selection = nil
            pendingSignature = nil
            appliedSignatures.removeAll()
            signatureCount = 0
            isSelectingArea = true
            isDocumentModified = false
            statusMessage = "Opened \(url.lastPathComponent). Drag on the page to choose the signature area."
        } catch {
            present(error)
        }
    }

    // MARK: - Selection and signature

    func updateSelection(_ area: SignatureArea?) {
        selection = area

        if let area, pendingSignature != nil {
            pendingSignature?.area = area
        }

        if let area {
            let size = selectionDisplaySize ?? area.rect.size
            let width = Int(size.width.rounded())
            let height = Int(size.height.rounded())
            statusMessage = "Selected \(width) × \(height) pt on page \(area.pageIndex + 1)."
        } else if isDocumentOpen {
            statusMessage = "Drag on a page to select where the signature will go."
        }
    }

    /// Returns true when a signature window may be presented.
    func prepareSignatureWindow() -> Bool {
        guard isDocumentOpen else {
            presentErrorMessage("Open a PDF first.")
            return false
        }
        guard selection != nil else {
            presentErrorMessage("Select an area on the PDF before drawing a signature.")
            return false
        }
        isSelectingArea = false
        return true
    }

    func commitSignature(_ signature: Signature) {
        guard let area = selection else {
            presentErrorMessage("Select an area on the PDF before drawing a signature.")
            return
        }
        guard let image = SignatureService.renderImage(for: signature, scale: 2.0) else {
            presentErrorMessage("The signature is empty.")
            return
        }
        pendingSignature = PendingSignature(signature: signature, area: area, image: image)
        statusMessage = "Preview ready. Apply the signature, adjust the area, or discard it."
    }

    func applyPendingSignature() {
        guard let pending = pendingSignature, let document else { return }
        guard let page = document.page(at: pending.area.pageIndex) else {
            presentErrorMessage("That PDF page is no longer available.")
            return
        }

        do {
            let applied = try PDFService.addSignature(
                pending.signature,
                to: page,
                pageIndex: pending.area.pageIndex,
                in: pending.area.rect
            )
            appliedSignatures.append(applied)
            signatureCount = appliedSignatures.count
            pendingSignature = nil
            selection = nil
            isSelectingArea = false
            isDocumentModified = true
            statusMessage = "Signature applied. Save the PDF to keep it."
            containerView?.annotationsChanged(onPageIndex: applied.pageIndex)
        } catch {
            present(error)
        }
    }

    func discardPendingSignature() {
        guard pendingSignature != nil else { return }
        pendingSignature = nil
        isSelectingArea = true
        statusMessage = "Signature preview discarded. Adjust the area or draw again."
    }

    func undoLastSignature() {
        guard let last = appliedSignatures.popLast(), let document else { return }
        PDFService.remove(last, from: document)
        signatureCount = appliedSignatures.count
        isDocumentModified = true
        statusMessage = "Removed the last signature."
        containerView?.annotationsChanged(onPageIndex: last.pageIndex)
    }

    // MARK: - Saving

    func savePDF() {
        guard let document, let originalURL = documentURL else { return }

        let defaultName = PDFService.suggestedFileName(for: originalURL)
        guard let destination = ExportService.chooseDestination(
            defaultName: defaultName,
            directory: originalURL.deletingLastPathComponent()
        ) else {
            return
        }

        let overwritingOriginal = destination.standardizedFileURL == originalURL.standardizedFileURL

        if overwritingOriginal, !confirmOverwrite(of: originalURL) {
            return
        }

        // Commit a pending preview only after the user has confirmed where the
        // signed PDF will go, so cancelling the save panel changes nothing.
        if pendingSignature != nil {
            applyPendingSignature()
            guard pendingSignature == nil else { return }
        }

        do {
            try ExportService.write(
                document,
                to: destination,
                overwritingOriginal: overwritingOriginal
            )
            isDocumentModified = false
            statusMessage = "Saved \(destination.lastPathComponent)."
        } catch {
            present(error)
        }
    }

    // MARK: - Navigation and zoom

    func goToPreviousPage() {
        containerView?.goToPage(currentPageIndex - 1)
    }

    func goToNextPage() {
        containerView?.goToPage(currentPageIndex + 1)
    }

    func zoomIn() {
        containerView?.zoomIn()
    }

    func zoomOut() {
        containerView?.zoomOut()
    }

    func fitPage() {
        containerView?.fitPage()
    }

    func updateCurrentPage(_ index: Int) {
        guard index >= 0 else { return }
        currentPageIndex = min(index, max(pageCount - 1, 0))
    }

    // MARK: - Errors

    func presentErrorMessage(_ message: String) {
        errorMessage = message
        statusMessage = message
    }

    func dismissError() {
        errorMessage = nil
    }

    private func present(_ error: Error) {
        presentErrorMessage(error.localizedDescription)
    }

    private func confirmOverwrite(of url: URL) -> Bool {
        let alert = NSAlert()
        alert.alertStyle = .warning
        alert.messageText = "Replace the original PDF?"
        alert.informativeText = "“\(url.lastPathComponent)” will be overwritten. This cannot be undone."
        alert.addButton(withTitle: "Replace")
        alert.addButton(withTitle: "Cancel")
        return alert.runModal() == .alertFirstButtonReturn
    }

    private func confirmDiscardChanges() -> Bool {
        let alert = NSAlert()
        alert.alertStyle = .warning
        alert.messageText = "Discard unsaved changes?"
        alert.informativeText = "Opening another PDF will discard the signatures you have not saved."
        alert.addButton(withTitle: "Discard")
        alert.addButton(withTitle: "Cancel")
        return alert.runModal() == .alertFirstButtonReturn
    }
}
