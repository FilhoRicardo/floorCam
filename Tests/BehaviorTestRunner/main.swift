import CoreGraphics
import Foundation
#if SWIFT_PACKAGE
import FloorcamCore
#endif

@main
enum BehaviorTestRunner {
    static func main() {
        do {
            try runCaptureToReviewBehaviorTests()
            print("PASS: all behavior tests")
        } catch {
            fputs("FAIL: \(error)\n", stderr)
            exit(1)
        }
    }

    private static func fixturePDFURL() -> URL {
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .appendingPathComponent("Sources/FloorcamCore/Resources/synthetic-floor-plan.pdf")
    }

    private static func runCaptureToReviewBehaviorTests() throws {
        let pdfURL = fixturePDFURL()
        guard FileManager.default.fileExists(atPath: pdfURL.path) else {
            throw TestFailure("missing synthetic PDF at \(pdfURL.path)")
        }
        let pdf = try Data(contentsOf: pdfURL)
        var session = CaptureReviewSession(planPDF: pdf)

        try session.alignTwoKnownPoints(
            fieldA: FixtureLiterals.alignmentFieldA,
            planA: FixtureLiterals.alignmentPlanA,
            fieldB: FixtureLiterals.alignmentFieldB,
            planB: FixtureLiterals.alignmentPlanB
        )
        let pin = try session.placeSimulatedStill(
            fieldPosition: FixtureLiterals.offAxisFieldCapture,
            photoID: FixtureLiterals.offAxisPhotoID
        )
        let planPoint = session.planPosition(for: pin)
        try assertClose(planPoint.x, FixtureLiterals.offAxisPlanMark.x)
        try assertClose(planPoint.y, FixtureLiterals.offAxisPlanMark.y)

        let viewportA = ReviewViewport(
            scale: 2,
            contentOffset: CGPoint(x: 50, y: 30),
            pageHeight: FixtureLiterals.pageHeight
        )
        let viewA = session.viewPosition(for: pin, viewport: viewportA)
        try assertClose(viewA.x, FixtureLiterals.offAxisViewAtZoom2Pan50_30.x)
        try assertClose(viewA.y, FixtureLiterals.offAxisViewAtZoom2Pan50_30.y)

        let viewportB = ReviewViewport(
            scale: 2,
            contentOffset: CGPoint(x: 100, y: 60),
            pageHeight: FixtureLiterals.pageHeight
        )
        let viewB = session.viewPosition(for: pin, viewport: viewportB)
        try assertClose(viewB.x, FixtureLiterals.offAxisViewAtZoom2Pan100_60.x)
        try assertClose(viewB.y, FixtureLiterals.offAxisViewAtZoom2Pan100_60.y)

        let opened = try session.openPin(pin)
        guard opened == FixtureLiterals.offAxisPhotoID else {
            throw TestFailure("opened wrong photo: \(opened)")
        }

        var matrix = [CGFloat](repeating: 0, count: 16)
        matrix[0] = 1
        matrix[5] = 1
        matrix[10] = 1
        matrix[15] = 1
        matrix[12] = FixtureLiterals.offAxisFieldCapture.x
        matrix[14] = -FixtureLiterals.offAxisFieldCapture.y
        guard let projected = ARKitFieldProjection.horizontalCameraFieldPosition(columnMajor4x4: matrix) else {
            throw TestFailure("ARKit horizontal projection failed")
        }
        try assertClose(projected.x, FixtureLiterals.offAxisFieldCapture.x)
        try assertClose(projected.y, FixtureLiterals.offAxisFieldCapture.y)

        var liveSession = CaptureReviewSession(planPDF: pdf)
        try liveSession.alignTwoKnownPoints(
            fieldA: FixtureLiterals.alignmentFieldA,
            planA: FixtureLiterals.alignmentPlanA,
            fieldB: FixtureLiterals.alignmentFieldB,
            planB: FixtureLiterals.alignmentPlanB
        )
        let livePin = try liveSession.placeLiveCapture(
            fieldPosition: FixtureLiterals.offAxisFieldCapture,
            photoID: "live-behavior-still"
        )
        let livePlan = liveSession.planPosition(for: livePin)
        try assertClose(livePlan.x, FixtureLiterals.offAxisPlanMark.x)
        try assertClose(livePlan.y, FixtureLiterals.offAxisPlanMark.y)

        guard LiveFrameMonotonicFreshness.hasRecentDelivery(receivedAt: 12, now: 12.1),
              !LiveFrameMonotonicFreshness.hasRecentDelivery(receivedAt: 12, now: 13),
              !LiveFrameMonotonicFreshness.hasRecentDelivery(receivedAt: nil, now: 13)
        else { throw TestFailure("stopped or absent AR frame stream must not be eligible") }

        try runLocalPlanDocumentBehaviorTests(pdf: pdf)

        let stale = LiveFrameMonotonicFreshness.rejectionMessage(
            for: .captureStill,
            frameTimestamp: 0.5,
            newestFrameTimestamp: 1.0,
            newestEligibleTimestamp: 1.0
        )
        if stale == nil || !stale!.contains("stale") {
            throw TestFailure("expected stale frame rejection")
        }

        try runUncertainStillBehaviorTests(pdf: pdf)
    }

    private static func runUncertainStillBehaviorTests(pdf: Data) throws {
        var session = CaptureReviewSession(planPDF: pdf)
        try session.alignTwoKnownPoints(
            fieldA: FixtureLiterals.alignmentFieldA,
            planA: FixtureLiterals.alignmentPlanA,
            fieldB: FixtureLiterals.alignmentFieldB,
            planB: FixtureLiterals.alignmentPlanB
        )
        _ = try session.placeSimulatedStill(
            fieldPosition: FixtureLiterals.offAxisFieldCapture,
            photoID: FixtureLiterals.offAxisPhotoID
        )
        _ = try session.placeLiveCapture(
            fieldPosition: FixtureLiterals.offAxisFieldCapture,
            photoID: "live-before-reset"
        )
        session.invalidateFieldAlignmentPreservingIndependentPins(unplacedReason: "reset")
        guard session.allPins.count == 1,
              session.allUnplacedStills.count == 1,
              session.allUnplacedStills[0].photoID == "live-before-reset"
        else {
            throw TestFailure("expected simulated pin kept and live pin demoted")
        }

        let limited = LiveTrackingSnapshot(
            trackingIsNormal: false,
            trackingIsLimited: true,
            worldMappingIsUsable: true,
            cameraAuthorized: true,
            worldTrackingSupported: true
        )
        guard limited.uncertainCaptureReason != nil, !limited.allowsPlacedCapture else {
            throw TestFailure("limited tracking should allow uncertain still reason")
        }
    }

    private static func runLocalPlanDocumentBehaviorTests(pdf: Data) throws {
        if (try? LocalPlanDocument(pdfData: Data("bad".utf8), pageIndex: 0)) != nil {
            throw TestFailure("expected unreadable PDF rejection")
        }
        do {
            _ = try LocalPlanDocument(pdfData: pdf, pageIndex: 99)
            throw TestFailure("expected unavailable page rejection")
        } catch let error as LocalPlanDocumentError {
            guard error == .pageUnavailable(requested: 99, pageCount: 1) else {
                throw TestFailure("unexpected page error: \(error)")
            }
        }
        let document = try LocalPlanDocument(pdfData: pdf, pageIndex: 0)
        guard document.pdfData == pdf else {
            throw TestFailure("local plan must preserve original PDF bytes")
        }
        let planA = FixtureLiterals.alignmentPlanA
        let planB = FixtureLiterals.alignmentPlanB
        try PlanReferenceValidation.validate(planA: planA, planB: planB)
        let context = try LiveCapturePlanContext(document: document, planReferenceA: planA, planReferenceB: planB)
        var session = CaptureReviewSession(planPDF: context.planPDF)
        try session.alignTwoKnownPoints(
            fieldA: FixtureLiterals.alignmentFieldA,
            planA: context.planReferenceA,
            fieldB: FixtureLiterals.alignmentFieldB,
            planB: context.planReferenceB
        )
        let pin = try session.placeLiveCapture(
            fieldPosition: FixtureLiterals.offAxisFieldCapture,
            photoID: "live-local-plan-context"
        )
        let livePlan = session.planPosition(for: pin)
        try assertClose(livePlan.x, FixtureLiterals.offAxisPlanMark.x)
        try assertClose(livePlan.y, FixtureLiterals.offAxisPlanMark.y)
    }

    private static func assertClose(_ actual: CGFloat, _ expected: CGFloat, tolerance: CGFloat = 0.5) throws {
        guard abs(actual - expected) <= tolerance else {
            throw TestFailure("expected \(expected), got \(actual)")
        }
    }
}

struct TestFailure: Error, CustomStringConvertible {
    let message: String
    init(_ message: String) { self.message = message }
    var description: String { message }
}