import FloorcamCore
import PDFKit
import SwiftUI

struct PlanReviewScreen: View {
    @State private var model = ReviewViewModel()
    @State private var showLiveCapture = false

    var body: some View {
        @Bindable var model = model
        VStack(spacing: 8) {
            Text(model.statusMessage)
                .font(.footnote)
                .multilineTextAlignment(.center)
                .padding(.horizontal)
            PlanPDFCanvas(model: model)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .clipShape(RoundedRectangle(cornerRadius: 8))
                .padding()
        }
        .onAppear { model.loadFixture() }
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button("Live iPhone") { showLiveCapture = true }
                    .accessibilityIdentifier("open-live-iphone")
            }
        }
        .fullScreenCover(isPresented: $showLiveCapture) {
            LiveCaptureView { result in
                model.applyLiveCaptureResult(result)
            }
        }
        .sheet(item: $model.presentedPhoto) { photo in
            PhotoSheetView(
                photoID: photo.photoID,
                image: photo.image,
                isLiveCapture: photo.photoID.hasPrefix("live-")
            )
        }
    }
}

private struct PlanPDFCanvas: UIViewRepresentable {
    let model: ReviewViewModel

    func makeCoordinator() -> Coordinator { Coordinator(model: model) }

    func makeUIView(context: Context) -> PDFView {
        let pdfView = ObservingPDFView()
        pdfView.accessibilityIdentifier = "plan-canvas"
        pdfView.autoScales = true
        pdfView.displayMode = .singlePage
        pdfView.displayDirection = .vertical
        if let url = FloorcamCoreResources.url(forResource: "synthetic-floor-plan", withExtension: "pdf"),
           let doc = PDFDocument(url: url)
        {
            pdfView.document = doc
        }
        pdfView.onViewportChange = { [weak coordinator = context.coordinator] view in
            coordinator?.syncViewport(from: view)
            coordinator?.syncPinButtons()
        }
        pdfView.onLayout = { [weak coordinator = context.coordinator] in
            coordinator?.syncPinButtons()
        }
        let overlay = PinPassThroughOverlay()
        overlay.isUserInteractionEnabled = true
        overlay.backgroundColor = .clear
        overlay.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        pdfView.addSubview(overlay)
        context.coordinator.pinOverlay = overlay

        let tap = UITapGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.planTapped(_:)))
        tap.delegate = context.coordinator
        pdfView.addGestureRecognizer(tap)
        context.coordinator.pdfView = pdfView
        return pdfView
    }

    func updateUIView(_ uiView: PDFView, context: Context) {
        context.coordinator.model = model
        context.coordinator.syncPinButtons()
    }

    @MainActor
    final class Coordinator: NSObject, UIGestureRecognizerDelegate {
        var model: ReviewViewModel
        weak var pdfView: PDFView?
        weak var pinOverlay: PinPassThroughOverlay?
        private var pinButtons: [String: UIButton] = [:]

        init(model: ReviewViewModel) {
            self.model = model
        }

        func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldReceive touch: UITouch) -> Bool {
            guard let pinOverlay else { return true }
            let location = touch.location(in: pinOverlay)
            guard let hit = pinOverlay.hitTest(location, with: nil) else { return true }
            return !(hit is UIButton)
        }

        @objc func planTapped(_ recognizer: UITapGestureRecognizer) {
            guard let pdfView, let page = pdfView.currentPage else { return }
            let pagePoint = pdfView.convert(recognizer.location(in: pdfView), to: page)
            model.handlePlanTap(at: pagePoint)
            syncPinButtons()
        }

        func syncPinButtons() {
            guard let pdfView, let page = pdfView.currentPage, let pinOverlay else { return }
            pdfView.accessibilityValue = PlanCanvasAccessibility.canvasValue(pdfView: pdfView, page: page)
            if pinOverlay.frame != pdfView.bounds {
                pinOverlay.frame = pdfView.bounds
            }

            let activePhotoIDs = Set(model.pins.map(\.photoID))
            for photoID in pinButtons.keys where !activePhotoIDs.contains(photoID) {
                pinButtons[photoID]?.removeFromSuperview()
                pinButtons.removeValue(forKey: photoID)
            }

            for pin in model.pins {
                let button: UIButton
                if let existing = pinButtons[pin.photoID] {
                    button = existing
                } else {
                    let photoID = pin.photoID
                    let action = UIAction { [weak self] _ in
                        self?.model.openPin(photoID: photoID)
                    }
                    button = PlanPinOverlay.makePinButton(
                        photoID: photoID,
                        planPosition: pin.planPosition,
                        action: action
                    )
                    pinOverlay.addSubview(button)
                    pinButtons[pin.photoID] = button
                }
                PlanPinOverlay.layoutPinButton(button, planPosition: pin.planPosition, in: pdfView, page: page)
            }
        }

        func syncViewport(from pdfView: PDFView) {
            guard let page = pdfView.currentPage else { return }
            let scale = pdfView.scaleFactor
            let visible = pdfView.convert(pdfView.bounds, to: page)
            let pageHeight = page.bounds(for: .mediaBox).height
            let offset = CGPoint(x: -visible.origin.x * scale, y: (pageHeight - visible.maxY) * scale)
            model.updateViewport(scale: scale, contentOffset: offset)
        }
    }
}

/// Observes `PDFView` scale and internal document scroll (pan/zoom) without polling timers.
@MainActor
private final class ObservingPDFView: PDFView {
    var onViewportChange: ((PDFView) -> Void)?
    var onLayout: (() -> Void)?

    private var scaleObservation: NSKeyValueObservation?
    private var boundsObservation: NSKeyValueObservation?
    private var scrollOffsetObservation: NSKeyValueObservation?
    private var scrollZoomObservation: NSKeyValueObservation?
    private var scaleChangedObserver: NSObjectProtocol?
    private var didConfigureZoomLimits = false

    override func layoutSubviews() {
        super.layoutSubviews()
        configureZoomLimitsIfNeeded()
        attachDocumentScrollObserverIfNeeded()
        onLayout?()
    }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        guard window != nil else { return }
        scaleObservation = observe(\.scaleFactor, options: [.new]) { [weak self] view, _ in
            self?.onViewportChange?(view)
        }
        boundsObservation = observe(\.bounds, options: [.new]) { [weak self] view, _ in
            self?.onViewportChange?(view)
        }
        if scaleChangedObserver == nil {
            scaleChangedObserver = NotificationCenter.default.addObserver(
                forName: .PDFViewScaleChanged,
                object: self,
                queue: .main
            ) { [weak self] _ in
                guard let self else { return }
                self.onViewportChange?(self)
            }
        }
        configureZoomLimitsIfNeeded()
        attachDocumentScrollObserverIfNeeded()
        onViewportChange?(self)
    }

    /// After the document lays out, pin zoom range to fit-scale so pinch can change `scaleFactor`.
    private func configureZoomLimitsIfNeeded() {
        guard document != nil, bounds.width > 1, bounds.height > 1, !didConfigureZoomLimits else { return }
        let fit = scaleFactorForSizeToFit
        guard fit.isFinite, fit > 0 else { return }
        minScaleFactor = fit
        maxScaleFactor = fit * 4
        scaleFactor = fit
        autoScales = false
        didConfigureZoomLimits = true
        onViewportChange?(self)
    }

    /// Outer `bounds` KVO misses PDFKit's internal scroll; observe the document scroll view instead.
    private func attachDocumentScrollObserverIfNeeded() {
        guard scrollOffsetObservation == nil,
              let scrollView = firstSubview(ofType: UIScrollView.self)
        else { return }
        scrollOffsetObservation = scrollView.observe(\.contentOffset, options: [.new]) { [weak self] _, _ in
            guard let self else { return }
            self.onViewportChange?(self)
        }
        scrollZoomObservation = scrollView.observe(\.zoomScale, options: [.new]) { [weak self] _, _ in
            guard let self else { return }
            self.onViewportChange?(self)
        }
    }
}

private extension UIView {
    func firstSubview<T: UIView>(ofType type: T.Type) -> T? {
        if let match = self as? T { return match }
        for subview in subviews {
            if let found = subview.firstSubview(ofType: type) { return found }
        }
        return nil
    }
}