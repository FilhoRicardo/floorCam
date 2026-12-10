import ARKit
import AVFoundation
import FloorcamCore
import Observation
import UIKit

struct LiveCaptureResult {
  var session: CaptureReviewSession
  var pins: [PinSummary]
  var unplacedStills: [UnplacedStillSummary]
  var stills: [String: UIImage]
}

@MainActor
@Observable
final class LiveCaptureViewModel: NSObject {
  var previewImage: UIImage?
  var statusMessage = "Checking device…"
  var rejectionBanner: String?
  var isSessionRunning = false
  var recordedFieldA: CGPoint?
  var recordedFieldB: CGPoint?
  var capturedPinCount = 0
  var capturedUnplacedCount = 0

  var canCommitLiveSession: Bool {
    (capturedPinCount > 0 || capturedUnplacedCount > 0) && !stillImages.isEmpty
  }

  private var arSession = ARSession()
  private var newestFrameTimestamp: TimeInterval?
  private var newestEligibleTimestamp: TimeInterval?
  private var lastFrameDeliveryUptime: TimeInterval?
  private var cameraAuthorized = false
  private let worldTrackingSupported = ARWorldTrackingConfiguration.isSupported

  private var captureSession: CaptureReviewSession?
  private var activeLocalPlanContext: LiveCapturePlanContext?
  private var planAlignmentA = FixtureLiterals.alignmentPlanA
  private var planAlignmentB = FixtureLiterals.alignmentPlanB
  private var stillImages: [String: UIImage] = [:]
  private var onFinish: ((LiveCaptureResult) -> Void)?

  var arViewSession: ARSession { arSession }

  func begin(
    localPlanContext: LiveCapturePlanContext? = nil,
    onFinish: @escaping (LiveCaptureResult) -> Void
  ) {
    self.onFinish = onFinish
    refreshAuthorization()
    activeLocalPlanContext = localPlanContext
    reloadCaptureSession()
    startSessionIfPossible()
  }

  func pauseAndTeardown() {
    arSession.pause()
    isSessionRunning = false
    clearFrameEligibility(clearPreview: true)
  }

  func dismissWithResults() {
    guard canCommitLiveSession, let captureSession, let onFinish else { return }
    let result = LiveCaptureResult(
      session: captureSession,
      pins: captureSession.allPins,
      unplacedStills: captureSession.allUnplacedStills,
      stills: stillImages
    )
    pauseAndTeardown()
    onFinish(result)
  }

  private func reloadCaptureSession() {
    if let context = activeLocalPlanContext {
      captureSession = CaptureReviewSession(planPDF: context.planPDF)
      planAlignmentA = context.planReferenceA
      planAlignmentB = context.planReferenceB
      return
    }
    do {
      captureSession = try CaptureReviewSession.loadBundledSyntheticPlan()
      planAlignmentA = FixtureLiterals.alignmentPlanA
      planAlignmentB = FixtureLiterals.alignmentPlanB
    } catch {
      statusMessage = "Failed to load plan fixture: \(error.localizedDescription)"
    }
  }

  private func refreshAuthorization() {
    switch AVCaptureDevice.authorizationStatus(for: .video) {
    case .authorized:
      cameraAuthorized = true
    case .notDetermined:
      cameraAuthorized = false
      AVCaptureDevice.requestAccess(for: .video) { [weak self] granted in
        Task { @MainActor in
          self?.cameraAuthorized = granted
          self?.updateGuidance()
          self?.startSessionIfPossible()
        }
      }
    default:
      cameraAuthorized = false
    }
  }

  private func startSessionIfPossible() {
    guard worldTrackingSupported else {
      statusMessage = LiveTrackingSnapshot(
        trackingIsNormal: false,
        worldMappingIsUsable: false,
        cameraAuthorized: cameraAuthorized,
        worldTrackingSupported: false
      ).rejectionMessage(for: .captureStill)
        ?? "World tracking unsupported."
      rejectionBanner = statusMessage
      return
    }
    guard cameraAuthorized else {
      statusMessage = "Allow camera access to use live capture."
      rejectionBanner = LiveTrackingSnapshot(
        trackingIsNormal: false,
        worldMappingIsUsable: false,
        cameraAuthorized: false,
        worldTrackingSupported: true
      ).rejectionMessage(for: .captureStill)
      return
    }
    clearFrameEligibility(clearPreview: true)
    let config = ARWorldTrackingConfiguration()
    config.worldAlignment = .gravity
    config.planeDetection = []
    arSession.delegate = self
    arSession.run(config)
    isSessionRunning = true
    updateGuidance()
  }

  private func currentSnapshot(for frame: ARFrame) -> LiveTrackingSnapshot {
    ARKitFrameBridge.trackingSnapshot(
      frame: frame,
      cameraAuthorized: cameraAuthorized,
      worldTrackingSupported: worldTrackingSupported
    )
  }

  private func updateGuidance() {
    if recordedFieldA == nil {
      statusMessage = "Stand on fixture mark A. Tap Record A when the viewfinder is stable."
    } else if recordedFieldB == nil {
      statusMessage = "Stand on fixture mark B. Tap Record B when the viewfinder is stable."
    } else if captureSession?.allPins.isEmpty == true {
      statusMessage = "Aim at the scene and tap Capture to place a pin on the plan."
    } else {
      let unplacedNote = capturedUnplacedCount > 0
        ? ", \(capturedUnplacedCount) unplaced for review"
        : ""
      statusMessage =
        "Captured \(capturedPinCount) pin(s)\(unplacedNote). Capture more or tap Done."
    }
  }

  private func syncCaptureCountsFromSession() {
    guard let captureSession else {
      capturedPinCount = 0
      capturedUnplacedCount = 0
      return
    }
    capturedPinCount = captureSession.allPins.count
    capturedUnplacedCount = captureSession.allUnplacedStills.count
  }

  func recordMarkA() {
    performAlignmentRecord { [weak self] field in
      self?.recordedFieldA = field
      self?.updateGuidance()
    }
  }

  func recordMarkB() {
    performAlignmentRecord { [weak self] field in
      guard let self, let fieldA = recordedFieldA else { return }
      recordedFieldB = field
      alignSession(fieldA: fieldA, fieldB: field)
      updateGuidance()
    }
  }

  private func alignSession(fieldA: CGPoint, fieldB: CGPoint) {
    guard var captureSession else { return }
    do {
      try captureSession.alignTwoKnownPoints(
        fieldA: fieldA,
        planA: planAlignmentA,
        fieldB: fieldB,
        planB: planAlignmentB
      )
      self.captureSession = captureSession
      statusMessage = "Alignment locked. Capture stills to add pins."
    } catch CaptureReviewError.degenerateAlignment(let reason) {
      recordedFieldA = nil
      recordedFieldB = nil
      rejectionBanner = "Alignment rejected: \(reason). Re-record marks A and B."
      updateGuidance()
    } catch {
      rejectionBanner = "Alignment failed: \(error.localizedDescription)"
    }
  }

  private func performAlignmentRecord(store: @escaping (CGPoint) -> Void) {
    guard let frame = frameForLiveAction(.recordAlignmentMark) else { return }
    let snapshot = currentSnapshot(for: frame)
    do {
      let field = try ARKitFrameBridge.alignmentFieldPosition(from: frame, snapshot: snapshot)
      rejectionBanner = nil
      store(field)
    } catch {
      rejectionBanner = error.localizedDescription
      clearFrameEligibility(clearPreview: false)
    }
  }

  func captureStill() {
    guard var captureSession else { return }
    let hasAlignment = recordedFieldA != nil && recordedFieldB != nil
    guard let frame = frameForFreshCameraImage(.captureStill) else { return }
    let snapshot = currentSnapshot(for: frame)
    do {
      if hasAlignment, snapshot.allowsPlacedCapture,
         LiveFrameMonotonicFreshness.rejectionMessage(
           for: .captureStill,
           frameTimestamp: frame.timestamp,
           newestFrameTimestamp: newestFrameTimestamp,
           newestEligibleTimestamp: newestEligibleTimestamp
         ) == nil
      {
        let packet = try ARKitFrameBridge.capturePacket(from: frame, snapshot: snapshot)
        _ = try captureSession.placeLiveCapture(
          fieldPosition: packet.fieldPosition,
          photoID: packet.photoID
        )
        guard let image = UIImage(data: packet.jpegData) else {
          throw LiveCaptureViewError.frameRejected("Could not decode captured still.")
        }
        stillImages[packet.photoID] = image
        self.captureSession = captureSession
        syncCaptureCountsFromSession()
        rejectionBanner = nil
        updateGuidance()
        return
      }

      if let stale = LiveFrameMonotonicFreshness.rejectionMessageForImageFreshness(
        for: .captureStill,
        frameTimestamp: frame.timestamp,
        newestFrameTimestamp: newestFrameTimestamp
      ) {
        throw LiveCaptureViewError.frameRejected(stale)
      }

      let fallbackReason = hasAlignment
        ? "Camera position is not reliable yet — photo saved without a plan pin."
        : "Alignment is not ready — photo saved without a plan pin."
      let uncertain = try ARKitFrameBridge.uncertainStillPacket(
        from: frame, snapshot: snapshot, fallbackReason: fallbackReason
      )
      captureSession.registerUnplacedStill(photoID: uncertain.photoID, reason: uncertain.reason)
      guard let image = UIImage(data: uncertain.jpegData) else {
        throw LiveCaptureViewError.frameRejected("Could not decode captured still.")
      }
      stillImages[uncertain.photoID] = image
      self.captureSession = captureSession
      syncCaptureCountsFromSession()
      rejectionBanner = uncertain.reason
      updateGuidance()
    } catch {
      rejectionBanner = error.localizedDescription
      clearFrameEligibility(clearPreview: false)
    }
  }

  /// Fresh frame for capture; rejects stale buffers but not tracking eligibility (placed vs unplaced is decided later).
  private func frameForFreshCameraImage(_ operation: LiveCaptureOperation) -> ARFrame? {
    guard isSessionRunning,
          LiveFrameMonotonicFreshness.hasRecentDelivery(
            receivedAt: lastFrameDeliveryUptime,
            now: ProcessInfo.processInfo.systemUptime
          ),
          let frame = arSession.currentFrame
    else {
      rejectionBanner = "No fresh camera frame — wait for the viewfinder."
      return nil
    }
    if let stale = LiveFrameMonotonicFreshness.rejectionMessageForImageFreshness(
      for: operation,
      frameTimestamp: frame.timestamp,
      newestFrameTimestamp: newestFrameTimestamp
    ) {
      rejectionBanner = stale
      return nil
    }
    return frame
  }

  /// Uses the session's current frame only; rejects stale or pre-interruption samples.
  private func frameForLiveAction(_ operation: LiveCaptureOperation) -> ARFrame? {
    guard isSessionRunning, LiveFrameMonotonicFreshness.hasRecentDelivery(
      receivedAt: lastFrameDeliveryUptime, now: ProcessInfo.processInfo.systemUptime
    ), let frame = arSession.currentFrame else {
      rejectionBanner = "No fresh camera frame — wait for the viewfinder."
      return nil
    }
    if let stale = LiveFrameMonotonicFreshness.rejectionMessage(
      for: operation,
      frameTimestamp: frame.timestamp,
      newestFrameTimestamp: newestFrameTimestamp,
      newestEligibleTimestamp: newestEligibleTimestamp
    ) {
      rejectionBanner = stale
      return nil
    }
    return frame
  }

  private func clearFrameEligibility(clearPreview: Bool) {
    newestFrameTimestamp = nil
    newestEligibleTimestamp = nil
    lastFrameDeliveryUptime = nil
    if clearPreview {
      previewImage = nil
    }
  }

  private func resetTrackingCoordinateSystem(unplacedReason: String) {
    clearFrameEligibility(clearPreview: true)
    recordedFieldA = nil
    recordedFieldB = nil
    if var captureSession {
      captureSession.invalidateFieldAlignmentPreservingIndependentPins(unplacedReason: unplacedReason)
      self.captureSession = captureSession
      syncCaptureCountsFromSession()
    } else {
      reloadCaptureSession()
      syncCaptureCountsFromSession()
    }
    rejectionBanner = "Tracking reset — re-record marks A and B in this space."
    updateGuidance()
  }

  private func updatePreview(from frame: ARFrame, deliveredAt: TimeInterval) {
    guard isSessionRunning else { return }
    if let newest = newestFrameTimestamp, frame.timestamp < newest {
      resetTrackingCoordinateSystem(
        unplacedReason: "Coordinate system reset — re-align before using this still on the plan."
      )
      return
    }
    newestFrameTimestamp = frame.timestamp
    lastFrameDeliveryUptime = deliveredAt
    previewImage = ARKitFrameBridge.previewImage(from: frame.capturedImage)
    let snapshot = currentSnapshot(for: frame)
    if snapshot.allowsPlacedCapture {
      newestEligibleTimestamp = frame.timestamp
      if rejectionBanner?.hasPrefix("Cannot capture") == true
        || rejectionBanner?.hasPrefix("frame is stale") == true
        || rejectionBanner?.hasPrefix("frame is from before") == true
      {
        rejectionBanner = nil
      }
    } else if snapshot.uncertainCaptureReason != nil {
      newestEligibleTimestamp = nil
    } else if let banner = snapshot.rejectionMessage(for: .captureStill) {
      newestEligibleTimestamp = nil
      rejectionBanner = banner
    } else {
      newestEligibleTimestamp = frame.timestamp
    }
  }
}

extension LiveCaptureViewModel: ARSessionDelegate {
  nonisolated func session(_ session: ARSession, didUpdate frame: ARFrame) {
    let deliveredAt = ProcessInfo.processInfo.systemUptime
    Task { @MainActor in
      updatePreview(from: frame, deliveredAt: deliveredAt)
    }
  }

  nonisolated func sessionWasInterrupted(_ session: ARSession) {
    Task { @MainActor in
      resetTrackingCoordinateSystem(
        unplacedReason: "Session interrupted — re-align before placing this still on the plan."
      )
      rejectionBanner = "Session interrupted — re-record marks A and B after tracking returns."
    }
  }

  nonisolated func sessionInterruptionEnded(_ session: ARSession) {
    Task { @MainActor in
      clearFrameEligibility(clearPreview: true)
      resetTrackingCoordinateSystem(
        unplacedReason: "Session interrupted — re-align before placing this still on the plan."
      )
    }
  }

  nonisolated func session(_ session: ARSession, didFailWithError error: Error) {
    Task { @MainActor in
      clearFrameEligibility(clearPreview: true)
      resetTrackingCoordinateSystem(
        unplacedReason: "AR session failed — re-align before placing this still on the plan."
      )
      rejectionBanner = "AR session failed — relaunch live mode. \(error.localizedDescription)"
    }
  }

  nonisolated func session(_ session: ARSession, cameraDidChangeTrackingState camera: ARCamera) {
    Task { @MainActor in
      clearFrameEligibility(clearPreview: false)
      switch camera.trackingState {
      case .notAvailable:
        resetTrackingCoordinateSystem(
          unplacedReason: "Tracking lost — re-align before placing this still on the plan."
        )
        rejectionBanner = "Tracking unavailable — relaunch live mode or move to a textured area."
      case .limited:
        newestEligibleTimestamp = nil
        rejectionBanner = "Tracking limited — pin placement paused; Capture can save photos for review."
      case .normal:
        if rejectionBanner?.hasPrefix("Tracking") == true {
          rejectionBanner = nil
        }
      }
      updateGuidance()
    }
  }
}