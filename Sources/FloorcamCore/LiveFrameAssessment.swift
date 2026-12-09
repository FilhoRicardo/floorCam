import Foundation

/// Portable tracking quality inputs mirroring ARKit session state (filled in by the app).
public struct LiveTrackingSnapshot: Sendable, Equatable {
  public var trackingIsNormal: Bool
  public var worldMappingIsUsable: Bool
  public var cameraAuthorized: Bool
  public var worldTrackingSupported: Bool

  public init(
    trackingIsNormal: Bool,
    worldMappingIsUsable: Bool,
    cameraAuthorized: Bool,
    worldTrackingSupported: Bool
  ) {
    self.trackingIsNormal = trackingIsNormal
    self.worldMappingIsUsable = worldMappingIsUsable
    self.cameraAuthorized = cameraAuthorized
    self.worldTrackingSupported = worldTrackingSupported
  }

  public func rejectionMessage(for operation: LiveCaptureOperation) -> String? {
    if !worldTrackingSupported {
      return "World tracking is not supported on this device."
    }
    if !cameraAuthorized {
      return "Camera access is required for live capture. Enable it in Settings → Floorcam."
    }
    if !trackingIsNormal {
      return "\(operation.failurePrefix): move slowly and wait for tracking to stabilize."
    }
    if !worldMappingIsUsable {
      return "\(operation.failurePrefix): world map is not ready — continue scanning the space."
    }
    return nil
  }
}

public enum LiveCaptureOperation: String, Sendable {
  case recordAlignmentMark
  case captureStill

  var failurePrefix: String {
    switch self {
    case .recordAlignmentMark: "Cannot record mark"
    case .captureStill: "Cannot capture still"
    }
  }
}

/// ARFrame timestamps are monotonic within a session; use them to reject cached pre-interruption frames.
public enum LiveFrameMonotonicFreshness {
  public static let maxAgeFromNewestSeconds: TimeInterval = 0.05
  public static let maxDeliverySilenceSeconds: TimeInterval = 0.25

  /// Compare delivery against the host monotonic clock, even when AR timestamps stop advancing.
  public static func hasRecentDelivery(receivedAt: TimeInterval?, now: TimeInterval) -> Bool {
    guard let receivedAt else { return false }
    let elapsed = now - receivedAt
    return elapsed >= 0 && elapsed <= maxDeliverySilenceSeconds
  }


  /// - Parameters:
  ///   - frameTimestamp: Timestamp of the frame considered for capture/alignment.
  ///   - newestFrameTimestamp: Latest timestamp observed from the session stream (`nil` if none yet).
  ///   - newestEligibleTimestamp: Latest timestamp that passed tracking eligibility (`nil` if none eligible).
  public static func rejectionMessage(
    for operation: LiveCaptureOperation,
    frameTimestamp: TimeInterval,
    newestFrameTimestamp: TimeInterval?,
    newestEligibleTimestamp: TimeInterval?
  ) -> String? {
    guard let newest = newestFrameTimestamp else {
      return "\(operation.failurePrefix): no camera frame yet — wait for the viewfinder."
    }
    if frameTimestamp < newest - maxAgeFromNewestSeconds {
      return "\(operation.failurePrefix): frame is stale — wait for a fresh viewfinder update."
    }
    guard let eligible = newestEligibleTimestamp else {
      return "\(operation.failurePrefix): tracking is not ready — wait until the banner clears."
    }
    if frameTimestamp < eligible - maxAgeFromNewestSeconds {
      return "\(operation.failurePrefix): frame is from before tracking stabilized — try again."
    }
    return nil
  }
}

/// Still image bytes plus the field position from the **same** frame’s camera transform.
public struct LiveCapturePacket: Sendable {
  public let photoID: String
  public let fieldPosition: CGPoint
  public let jpegData: Data

  public init(photoID: String, fieldPosition: CGPoint, jpegData: Data) {
    self.photoID = photoID
    self.fieldPosition = fieldPosition
    self.jpegData = jpegData
  }
}