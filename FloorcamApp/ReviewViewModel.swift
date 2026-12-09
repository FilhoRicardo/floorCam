import CoreGraphics
import FloorcamCore
import Foundation
import Observation
import UIKit

@MainActor
@Observable
final class ReviewViewModel {
    var viewport = ReviewViewport(scale: 1, contentOffset: .zero, pageHeight: FixtureLiterals.pageHeight)
    var pins: [PinSummary] = []
    var presentedPhoto: PresentedPhoto?
    var statusMessage = "Align two known plan points, then review pins."

    private var session: CaptureReviewSession?
    private var alignmentPlanPoints: [CGPoint] = []
    private let liveStillStore = LiveStillMemoryStore()

    struct PresentedPhoto: Identifiable {
        let id: String
        let photoID: String
        let image: UIImage
    }

    func loadFixture() {
        do {
            session = try CaptureReviewSession.loadBundledSyntheticPlan()
            alignmentPlanPoints = []
            pins = []
            presentedPhoto = nil
            statusMessage = "Tap alignment marks A and B on the plan."
        } catch {
            statusMessage = "Failed to load fixture: \(error)"
        }
    }

    func applyLiveCaptureResult(_ result: LiveCaptureResult) {
        guard !result.pins.isEmpty, !result.stills.isEmpty else { return }
        session = result.session
        alignmentPlanPoints = []
        pins = result.pins
        presentedPhoto = nil
        for (photoID, image) in result.stills {
            liveStillStore.store(image, forPhotoID: photoID)
        }
        statusMessage = "Live capture: \(result.pins.count) pin(s) on the plan. Tap a pin to open its still."
    }

    func handlePlanTap(at planPoint: CGPoint) {
        guard !pins.contains(where: { $0.photoID.hasPrefix("live-") }), var session else { return }
        if alignmentPlanPoints.count < 2 {
            alignmentPlanPoints.append(snapAlignmentTap(planPoint))
            if alignmentPlanPoints.count == 2 {
                do {
                    try session.alignTwoKnownPoints(
                        fieldA: FixtureLiterals.alignmentFieldA,
                        planA: alignmentPlanPoints[0],
                        fieldB: FixtureLiterals.alignmentFieldB,
                        planB: alignmentPlanPoints[1]
                    )
                    _ = try session.placeSimulatedStill(
                        fieldPosition: FixtureLiterals.offAxisFieldCapture,
                        photoID: FixtureLiterals.offAxisPhotoID
                    )
                    self.session = session
                    pins = session.allPins
                    statusMessage = "Simulated still placed. Tap the pin on mark P."
                } catch CaptureReviewError.degenerateAlignment(let reason) {
                    alignmentPlanPoints = []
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
            pageHeight: FixtureLiterals.pageHeight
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