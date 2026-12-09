import CoreGraphics
import XCTest
@testable import FloorcamCore

final class LiveFieldProjectionTests: XCTestCase {
  func testHorizontalProjectionFromColumnMajorTransform() {
    var matrix = [CGFloat](repeating: 0, count: 16)
    matrix[0] = 1
    matrix[5] = 1
    matrix[10] = 1
    matrix[15] = 1
    matrix[12] = FixtureLiterals.offAxisFieldCapture.x
    matrix[14] = -FixtureLiterals.offAxisFieldCapture.y

    let field = ARKitFieldProjection.horizontalCameraFieldPosition(columnMajor4x4: matrix)
    XCTAssertNotNil(field)
    XCTAssertEqual(field!.x, FixtureLiterals.offAxisFieldCapture.x, accuracy: 0.0001)
    XCTAssertEqual(field!.y, FixtureLiterals.offAxisFieldCapture.y, accuracy: 0.0001)
  }

  func testMonotonicFreshnessRejectsStaleFrame() {
    let message = LiveFrameMonotonicFreshness.rejectionMessage(
      for: .captureStill,
      frameTimestamp: 1.0,
      newestFrameTimestamp: 2.0,
      newestEligibleTimestamp: 2.0
    )
    XCTAssertNotNil(message)
    XCTAssertTrue(message!.contains("stale"))
  }

  func testMonotonicFreshnessRejectsPreEligibilityFrame() {
    let message = LiveFrameMonotonicFreshness.rejectionMessage(
      for: .recordAlignmentMark,
      frameTimestamp: 1.9,
      newestFrameTimestamp: 2.0,
      newestEligibleTimestamp: 1.0
    )
    XCTAssertNotNil(message)
    XCTAssertTrue(message!.contains("before tracking stabilized"))
  }

  func testMonotonicFreshnessAcceptsCurrentEligibleFrame() {
    let message = LiveFrameMonotonicFreshness.rejectionMessage(
      for: .captureStill,
      frameTimestamp: 2.0,
      newestFrameTimestamp: 2.0,
      newestEligibleTimestamp: 2.0
    )
    XCTAssertNil(message)
  }

  func testLiveTrackingSnapshotRejectsLimitedTracking() {
    let snapshot = LiveTrackingSnapshot(
      trackingIsNormal: false,
      worldMappingIsUsable: true,
      cameraAuthorized: true,
      worldTrackingSupported: true
    )
    XCTAssertNotNil(snapshot.rejectionMessage(for: .captureStill))
  }

  func testLiveCaptureRoundTripThroughSession() throws {
    var session = try CaptureReviewSession.loadBundledSyntheticPlan()
    try session.alignTwoKnownPoints(
      fieldA: FixtureLiterals.alignmentFieldA,
      planA: FixtureLiterals.alignmentPlanA,
      fieldB: FixtureLiterals.alignmentFieldB,
      planB: FixtureLiterals.alignmentPlanB
    )
    let photoID = "live-test-still"
    _ = try session.placeLiveCapture(fieldPosition: FixtureLiterals.offAxisFieldCapture, photoID: photoID)
    XCTAssertEqual(try session.openPin(session.allPins[0].id), photoID)
  }
}