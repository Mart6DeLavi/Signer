import AppKit
import SwiftUI

/// Hosts the SwiftUI signature editor in its own native window.
final class SignatureWindowController: NSWindowController, NSWindowDelegate {
    static let shared = SignatureWindowController()

    private var signatureViewModel: SignatureViewModel?
    private var applyHandler: ((Signature) -> Void)?

    private init() {
        super.init(window: nil)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func present(initial: Signature?, onApply: @escaping (Signature) -> Void) {
        if let window, window.isVisible {
            applyHandler = onApply
            NSApp.activate(ignoringOtherApps: true)
            window.makeKeyAndOrderFront(nil)
            return
        }

        applyHandler = onApply

        let viewModel = SignatureViewModel()
        if let initial {
            viewModel.strokes = initial.strokes
            viewModel.strokeWidth = initial.strokeWidth
        }
        signatureViewModel = viewModel

        let content = SignatureWindowView(
            viewModel: viewModel,
            onCancel: { [weak self] in self?.close() },
            onApply: { [weak self] in self?.applySignature() }
        )

        let hostingController = NSHostingController(rootView: content)
        let window = NSWindow(contentViewController: hostingController)
        window.title = "Draw Signature"
        window.styleMask = [.titled, .closable, .miniaturizable]
        window.isReleasedWhenClosed = false
        window.delegate = self
        window.setContentSize(NSSize(width: 700, height: 460))
        window.center()

        self.window = window
        NSApp.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
    }

    private func applySignature() {
        guard let viewModel = signatureViewModel, !viewModel.isEmpty else { return }
        let signature = viewModel.makeSignature()
        let handler = applyHandler
        handler?(signature)
        close()
    }

    func windowWillClose(_ notification: Notification) {
        signatureViewModel = nil
        applyHandler = nil
        window = nil
    }
}
