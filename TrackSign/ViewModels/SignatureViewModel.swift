import Combine
import CoreGraphics
import Foundation

final class SignatureViewModel: ObservableObject {
    @Published var strokes: [SignatureStroke] = []
    @Published var strokeWidth: CGFloat = 3.0

    var isEmpty: Bool {
        strokes.allSatisfy { $0.points.isEmpty }
    }

    var canUndo: Bool {
        !strokes.isEmpty
    }

    func addStroke(_ stroke: SignatureStroke) {
        guard !stroke.points.isEmpty else { return }
        strokes.append(stroke)
    }

    func undo() {
        guard !strokes.isEmpty else { return }
        strokes.removeLast()
    }

    func clear() {
        strokes.removeAll()
    }

    func makeSignature() -> Signature {
        Signature(strokes: strokes, strokeWidth: strokeWidth)
    }
}
