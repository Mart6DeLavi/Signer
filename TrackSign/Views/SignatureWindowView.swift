import SwiftUI

struct SignatureWindowView: View {
    @ObservedObject var viewModel: SignatureViewModel
    var onCancel: () -> Void
    var onApply: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 4) {
                Text("Draw your signature")
                    .font(.title2)
                    .bold()
                Text("Press and drag on the trackpad to draw. macOS moves the pointer with your finger; it does not expose raw trackpad touch positions to apps.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            SignatureCanvasView(viewModel: viewModel)
                .frame(minWidth: 560, minHeight: 250)
                .background(Color.white)
                .clipShape(RoundedRectangle(cornerRadius: 8))
                .overlay(
                    RoundedRectangle(cornerRadius: 8)
                        .strokeBorder(Color(nsColor: .separatorColor), lineWidth: 1)
                )

            HStack(spacing: 12) {
                Text("Stroke")
                    .font(.callout)
                Slider(value: $viewModel.strokeWidth, in: 1.0...10.0)
                    .frame(width: 150)
                Text(String(format: "%.0f pt", viewModel.strokeWidth))
                    .font(.callout)
                    .monospacedDigit()
                    .frame(width: 46, alignment: .leading)

                Spacer()

                Button("Undo", action: viewModel.undo)
                    .disabled(!viewModel.canUndo)
                    .keyboardShortcut("z", modifiers: .command)
                Button("Clear", action: viewModel.clear)
                    .disabled(viewModel.isEmpty)
            }

            HStack {
                Text("The signature is inserted as a vector ink annotation and stays sharp at any zoom level.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)

                Spacer()

                Button("Cancel", action: onCancel)
                    .keyboardShortcut(.cancelAction)
                Button("Apply Signature", action: onApply)
                    .keyboardShortcut(.defaultAction)
                    .disabled(viewModel.isEmpty)
            }
        }
        .padding(20)
        .frame(width: 700, height: 460)
    }
}
