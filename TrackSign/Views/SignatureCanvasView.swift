import AppKit
import SwiftUI

struct SignatureCanvasView: NSViewRepresentable {
    @ObservedObject var viewModel: SignatureViewModel

    func makeNSView(context: Context) -> SignatureCanvasNSView {
        let view = SignatureCanvasNSView()
        view.onStrokeCompleted = { stroke in
            viewModel.addStroke(stroke)
        }
        return view
    }

    func updateNSView(_ nsView: SignatureCanvasNSView, context: Context) {
        nsView.committedStrokes = viewModel.strokes
        nsView.strokeWidth = viewModel.strokeWidth
        nsView.needsDisplay = true
    }
}

final class SignatureCanvasNSView: NSView {
    var committedStrokes: [SignatureStroke] = [] {
        didSet { needsDisplay = true }
    }

    var strokeWidth: CGFloat = 3.0 {
        didSet { needsDisplay = true }
    }

    var onStrokeCompleted: ((SignatureStroke) -> Void)?

    private var currentPoints: [CGPoint] = []
    private var lastPoint: CGPoint?

    override var isFlipped: Bool { false }
    override var acceptsFirstResponder: Bool { true }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool {
        true
    }

    override func resetCursorRects() {
        addCursorRect(bounds, cursor: .crosshair)
    }

    override func draw(_ dirtyRect: NSRect) {
        super.draw(dirtyRect)

        NSColor.black.setStroke()
        NSColor.black.setFill()

        for stroke in committedStrokes {
            draw(stroke.points)
        }

        if !currentPoints.isEmpty {
            draw(currentPoints)
        }
    }

    private func draw(_ points: [CGPoint]) {
        guard !points.isEmpty else { return }
        let path = DrawingUtilities.path(for: points, lineWidth: strokeWidth)
        NSColor.black.setStroke()
        NSColor.black.setFill()
        if points.count == 1 {
            path.fill()
        }
        path.stroke()
    }

    override func mouseDown(with event: NSEvent) {
        window?.makeFirstResponder(self)
        let point = convert(event.locationInWindow, from: nil)
        currentPoints = [point]
        lastPoint = point
        needsDisplay = true
    }

    override func mouseDragged(with event: NSEvent) {
        let point = convert(event.locationInWindow, from: nil)

        if let lastPoint {
            let dx = point.x - lastPoint.x
            let dy = point.y - lastPoint.y
            if (dx * dx + dy * dy) < 1.0 {
                return
            }
        }

        currentPoints.append(point)
        lastPoint = point
        needsDisplay = true
    }

    override func mouseUp(with event: NSEvent) {
        let point = convert(event.locationInWindow, from: nil)

        if let lastPoint {
            let dx = point.x - lastPoint.x
            let dy = point.y - lastPoint.y
            if (dx * dx + dy * dy) >= 0.25 {
                currentPoints.append(point)
            }
        }

        if !currentPoints.isEmpty {
            onStrokeCompleted?(SignatureStroke(points: currentPoints))
        }

        currentPoints.removeAll()
        lastPoint = nil
        needsDisplay = true
    }
}
