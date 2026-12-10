import CoreGraphics
import XCTest
@testable import FloorcamCore

final class UncertainStillTests: XCTestCase {
  func testLimitedTrackingAllowsUncertainCaptureReason() {
    let snapshot = LiveTrackingSnapshot(
      trackingIsNormal: false,
      trackingIsLimited: true,
      worldMappingIsUsable: true,
      cameraAuthorized: true,
      worldTrackingSupported: true
    )
    XCTAssertFalse(snapshot.allowsPlacedCapture)
    XCTAssertNotNil(snapshot.uncertainCaptureReason)
    XCTAssertNil(snapshot.uncertainCaptureReason.flatMap { _ in snapshot.allowsPlacedCapture })
  }

  func testUnavailableTrackingRejectsUncertainCapture() {
    let snapshot = LiveTrackingSnapshot(
      trackingIsNormal: false,
      trackingIsLimited: false,
      worldMappingIsUsable: false,
      cameraAuthorized: true,
      worldTrackingSupported: true
    )
    XCTAssertNil(snapshot.uncertainCaptureReason)
  }

  func testRegisterUnplacedStillWithoutPlanPin() throws {
    var session = try CaptureReviewSession.loadBundledSyntheticPlan()
    try session.alignTwoKnownPoints(
      fieldA: FixtureLiterals.alignmentFieldA,
      planA: FixtureLiterals.alignmentPlanA,
      fieldB: FixtureLiterals.alignmentFieldB,
      planB: FixtureLiterals.alignmentPlanB
    )
    session.registerUnplacedStill(photoID: "live-unplaced-1", reason: "Tracking is limited")
    XCTAssertTrue(session.allPins.isEmpty)
    XCTAssertEqual(session.allUnplacedStills.count, 1)
    XCTAssertEqual(session.allUnplacedStills[0].photoID, "live-unplaced-1")
  }

  func testInvalidateAlignmentDemotesLivePinsPreservesSimulated() throws {
    var session = try CaptureReviewSession.loadBundledSyntheticPlan()
    try session.alignTwoKnownPoints(
      fieldA: FixtureLiterals.alignmentFieldA,
      planA: FixtureLiterals.alignmentPlanA,
      fieldB: FixtureLiterals.alignmentFieldB,
      planB: FixtureLiterals.alignmentPlanB
    )
    let simulated = try session.placeSimulatedStill(
      fieldPosition: FixtureLiterals.offAxisFieldCapture,
      photoID: FixtureLiterals.offAxisPhotoID
    )
    _ = try session.placeLiveCapture(
      fieldPosition: FixtureLiterals.offAxisFieldCapture,
      photoID: "live-mapped"
    )
    session.invalidateFieldAlignmentPreservingIndependentPins(
      unplacedReason: "Coordinate system reset"
    )
    XCTAssertEqual(session.allPins.count, 1)
    XCTAssertEqual(session.photoID(for: simulated), FixtureLiterals.offAxisPhotoID)
    XCTAssertEqual(session.allUnplacedStills.map(\.photoID), ["live-mapped"])
    XCTAssertThrowsError(try session.placeLiveCapture(fieldPosition: .zero, photoID: "x")) { error in
      XCTAssertEqual(error as? CaptureReviewError, .notAligned)
    }
  }

  func testImageFreshnessRejectsStaleWithoutEligibility() {
    let message = LiveFrameMonotonicFreshness.rejectionMessageForImageFreshness(
      for: .captureStill,
      frameTimestamp: 1.0,
      newestFrameTimestamp: 2.0
    )
    XCTAssertNotNil(message)
    XCTAssertTrue(message!.contains("stale"))
  }
}