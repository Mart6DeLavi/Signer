import SwiftUI

struct ToolbarView: View {
    @ObservedObject var viewModel: PDFViewModel
    var onDrawSignature: () -> Void

    var body: some View {
        HStack(spacing: 10) {
            Button(action: viewModel.openPDF) {
                Label("Open PDF", systemImage: "folder")
            }
            .keyboardShortcut("o", modifiers: .command)
            .help("Open a PDF document (⌘O)")

            Divider()
                .frame(height: 22)

            Toggle(isOn: $viewModel.isSelectingArea) {
                Label("Select Area", systemImage: "rectangle.dashed")
            }
            .toggleStyle(.button)
            .disabled(!viewModel.isDocumentOpen)
            .help("Drag a rectangle on the page to choose where the signature goes")

            Button(action: onDrawSignature) {
                Label("Draw Signature", systemImage: "signature")
            }
            .disabled(!viewModel.isDocumentOpen)
            .help("Draw a signature with the trackpad")

            if viewModel.pendingSignature != nil {
                Button(action: viewModel.applyPendingSignature) {
                    Label("Apply", systemImage: "checkmark.circle")
                }
                .buttonStyle(.borderedProminent)
                .help("Insert the previewed signature into the PDF")

                Button(action: viewModel.discardPendingSignature) {
                    Label("Discard", systemImage: "xmark")
                }
                .help("Discard the signature preview")
            }

            Divider()
                .frame(height: 22)

            Button(action: viewModel.undoLastSignature) {
                Label("Undo Signature", systemImage: "arrow.uturn.backward")
            }
            .disabled(!viewModel.canUndoSignature)
            .help("Remove the last applied signature")

            Button(action: viewModel.savePDF) {
                Label("Save PDF", systemImage: "square.and.arrow.down")
            }
            .keyboardShortcut("s", modifiers: .command)
            .disabled(!viewModel.canSave)
            .help("Save the signed PDF (⌘S)")

            Spacer(minLength: 12)

            pageControls

            Divider()
                .frame(height: 22)

            zoomControls
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .background(.bar)
    }

    private var pageControls: some View {
        HStack(spacing: 4) {
            Button(action: viewModel.goToPreviousPage) {
                Image(systemName: "chevron.left")
            }
            .disabled(!viewModel.isDocumentOpen || viewModel.currentPageIndex <= 0)
            .help("Previous page")

            Text("\(viewModel.currentPageIndex + 1) / \(max(viewModel.pageCount, 1))")
                .font(.callout)
                .monospacedDigit()
                .frame(minWidth: 54)
                .help("Current page")

            Button(action: viewModel.goToNextPage) {
                Image(systemName: "chevron.right")
            }
            .disabled(!viewModel.isDocumentOpen || viewModel.currentPageIndex >= viewModel.pageCount - 1)
            .help("Next page")
        }
        .buttonStyle(.borderless)
    }

    private var zoomControls: some View {
        HStack(spacing: 4) {
            Button(action: viewModel.zoomOut) {
                Image(systemName: "minus.magnifyingglass")
            }
            .disabled(!viewModel.isDocumentOpen)
            .help("Zoom out")

            Button(action: viewModel.fitPage) {
                Image(systemName: "arrow.up.left.and.arrow.down.right")
            }
            .disabled(!viewModel.isDocumentOpen)
            .help("Fit page to window")

            Button(action: viewModel.zoomIn) {
                Image(systemName: "plus.magnifyingglass")
            }
            .disabled(!viewModel.isDocumentOpen)
            .help("Zoom in")
        }
        .buttonStyle(.borderless)
    }
}
