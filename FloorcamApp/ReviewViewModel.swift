import CoreGraphics
import FloorcamCore
import Foundation
import Observation
import UIKit

enum ReviewPlanSource: Equatable {
    case bundledSynthetic
    case local(LocalPlanDocument)
}

@MainActor
@Observable
final class ReviewViewModel {
    var viewport = ReviewViewport(scale: 1, contentOffset: .zero, pageHeight: FixtureLiterals.pageHeight)
    var pins: [PinSummary] = []
    var unplacedStills: [UnplacedStillSummary] = []
    var presentedPhoto: PresentedPhoto?
    var statusMessage = "Align two known plan points, then review pins."

    private(set) var planSource: ReviewPlanSource = .bundledSynthetic
    private(set) var planRevision = UUID()
    private(set) var planReferencePoints: [CGPoint] = []
    var selectedPageIndex = 0

    private var session: CaptureReviewSession?
    private let liveStillStore = LiveStillMemoryStore()

    struct PresentedPhoto: Identifiable {
        let id: String
        let photoID: String
        let image: UIImage
        var unplacedReason: String? = nil
    }

    var usesBundledSyntheticPlan: Bool {
        if case .bundledSynthetic = planSource { return true }
        return false
    }

    var displayPDFData: Data? {
        switch planSource {
        case .bundledSynthetic:
            if let url = FloorcamCoreResources.url(forResource: "synthetic-floor-plan", withExtension: "pdf") {
                return try? Data(contentsOf: url)
            }
            return Bundle.main.url(forResource: "synthetic-floor-plan", withExtension: "pdf").flatMap {
                try? Data(contentsOf: $0)
            }
        case let .local(document):
            return document.pdfData
        }
    }

    var displayPageIndex: Int {
        switch planSource {
        case .bundledSynthetic:
            return 0
        case let .local(document):
            return document.pageIndex
        }
    }

    var pageCount: Int {
        switch planSource {
        case .bundledSynthetic:
            return 1
        case let .local(document):
            return document.pageCount
        }
    }

    var activePageHeight: CGFloat {
        switch planSource {
        case .bundledSynthetic:
            return FixtureLiterals.pageHeight
        case let .local(document):
            return document.pageSize.height
        }
    }

    var canOpenLiveCapture: Bool {
        switch planSource {
        case .bundledSynthetic:
            return true
        case .local:
            return planReferencePoints.count == 2
        }
    }

    var liveCapturePlanContext: LiveCapturePlanContext? {
        guard case let .local(document) = planSource,
              planReferencePoints.count == 2
        else { return nil }
        return try? LiveCapturePlanContext(
            document: document,
            planReferenceA: planReferencePoints[0],
            planReferenceB: planReferencePoints[1]
        )
    }

    func loadFixture() {
        do {
            session = try CaptureReviewSession.loadBundledSyntheticPlan()
            planSource = .bundledSynthetic
            planRevision = UUID()
            selectedPageIndex = 0
            planReferencePoints = []
            pins = []
            unplacedStills = []
            presentedPhoto = nil
            statusMessage = "Tap alignment marks A and B on the plan."
        } catch {
            statusMessage = "Failed to load fixture: \(error)"
        }
    }

    /// Launch-argument hooks for UI tests (`-UITest…`); not used in normal app flows.
    func applyUITestLaunchArguments() {
        let args = ProcessInfo.processInfo.arguments
        if args.contains("-UITestShowUnreadablePDFError") {
            importLocalPDF(data: Data("not-a-pdf".utf8))
            return
        }
        if args.contains("-UITestImportBundledPDFAsLocal") {
            guard let url = FloorcamCoreResources.url(forResource: "synthetic-floor-plan", withExtension: "pdf")
                ?? Bundle.main.url(forResource: "synthetic-floor-plan", withExtension: "pdf"),
                let data = try? Data(contentsOf: url)
            else {
                statusMessage = LocalPlanDocumentError.unreadable.userMessage
                return
            }
            importLocalPDF(data: data)
        }
    }

    func importLocalPDF(data: Data) {
        do {
            let document = try LocalPlanDocument(pdfData: data, pageIndex: 0)
            planSource = .local(document)
            planRevision = UUID()
            selectedPageIndex = 0
            session = document.captureSession
            planReferencePoints = []
            pins = []
            unplacedStills = []
            presentedPhoto = nil
            if document.pageCount > 1 {
                statusMessage = "Choose a page, then tap two plan reference points before live capture."
            } else {
                statusMessage = "Tap two plan reference points on the page before live capture."
            }
        } catch let error as LocalPlanDocumentError {
            statusMessage = error.userMessage
        } catch {
            statusMessage = LocalPlanDocumentError.unreadable.userMessage
        }
    }

    func selectPage(index: Int) {
        guard case let .local(document) = planSource else { return }
        do {
            let updated = try document.withPageIndex(index)
            planSource = .local(updated)
            planRevision = UUID()
            selectedPageIndex = index
            session = updated.captureSession
            planReferencePoints = []
            pins = []
            unplacedStills = []
            presentedPhoto = nil
            statusMessage = "Tap two plan reference points on this page before live capture."
        } catch let error as LocalPlanDocumentError {
            statusMessage = error.userMessage
        } catch {
            statusMessage = LocalPlanDocumentError.unreadable.userMessage
        }
    }

    func applyLiveCaptureResult(_ result: LiveCaptureResult) {
        guard (!result.pins.isEmpty || !result.unplacedStills.isEmpty), !result.stills.isEmpty else { return }
        session = result.session
        planReferencePoints = []
        pins = result.pins
        unplacedStills = result.unplacedStills
        presentedPhoto = nil
        for (photoID, image) in result.stills {
            liveStillStore.store(image, forPhotoID: photoID)
        }
        if result.unplacedStills.isEmpty {
            statusMessage = "Live capture: \(result.pins.count) pin(s) on the plan. Tap a pin to open its still."
        } else if result.pins.isEmpty {
            statusMessage =
                "Live capture: \(result.unplacedStills.count) unplaced still(s) for review (no plan pins)."
        } else {
            statusMessage =
                "Live capture: \(result.pins.count) pin(s), \(result.unplacedStills.count) unplaced still(s). Tap to review."
        }
    }

    func handlePlanTap(at planPoint: CGPoint) {
        guard !pins.contains(where: { $0.photoID.hasPrefix("live-") }), var session else { return }

        switch planSource {
        case .bundledSynthetic:
            handleSyntheticPlanTap(at: planPoint, session: &session)
        case .local:
            handleLocalPlanTap(at: planPoint)
            self.session = session
        }
    }

    private func handleLocalPlanTap(at planPoint: CGPoint) {
        if planReferencePoints.count < 2 {
            if planReferencePoints.count == 1 {
                do {
                    try PlanReferenceValidation.validate(planA: planReferencePoints[0], planB: planPoint)
                } catch let error as PlanReferenceSelectionError {
                    statusMessage = error.userMessage
                    return
                } catch {
                    statusMessage = "Could not use that reference point."
                    return
                }
            }
            planReferencePoints.append(planPoint)
            if planReferencePoints.count == 2 {
                statusMessage = "Reference points set. Open Live iPhone and record field marks A and B."
            } else {
                statusMessage = "Tap the second plan reference point."
            }
        }
    }

    private func handleSyntheticPlanTap(at planPoint: CGPoint, session: inout CaptureReviewSession) {
        if planReferencePoints.count < 2 {
            planReferencePoints.append(snapAlignmentTap(planPoint))
            if planReferencePoints.count == 2 {
                do {
                    try session.alignTwoKnownPoints(
                        fieldA: FixtureLiterals.alignmentFieldA,
                        planA: planReferencePoints[0],
                        fieldB: FixtureLiterals.alignmentFieldB,
                        planB: planReferencePoints[1]
                    )
                    _ = try session.placeSimulatedStill(
                        fieldPosition: FixtureLiterals.offAxisFieldCapture,
                        photoID: FixtureLiterals.offAxisPhotoID
                    )
                    self.session = session
                    pins = session.allPins
                    statusMessage = "Simulated still placed. Tap the pin on mark P."
                } catch CaptureReviewError.degenerateAlignment(let reason) {
                    planReferencePoints = []
                    statusMessage = "Alignment rejected: \(reason)"
                } catch {
                    statusMessage = "Alignment failed: \(error)"
                }
            } else {
                statusMessage = "Select second alignment point."
            }
        }
    }

    func updateViewport(scale: CGFloat, contentOffset: CGPoint) {
        viewport = ReviewViewport(
            scale: scale,
            contentOffset: contentOffset,
            pageHeight: activePageHeight
        )
    }

    private func snapAlignmentTap(_ planPoint: CGPoint) -> CGPoint {
        let candidates = [FixtureLiterals.alignmentPlanA, FixtureLiterals.alignmentPlanB]
        let snapRadius: CGFloat = 28
        for mark in candidates {
            if hypot(planPoint.x - mark.x, planPoint.y - mark.y) <= snapRadius {
                return mark
            }
        }
        return planPoint
    }

    func openUnplacedStill(photoID: String) {
        guard let still = unplacedStills.first(where: { $0.photoID == photoID }) else { return }
        guard let image = liveStillStore.image(forPhotoID: photoID) else {
            statusMessage = "Missing still image for \(photoID)"
            return
        }
        presentedPhoto = PresentedPhoto(
            id: photoID, photoID: photoID, image: image, unplacedReason: still.reason
        )
    }

    func openPin(photoID: String) {
        guard var session else { return }
        guard let pin = pins.first(where: { $0.photoID == photoID }) else { return }
        do {
            _ = try session.openPin(pin.id)
            self.session = session
            let image: UIImage?
            if let live = liveStillStore.image(forPhotoID: photoID) {
                image = live
            } else if let name = SimulatedStillCatalog.bundledImageName(forPhotoID: photoID),
                      let url = bundledSimulatedStillURL(named: name)
            {
                image = UIImage(contentsOfFile: url.path)
            } else {
                image = nil
            }
            guard let image else {
                statusMessage = "Missing still image for \(photoID)"
                return
            }
            presentedPhoto = PresentedPhoto(id: photoID, photoID: photoID, image: image)
        } catch {
            statusMessage = "Could not open pin: \(error)"
        }
    }

    private func bundledSimulatedStillURL(named name: String) -> URL? {
        if let url = FloorcamCoreResources.url(forResource: name, withExtension: "png") {
            return url
        }
        return Bundle.main.url(forResource: name, withExtension: "png")
    }
}