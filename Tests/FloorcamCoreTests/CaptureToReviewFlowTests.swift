import CoreGraphics
import XCTest
@testable import FloorcamCore

final class CaptureToReviewFlowTests: XCTestCase {
    func testOffAxisPinLandsOnIndependentPlanMarkAfterTwoPointAlignment() throws {
        var session = try CaptureReviewSession.loadBundledSyntheticPlan()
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
        XCTAssertEqual(planPoint.x, FixtureLiterals.offAxisPlanMark.x, accuracy: 0.5)
        XCTAssertEqual(planPoint.y, FixtureLiterals.offAxisPlanMark.y, accuracy: 0.5)
    }

    func testPinStaysOnMarkThroughZoomAndPan() throws {
        var session = try CaptureReviewSession.loadBundledSyntheticPlan()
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
        let viewportA = ReviewViewport(
            scale: 2,
            contentOffset: CGPoint(x: 50, y: 30),
            pageHeight: FixtureLiterals.pageHeight
        )
        let viewA = session.viewPosition(for: pin, viewport: viewportA)
        XCTAssertEqual(viewA.x, FixtureLiterals.offAxisViewAtZoom2Pan50_30.x, accuracy: 0.5)
        XCTAssertEqual(viewA.y, FixtureLiterals.offAxisViewAtZoom2Pan50_30.y, accuracy: 0.5)

        let viewportB = ReviewViewport(
            scale: 2,
            contentOffset: CGPoint(x: 100, y: 60),
            pageHeight: FixtureLiterals.pageHeight
        )
        let viewB = session.viewPosition(for: pin, viewport: viewportB)
        XCTAssertEqual(viewB.x, FixtureLiterals.offAxisViewAtZoom2Pan100_60.x, accuracy: 0.5)
        XCTAssertEqual(viewB.y, FixtureLiterals.offAxisViewAtZoom2Pan100_60.y, accuracy: 0.5)
    }

    func testRejectsDegeneratePlanReferenceSpacing() throws {
        var session = try CaptureReviewSession.loadBundledSyntheticPlan()
        XCTAssertThrowsError(
            try session.alignTwoKnownPoints(
                fieldA: FixtureLiterals.alignmentFieldA,
                planA: FixtureLiterals.alignmentPlanA,
                fieldB: FixtureLiterals.alignmentFieldB,
                planB: CGPoint(x: FixtureLiterals.alignmentPlanA.x + 0.01, y: FixtureLiterals.alignmentPlanA.y)
            )
        ) { error in
            XCTAssertEqual(error as? CaptureReviewError, .degenerateAlignment("plan reference points are too close"))
        }
    }

    func testCustomPlanReferencesAlignWithoutFixtureMarks() throws {
        let pdf = try Data(contentsOf: XCTUnwrap(FloorcamCoreResources.url(
            forResource: "synthetic-floor-plan",
            withExtension: "pdf"
        )))
        let document = try LocalPlanDocument(pdfData: pdf, pageIndex: 0)
        let planA = CGPoint(x: 72, y: 144)
        let planB = CGPoint(x: 432, y: 144)
        var session = document.captureSession
        try session.alignTwoKnownPoints(
            fieldA: FixtureLiterals.alignmentFieldA,
            planA: planA,
            fieldB: FixtureLiterals.alignmentFieldB,
            planB: planB
        )
        let pin = try session.placeSimulatedStill(
            fieldPosition: FixtureLiterals.offAxisFieldCapture,
            photoID: "local-plan-still"
        )
        let planPoint = session.planPosition(for: pin)
        XCTAssertEqual(planPoint.x, FixtureLiterals.offAxisPlanMark.x, accuracy: 0.5)
        XCTAssertEqual(planPoint.y, FixtureLiterals.offAxisPlanMark.y, accuracy: 0.5)
    }

    func testOpeningPinReturnsBundledPhotoID() throws {
        var session = try CaptureReviewSession.loadBundledSyntheticPlan()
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
        let opened = try session.openPin(pin)
        XCTAssertEqual(opened, FixtureLiterals.offAxisPhotoID)
    }
}