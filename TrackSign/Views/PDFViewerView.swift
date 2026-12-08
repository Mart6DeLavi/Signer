import AppKit
import PDFKit
import SwiftUI

struct PDFViewerView: NSViewRepresentable {
    @ObservedObject var viewModel: PDFViewModel

    func makeCoordinator() -> Coordinator {
        Coordinator(viewModel: viewModel)
    }

    func makeNSView(context: Context) -> PDFContainerView {
        let container = PDFContainerView()
        container.delegate = context.coordinator
        viewModel.attach(container: container)
        return container
    }

    func updateNSView(_ nsView: PDFContainerView, context: Context) {
        context.coordinator.viewModel = viewModel
        nsView.update(
            document: viewModel.document,
            isSelecting: viewModel.isSelectingArea,
            selection: viewModel.selection,
            pending: viewModel.pendingSignature
        )
    }

    static func dismantleNSView(_ nsView: PDFContainerView, coordinator: Coordinator) {
        coordinator.viewModel.detach(container: nsView)
        nsView.tearDown()
    }

    @MainActor
    final class Coordinator: NSObject, PDFContainerViewDelegate {
        var viewModel: PDFViewModel

        init(viewModel: PDFViewModel) {
            self.viewModel = viewModel
        }

        func pdfContainerView(_ container: PDFContainerView, didSelect area: SignatureArea?) {
            viewModel.updateSelection(area)
        }

        func pdfContainerView(_ container: PDFContainerView, didChangePageTo index: Int) {
            viewModel.updateCurrentPage(index)
        }
    }
}

// MARK: - Container

@MainActor
protocol PDFContainerViewDelegate: AnyObject {
    func pdfContainerView(_ container: PDFContainerView, didSelect area: SignatureArea?)
    func pdfContainerView(_ container: PDFContainerView, didChangePageTo index: Int)
}

final class PDFContainerView: NSView {
    let pdfView = PDFView()
    let overlayView = SelectionOverlayView()

    weak var delegate: PDFContainerViewDelegate?

    private var pageObserver: NSObjectProtocol?
    private var scaleObserver: NSObjectProtocol?
    private var scrollObserver: NSObjectProtocol?
    private weak var observedContentView: NSView?

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        configure()
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    private func configure() {
        wantsLayer = true
        layer?.backgroundColor = NSColor.windowBackgroundColor.cgColor

        pdfView.translatesAutoresizingMaskIntoConstraints = false
        pdfView.autoScales = true
        pdfView.displayMode = .singlePageContinuous
        pdfView.displayDirection = .vertical
        pdfView.displaysPageBreaks = true
        pdfView.pageBreakMargins = NSEdgeInsets(top: 12, left: 12, bottom: 12, right: 12)
        pdfView.backgroundColor = .windowBackgroundColor

        overlayView.translatesAutoresizingMaskIntoConstraints = false
        overlayView.pdfView = pdfView
        overlayView.delegate = self

        addSubview(pdfView)
        addSubview(overlayView)

        NSLayoutConstraint.activate([
            pdfView.leadingAnchor.constraint(equalTo: leadingAnchor),
            pdfView.trailingAnchor.constraint(equalTo: trailingAnchor),
            pdfView.topAnchor.constraint(equalTo: topAnchor),
            pdfView.bottomAnchor.constraint(equalTo: bottomAnchor),

            overlayView.leadingAnchor.constraint(equalTo: pdfView.leadingAnchor),
            overlayView.trailingAnchor.constraint(equalTo: pdfView.trailingAnchor),
            overlayView.topAnchor.constraint(equalTo: pdfView.topAnchor),
            overlayView.bottomAnchor.constraint(equalTo: pdfView.bottomAnchor)
        ])

        let center = NotificationCenter.default
        pageObserver = center.addObserver(
            forName: .PDFViewPageChanged,
            object: pdfView,
            queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self else { return }
                self.overlayView.needsDisplay = true
                self.notifyPageChange()
            }
        }

        scaleObserver = center.addObserver(
            forName: .PDFViewScaleChanged,
            object: pdfView,
            queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.overlayView.needsDisplay = true
            }
        }
    }

    override func layout() {
        super.layout()
        attachScrollObservationIfNeeded()
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        DispatchQueue.main.async { [weak self] in
            self?.attachScrollObservationIfNeeded()
        }
    }

    private func attachScrollObservationIfNeeded() {
        guard scrollObserver == nil, let scrollView = findScrollView(in: pdfView) else { return }
        let contentView = scrollView.contentView
        contentView.postsBoundsChangedNotifications = true
        observedContentView = contentView
        scrollObserver = NotificationCenter.default.addObserver(
            forName: NSView.boundsDidChangeNotification,
            object: contentView,
            queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.overlayView.needsDisplay = true
            }
        }
    }

    private func findScrollView(in view: NSView) -> NSScrollView? {
        if let scrollView = view as? NSScrollView {
            return scrollView
        }
        for subview in view.subviews {
            if let found = findScrollView(in: subview) {
                return found
            }
        }
        return nil
    }

    // MARK: - Updates

    func update(
        document: PDFDocument?,
        isSelecting: Bool,
        selection: SignatureArea?,
        pending: PendingSignature?
    ) {
        if pdfView.document !== document {
            pdfView.document = document
            if document != nil {
                pdfView.autoScales = true
                pdfView.goToFirstPage(nil)
                DispatchQueue.main.async { [weak self] in
                    self?.attachScrollObservationIfNeeded()
                    self?.notifyPageChange()
                    self?.overlayView.needsDisplay = true
                }
            }
        }

        overlayView.isInteractive = isSelecting || pending != nil
        overlayView.selection = selection
        overlayView.pendingSignature = pending
        overlayView.needsDisplay = true
        window?.invalidateCursorRects(for: overlayView)
    }

    func annotationsChanged(onPageIndex index: Int) {
        if let page = pdfView.document?.page(at: index) {
            pdfView.annotationsChanged(on: page)
        }
        pdfView.layoutDocumentView()
        overlayView.needsDisplay = true
    }

    func tearDown() {
        let center = NotificationCenter.default
        [pageObserver, scaleObserver, scrollObserver].compactMap { $0 }.forEach(center.removeObserver)
        pageObserver = nil
        scaleObserver = nil
        scrollObserver = nil
        observedContentView = nil
        delegate = nil
    }

    // MARK: - Navigation and zoom

    func goToPage(_ index: Int) {
        guard let document = pdfView.document,
              index >= 0,
              index < document.pageCount,
              let page = document.page(at: index) else {
            return
        }
        pdfView.go(to: page)
    }

    func zoomIn() {
        guard pdfView.document != nil else { return }
        pdfView.autoScales = false
        pdfView.scaleFactor = min(pdfView.scaleFactor * 1.25, pdfView.maxScaleFactor)
    }

    func zoomOut() {
        guard pdfView.document != nil else { return }
        pdfView.autoScales = false
        pdfView.scaleFactor = max(pdfView.scaleFactor * 0.8, pdfView.minScaleFactor)
    }

    func fitPage() {
        pdfView.autoScales = true
    }

    private func notifyPageChange() {
        guard let document = pdfView.document, let page = pdfView.currentPage else { return }
        let index = document.index(for: page)
        guard index >= 0, index < document.pageCount else { return }
        delegate?.pdfContainerView(self, didChangePageTo: index)
    }
}

extension PDFContainerView: SelectionOverlayViewDelegate {
    func selectionOverlayView(_ overlay: SelectionOverlayView, didSelect area: SignatureArea?) {
        delegate?.pdfContainerView(self, didSelect: area)
    }
}

// MARK: - Selection overlay

@MainActor
protocol SelectionOverlayViewDelegate: AnyObject {
    func selectionOverlayView(_ overlay: SelectionOverlayView, didSelect area: SignatureArea?)
}

final class SelectionOverlayView: NSView {
    weak var pdfView: PDFView?
    weak var delegate: SelectionOverlayViewDelegate?

    var selection: SignatureArea? {
        didSet { needsDisplay = true }
    }

    var pendingSignature: PendingSignature? {
        didSet { needsDisplay = true }
    }

    var isInteractive = false {
        didSet {
            needsDisplay = true
            window?.invalidateCursorRects(for: self)
        }
    }

    private enum DragMode {
        case create
        case move
        case resize(ResizeHandle)
    }

    private enum ResizeHandle {
        case topLeft, top, topRight, right, bottomRight, bottom, bottomLeft, left
    }

    private var dragMode: DragMode?
    private var dragPage: PDFPage?
    private var dragPageIndex = 0
    private var dragStartPoint = CGPoint.zero
    private var dragStartRect = CGRect.zero
    private var interactiveRect: CGRect?

    override var isFlipped: Bool { false }
    override var acceptsFirstResponder: Bool { true }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool {
        true
    }

    override func hitTest(_ point: NSPoint) -> NSView? {
        guard isInteractive, !isHidden else { return nil }
        return super.hitTest(point)
    }

    override func resetCursorRects() {
        if isInteractive {
            addCursorRect(bounds, cursor: .crosshair)
        }
    }

    override func scrollWheel(with event: NSEvent) {
        pdfView?.scrollWheel(with: event)
    }

    override func magnify(with event: NSEvent) {
        pdfView?.magnify(with: event)
    }

    override func smartMagnify(with event: NSEvent) {
        pdfView?.smartMagnify(with: event)
    }

    // MARK: Drawing

    override func draw(_ dirtyRect: NSRect) {
        super.draw(dirtyRect)
        guard pdfView != nil else { return }

        if let pending = pendingSignature, let rect = viewRect(for: pending.area) {
            drawPreview(pending, in: rect)
        }

        if let rect = interactiveRect ?? selection.flatMap({ viewRect(for: $0) }) {
            drawSelection(rect)
        }
    }

    private func drawPreview(_ pending: PendingSignature, in selectionRect: CGRect) {
        guard let image = pending.image else { return }
        let fitted = PDFCoordinateConverter.fittedRect(for: image.size, in: selectionRect)
        image.draw(
            in: fitted,
            from: .zero,
            operation: .sourceOver,
            fraction: 0.92,
            respectFlipped: false,
            hints: nil
        )
    }

    private func drawSelection(_ rect: CGRect) {
        NSColor.systemBlue.setStroke()
        let path = NSBezierPath(rect: rect)
        path.lineWidth = isInteractive ? 1.5 : 1.0
        let dash: [CGFloat] = [6, 4]
        path.setLineDash(dash, count: dash.count, phase: 0)
        path.stroke()

        guard isInteractive else { return }

        for (_, handleRect) in handleRects(for: rect) {
            NSColor.systemBlue.setStroke()
            NSColor.white.setFill()
            let handlePath = NSBezierPath(rect: handleRect)
            handlePath.lineWidth = 1.0
            handlePath.fill()
            handlePath.stroke()
        }
    }

    // MARK: Mouse handling

    override func mouseDown(with event: NSEvent) {
        guard isInteractive, let pdfView else { return }
        window?.makeFirstResponder(self)

        let point = convert(event.locationInWindow, from: nil)
        guard let page = pdfView.page(for: point, nearest: true),
              let document = pdfView.document else {
            return
        }

        let pageIndex = document.index(for: page)
        guard pageIndex >= 0, pageIndex < document.pageCount else { return }

        dragPage = page
        dragPageIndex = pageIndex
        dragStartPoint = point

        if let area = selection,
           let rect = viewRect(for: area),
           rect.insetBy(dx: -4, dy: -4).contains(point) {
            if let handle = handle(at: point, in: rect) {
                dragMode = .resize(handle)
                dragStartRect = rect
            } else {
                dragMode = .move
                dragStartRect = rect
            }
        } else {
            dragMode = .create
            dragStartRect = CGRect(origin: point, size: .zero)
            interactiveRect = dragStartRect
        }

        needsDisplay = true
    }

    override func mouseDragged(with event: NSEvent) {
        guard let mode = dragMode, let page = dragPage, let pdfView else { return }
        let point = convert(event.locationInWindow, from: nil)

        var rect: CGRect
        switch mode {
        case .create:
            rect = CGRect(
                x: min(dragStartPoint.x, point.x),
                y: min(dragStartPoint.y, point.y),
                width: abs(point.x - dragStartPoint.x),
                height: abs(point.y - dragStartPoint.y)
            )
        case .move:
            rect = dragStartRect.offsetBy(
                dx: point.x - dragStartPoint.x,
                dy: point.y - dragStartPoint.y
            )
        case let .resize(handle):
            rect = resizedRect(dragStartRect, handle: handle, to: point)
        }

        let pageRect = pdfView.convert(page.bounds(for: pdfView.displayBox), from: page)
        let clipped = rect.intersection(pageRect)
        if !clipped.isNull, clipped.width >= 1, clipped.height >= 1 {
            rect = clipped
        }

        interactiveRect = rect
        needsDisplay = true
    }

    override func mouseUp(with event: NSEvent) {
        defer {
            dragMode = nil
            dragPage = nil
            interactiveRect = nil
            needsDisplay = true
        }

        guard let mode = dragMode,
              let page = dragPage,
              let pdfView else {
            return
        }

        let rect = interactiveRect ?? selection.flatMap { viewRect(for: $0) } ?? dragStartRect

        if rect.width < 4 || rect.height < 4 {
            if case .create = mode {
                delegate?.selectionOverlayView(self, didSelect: nil)
            }
            return
        }

        guard let pageRect = PDFCoordinateConverter.pageRect(
            fromViewRect: rect,
            pdfView: pdfView,
            page: page
        ) else {
            return
        }

        delegate?.selectionOverlayView(
            self,
            didSelect: SignatureArea(pageIndex: dragPageIndex, rect: pageRect)
        )
    }

    override func keyDown(with event: NSEvent) {
        if event.keyCode == 53 {
            delegate?.selectionOverlayView(self, didSelect: nil)
        } else {
            super.keyDown(with: event)
        }
    }

    // MARK: Geometry

    private func viewRect(for area: SignatureArea) -> CGRect? {
        guard let pdfView,
              let page = pdfView.document?.page(at: area.pageIndex) else {
            return nil
        }
        return PDFCoordinateConverter.viewRect(fromPageRect: area.rect, pdfView: pdfView, page: page)
    }

    private func handleRects(for rect: CGRect) -> [(ResizeHandle, CGRect)] {
        let size: CGFloat = 7
        let half = size / 2

        let points: [(ResizeHandle, CGPoint)] = [
            (.bottomLeft, CGPoint(x: rect.minX, y: rect.minY)),
            (.bottom, CGPoint(x: rect.midX, y: rect.minY)),
            (.bottomRight, CGPoint(x: rect.maxX, y: rect.minY)),
            (.left, CGPoint(x: rect.minX, y: rect.midY)),
            (.right, CGPoint(x: rect.maxX, y: rect.midY)),
            (.topLeft, CGPoint(x: rect.minX, y: rect.maxY)),
            (.top, CGPoint(x: rect.midX, y: rect.maxY)),
            (.topRight, CGPoint(x: rect.maxX, y: rect.maxY))
        ]

        return points.map { handle, point in
            (handle, CGRect(x: point.x - half, y: point.y - half, width: size, height: size))
        }
    }

    private func handle(at point: CGPoint, in rect: CGRect) -> ResizeHandle? {
        for (handle, handleRect) in handleRects(for: rect) {
            if handleRect.insetBy(dx: -4, dy: -4).contains(point) {
                return handle
            }
        }
        return nil
    }

    private func resizedRect(_ rect: CGRect, handle: ResizeHandle, to point: CGPoint) -> CGRect {
        var minX = rect.minX
        var maxX = rect.maxX
        var minY = rect.minY
        var maxY = rect.maxY
        let minimumSize: CGFloat = 10

        switch handle {
        case .topLeft:
            minX = min(point.x, maxX - minimumSize)
            maxY = max(point.y, minY + minimumSize)
        case .top:
            maxY = max(point.y, minY + minimumSize)
        case .topRight:
            maxX = max(point.x, minX + minimumSize)
            maxY = max(point.y, minY + minimumSize)
        case .right:
            maxX = max(point.x, minX + minimumSize)
        case .bottomRight:
            maxX = max(point.x, minX + minimumSize)
            minY = min(point.y, maxY - minimumSize)
        case .bottom:
            minY = min(point.y, maxY - minimumSize)
        case .bottomLeft:
            minX = min(point.x, maxX - minimumSize)
            minY = min(point.y, maxY - minimumSize)
        case .left:
            minX = min(point.x, maxX - minimumSize)
        }

        return CGRect(x: minX, y: minY, width: maxX - minX, height: maxY - minY)
    }
}
