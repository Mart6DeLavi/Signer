import SwiftUI

struct MainWindowView: View {
    @StateObject private var viewModel = PDFViewModel()

    var body: some View {
        VStack(spacing: 0) {
            ToolbarView(viewModel: viewModel, onDrawSignature: showSignatureWindow)
            Divider()
            ZStack {
                PDFViewerView(viewModel: viewModel)

                if !viewModel.isDocumentOpen {
                    emptyState
                }
            }
            .frame(minWidth: 640, minHeight: 420)
            Divider()
            statusBar
        }
        .frame(minWidth: 900, minHeight: 600)
        .alert("TrackSign", isPresented: errorBinding) {
            Button("OK", role: .cancel) {
                viewModel.dismissError()
            }
        } message: {
            Text(viewModel.errorMessage ?? "")
        }
    }

    private var errorBinding: Binding<Bool> {
        Binding(
            get: { viewModel.errorMessage != nil },
            set: { newValue in
                if !newValue {
                    viewModel.dismissError()
                }
            }
        )
    }

    private func showSignatureWindow() {
        guard viewModel.prepareSignatureWindow() else { return }
        SignatureWindowController.shared.present(initial: viewModel.pendingSignature?.signature) { signature in
            viewModel.commitSignature(signature)
        }
    }

    private var emptyState: some View {
        VStack(spacing: 14) {
            Image(systemName: "doc.text.viewfinder")
                .font(.system(size: 52, weight: .light))
                .foregroundStyle(.secondary)
            Text("Open a PDF, select an area, and sign it.")
                .font(.title3)
            Text("All processing happens on this Mac.")
                .font(.callout)
                .foregroundStyle(.secondary)
            Button("Open PDF…", action: viewModel.openPDF)
                .buttonStyle(.borderedProminent)
                .padding(.top, 4)
        }
        .padding(40)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 14))
        .padding(24)
    }

    private var statusBar: some View {
        HStack(spacing: 16) {
            Text(viewModel.statusMessage)
                .lineLimit(1)
                .truncationMode(.tail)

            Spacer(minLength: 12)

            if let size = viewModel.selectionDisplaySize {
                Text("Area \(Int(size.width.rounded())) × \(Int(size.height.rounded())) pt")
                    .monospacedDigit()
            }

            if viewModel.signatureCount > 0 {
                Text("\(viewModel.signatureCount) signature\(viewModel.signatureCount == 1 ? "" : "s")")
            }

            if viewModel.isDocumentModified {
                Text("Unsaved changes")
                    .foregroundStyle(.orange)
            }
        }
        .font(.callout)
        .foregroundStyle(.secondary)
        .padding(.horizontal, 14)
        .padding(.vertical, 7)
        .background(.bar)
    }
}
