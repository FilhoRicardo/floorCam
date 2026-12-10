import CoreGraphics
import XCTest

@MainActor
final class CaptureToReviewUITests: XCTestCase {
  override func setUpWithError() throws {
    continueAfterFailure = false
  }

  func testUnreadableLocalPDFShowsVisibleError() throws {
    let app = XCUIApplication()
    app.launchArguments += ["-UITestShowUnreadablePDFError"]
    app.launch()

    let status = app.staticTexts["plan-status"]
    XCTAssertTrue(status.waitForExistence(timeout: 5))
    XCTAssertTrue(status.label.contains("Could not read this PDF"))
  }

  func testLocalPlanRequiresReferencePointsBeforeLiveCapture() throws {
    let app = XCUIApplication()
    app.launchArguments += ["-UITestImportBundledPDFAsLocal"]
    app.launch()

    let status = app.staticTexts["plan-status"]
    XCTAssertTrue(status.waitForExistence(timeout: 5))
    XCTAssertTrue(status.label.contains("reference points"))

    let liveButton = app.buttons["open-live-iphone"]
    XCTAssertTrue(liveButton.waitForExistence(timeout: 3))
    XCTAssertFalse(liveButton.isEnabled)
  }

  func testSyntheticPlanReviewFlowWithPanZoomAndStillImage() throws {
    let app = XCUIApplication()
    app.launch()

    let plan = app.otherElements["plan-canvas"]
    XCTAssertTrue(plan.waitForExistence(timeout: 8))

    let readyToAlign = app.staticTexts["Tap alignment marks A and B on the plan."]
    XCTAssertTrue(readyToAlign.waitForExistence(timeout: 5))
    let calibrationBefore = try waitForPlanCanvasCalibration(on: plan)
    tapViewPoint(calibrationBefore.alignA, on: plan)
    let waitingForSecondPoint = app.staticTexts["Select second alignment point."]
    XCTAssertTrue(waitingForSecondPoint.waitForExistence(timeout: 5))
    let calibrationAfterFirstTap = try waitForPlanCanvasCalibration(on: plan)
    tapViewPoint(calibrationAfterFirstTap.alignB, on: plan)

    let placedPinStatus = app.staticTexts.matching(
      NSPredicate(format: "label CONTAINS %@", "Tap the pin on mark P")
    ).firstMatch
    XCTAssertTrue(placedPinStatus.waitForExistence(timeout: 5))

    let pinButton = app.buttons[FixtureLiterals.offAxisPhotoID]
    XCTAssertTrue(pinButton.waitForExistence(timeout: 5))
    let calibrationWithPin = try waitForPlanCanvasCalibration(on: plan)
    assertStoredPlanPlacement(
      pinButton,
      expectedX: FixtureLiterals.offAxisPlanMarkX,
      expectedY: FixtureLiterals.offAxisPlanMarkY
    )
    assertPinButtonCenterTracksProjectedMarkP(pinButton, on: plan, calibration: calibrationWithPin)
    pinButton.tap()

    let firstStillEvidence = try captureStillSheetEvidence(from: app)
    XCTAssertEqual(firstStillEvidence.previewLabel, "OFF-AXIS STILL")
    XCTAssertEqual(firstStillEvidence.captionLabel, FixtureLiterals.offAxisPhotoID)

    let done = app.buttons["sim-still-done"]
    XCTAssertTrue(done.waitForExistence(timeout: 2))
    done.tap()

    let stillImage = app.images["sim-still-preview"]
    XCTAssertTrue(
      waitForAbsence(of: stillImage, timeout: 3),
      "Photo sheet must be dismissed before plan pan/zoom gestures"
    )

    let calibrationPreGesture = try waitForPlanCanvasCalibration(on: plan)
    let pinPreGesture = app.buttons[FixtureLiterals.offAxisPhotoID]
    XCTAssertTrue(pinPreGesture.waitForExistence(timeout: 2))
    assertStoredPlanPlacement(
      pinPreGesture,
      expectedX: FixtureLiterals.offAxisPlanMarkX,
      expectedY: FixtureLiterals.offAxisPlanMarkY
    )
    assertPinButtonCenterTracksProjectedMarkP(pinPreGesture, on: plan, calibration: calibrationPreGesture)

    plan.pinch(withScale: 1.5, velocity: 1)
    let calibrationAfterZoom = try waitForPlanCanvasCalibration(on: plan)
    let pinAfterZoom = app.buttons[FixtureLiterals.offAxisPhotoID]
    XCTAssertTrue(pinAfterZoom.waitForExistence(timeout: 2))
    assertStoredPlanPlacement(
      pinAfterZoom,
      expectedX: FixtureLiterals.offAxisPlanMarkX,
      expectedY: FixtureLiterals.offAxisPlanMarkY
    )
    assertPinButtonCenterTracksProjectedMarkP(pinAfterZoom, on: plan, calibration: calibrationAfterZoom)

    plan.swipeUp(velocity: .slow)
    plan.swipeRight(velocity: .slow)

    let calibrationPostGesture = try waitForPlanCanvasCalibration(on: plan)
    XCTAssertFalse(
      calibrationPreGesture.pageFrame.isApproximatelyEqual(to: calibrationPostGesture.pageFrame),
      "Expected pan/zoom to change the projected page frame"
    )
    XCTAssertFalse(
      abs(calibrationPreGesture.pageFrame.width - calibrationAfterZoom.pageFrame.width) <= 0.5,
      "Expected pinch zoom to change the projected page width"
    )
    XCTAssertFalse(
      calibrationAfterZoom.pageFrame.center.isApproximatelyEqual(to: calibrationPostGesture.pageFrame.center),
      "Expected pan to move the projected page center"
    )

    let pinAfterPanZoom = app.buttons[FixtureLiterals.offAxisPhotoID]
    XCTAssertTrue(pinAfterPanZoom.waitForExistence(timeout: 5))
    XCTAssertTrue(pinAfterPanZoom.isHittable)
    assertStoredPlanPlacement(
      pinAfterPanZoom,
      expectedX: FixtureLiterals.offAxisPlanMarkX,
      expectedY: FixtureLiterals.offAxisPlanMarkY
    )
    assertPinButtonCenterTracksProjectedMarkP(pinAfterPanZoom, on: plan, calibration: calibrationPostGesture)
    pinAfterPanZoom.tap()

    let secondStillEvidence = try captureStillSheetEvidence(from: app)
    assertStillSheetEvidenceMatchesReopen(firstStillEvidence, secondStillEvidence)
  }

  private func waitForAbsence(of element: XCUIElement, timeout: TimeInterval) -> Bool {
    let deadline = Date().addingTimeInterval(timeout)
    while Date() < deadline {
      if !element.exists { return true }
      RunLoop.current.run(until: Date().addingTimeInterval(0.05))
    }
    return !element.exists
  }

  private func tapViewPoint(_ point: CGPoint, on plan: XCUIElement) {
    let size = plan.frame.size
    let normalized = CGVector(dx: point.x / size.width, dy: point.y / size.height)
    plan.coordinate(withNormalizedOffset: normalized).tap()
  }

  private func waitForPlanCanvasCalibration(on plan: XCUIElement) throws -> PlanCanvasCalibration {
    let deadline = Date().addingTimeInterval(8)
    while Date() < deadline {
      if let raw = plan.value as? String,
         let calibration = PlanCanvasCalibration(accessibilityValue: raw)
      {
        return calibration
      }
      RunLoop.current.run(until: Date().addingTimeInterval(0.05))
    }
    XCTFail("Timed out waiting for plan-canvas calibration accessibility value")
    throw NSError(domain: "FloorcamUITests", code: 1)
  }

  /// Strict check of persisted plan-space coords on the pin (production `accessibilityValue`).
  private func assertStoredPlanPlacement(_ pin: XCUIElement, expectedX: Double, expectedY: Double) {
    let parts = pin.value as? String
    XCTAssertNotNil(parts)
    let coords = parts!.split(separator: ",")
    XCTAssertEqual(coords.count, 2)
    let actualX = Double(coords[0])!
    let actualY = Double(coords[1])!
    XCTAssertEqual(actualX, expectedX, accuracy: 0.5)
    XCTAssertEqual(actualY, expectedY, accuracy: 0.5)
  }

  /// Independent screen check: pin button center vs mark P projected from calibration only.
  private func assertPinButtonCenterTracksProjectedMarkP(
    _ pin: XCUIElement,
    on plan: XCUIElement,
    calibration: PlanCanvasCalibration
  ) {
    let expectedInCanvas = calibration.projectMarkPToCanvasCoordinates()
    let expectedOnScreen = CGPoint(
      x: plan.frame.minX + expectedInCanvas.x,
      y: plan.frame.minY + expectedInCanvas.y
    )
    let actualOnScreen = CGPoint(x: pin.frame.midX, y: pin.frame.midY)
    XCTAssertEqual(
      actualOnScreen.x,
      expectedOnScreen.x,
      accuracy: FixtureLiterals.pinScreenCenterTolerancePoints,
      "Pin button screen X should track mark P after viewport transform"
    )
    XCTAssertEqual(
      actualOnScreen.y,
      expectedOnScreen.y,
      accuracy: FixtureLiterals.pinScreenCenterTolerancePoints,
      "Pin button screen Y should track mark P after viewport transform"
    )
  }

  private func captureStillSheetEvidence(from app: XCUIApplication) throws -> StillSheetEvidence {
    let preview = app.images["sim-still-preview"]
    XCTAssertTrue(preview.waitForExistence(timeout: 5))
    let caption = app.staticTexts["sim-still-caption"]
    XCTAssertTrue(caption.waitForExistence(timeout: 2))
    return StillSheetEvidence(
      previewPNG: preview.screenshot().pngRepresentation,
      previewLabel: preview.label,
      captionLabel: caption.label
    )
  }

  private func assertStillSheetEvidenceMatchesReopen(
    _ first: StillSheetEvidence,
    _ second: StillSheetEvidence
  ) {
    XCTAssertEqual(second.previewLabel, first.previewLabel, "Reopened still preview accessibility label must match")
    XCTAssertEqual(second.captionLabel, first.captionLabel, "Reopened still caption must match")
    XCTAssertEqual(
      second.previewPNG,
      first.previewPNG,
      "Reopened still preview screenshot bytes must match first presentation (same rendered bitmap)"
    )
  }
}

private struct StillSheetEvidence {
  let previewPNG: Data
  let previewLabel: String
  let captionLabel: String
}

private struct PlanCanvasCalibration {
  let pageFrame: CGRect
  let alignA: CGPoint
  let alignB: CGPoint

  init?(accessibilityValue: String) {
    var frame: CGRect?
    var a: CGPoint?
    var b: CGPoint?
    for segment in accessibilityValue.split(separator: ";") {
      let parts = segment.split(separator: ":", maxSplits: 1)
      guard parts.count == 2 else { continue }
      let key = parts[0]
      let nums = parts[1].split(separator: ",").compactMap { Double($0) }
      switch key {
      case "pageFrame":
        guard nums.count == 4 else { return nil }
        frame = CGRect(x: nums[0], y: nums[1], width: nums[2], height: nums[3])
      case "alignA":
        guard nums.count == 2 else { return nil }
        a = CGPoint(x: nums[0], y: nums[1])
      case "alignB":
        guard nums.count == 2 else { return nil }
        b = CGPoint(x: nums[0], y: nums[1])
      default:
        continue
      }
    }
    guard let frame, let a, let b else { return nil }
    pageFrame = frame
    alignA = a
    alignB = b
  }

  /// Projects fixture mark P into `plan-canvas` view space using published alignment anchors
  /// and page frame height (PDF page space: origin bottom-left, y increasing upward).
  func projectMarkPToCanvasCoordinates() -> CGPoint {
    let planAX = FixtureLiterals.alignmentPlanAX
    let planBX = FixtureLiterals.alignmentPlanBX
    let planAY = FixtureLiterals.alignmentPlanAY
    let markPx = FixtureLiterals.offAxisPlanMarkX
    let markPy = FixtureLiterals.offAxisPlanMarkY

    let viewDeltaX = alignB.x - alignA.x
    let planDeltaX = planBX - planAX
    let viewX = alignA.x + CGFloat(markPx - planAX) / CGFloat(planDeltaX) * viewDeltaX

    let planDeltaY = markPy - planAY
    let pointsPerPlanUnitY = pageFrame.height / FixtureLiterals.pageHeight
    let viewY = alignA.y - CGFloat(planDeltaY) * pointsPerPlanUnitY

    return CGPoint(x: viewX, y: viewY)
  }
}

private extension CGRect {
  var center: CGPoint {
    CGPoint(x: midX, y: midY)
  }

  func isApproximatelyEqual(to other: CGRect, accuracy: CGFloat = 0.5) -> Bool {
    abs(minX - other.minX) <= accuracy
      && abs(minY - other.minY) <= accuracy
      && abs(width - other.width) <= accuracy
      && abs(height - other.height) <= accuracy
  }
}

private extension CGPoint {
  func isApproximatelyEqual(to other: CGPoint, accuracy: CGFloat = 0.5) -> Bool {
    abs(x - other.x) <= accuracy && abs(y - other.y) <= accuracy
  }
}

private enum FixtureLiterals {
  static let offAxisPhotoID = "sim-still-off-axis"
  /// Matches `FloorcamCore.FixtureLiterals` synthetic page size (projection only).
  static let pageHeight: CGFloat = 648
  static let alignmentPlanAX: Double = 72
  static let alignmentPlanBX: Double = 432
  static let alignmentPlanAY: Double = 144
  /// Matches `FloorcamCore.FixtureLiterals.offAxisPlanMark` (independent plan mark P).
  static let offAxisPlanMarkX: Double = 216
  static let offAxisPlanMarkY: Double = 468
  /// XCTest frame vs. hand-projected center; separate from 0.5pt PDF-space storage checks.
  static let pinScreenCenterTolerancePoints: CGFloat = 3
}