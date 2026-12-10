import ARKit
import AVFoundation
import CoreGraphics
import CoreImage
import FloorcamCore
import UIKit

enum ARKitFrameBridge {
  static func columnMajorValues(from transform: simd_float4x4) -> [CGFloat] {
    let c0 = transform.columns.0
    let c1 = transform.columns.1
    let c2 = transform.columns.2
    let c3 = transform.columns.3
    return [
      CGFloat(c0.x), CGFloat(c0.y), CGFloat(c0.z), CGFloat(c0.w),
      CGFloat(c1.x), CGFloat(c1.y), CGFloat(c1.z), CGFloat(c1.w),
      CGFloat(c2.x), CGFloat(c2.y), CGFloat(c2.z), CGFloat(c2.w),
      CGFloat(c3.x), CGFloat(c3.y), CGFloat(c3.z), CGFloat(c3.w),
    ]
  }

  static func trackingSnapshot(
    frame: ARFrame,
    cameraAuthorized: Bool,
    worldTrackingSupported: Bool
  ) -> LiveTrackingSnapshot {
    let mappingUsable: Bool = {
      switch frame.worldMappingStatus {
      case .mapped, .extending: true
      default: false
      }
    }()
    let trackingLimited: Bool = {
      if case .limited = frame.camera.trackingState { return true }
      return false
    }()
    return LiveTrackingSnapshot(
      trackingIsNormal: frame.camera.trackingState == .normal,
      trackingIsLimited: trackingLimited,
      worldMappingIsUsable: mappingUsable,
      cameraAuthorized: cameraAuthorized,
      worldTrackingSupported: worldTrackingSupported
    )
  }

  /// Builds a capture packet from this frame’s `capturedImage` and camera transform (same frame).
  static func capturePacket(
    from frame: ARFrame,
    snapshot: LiveTrackingSnapshot,
    photoID: String = "live-\(UUID().uuidString)",
    jpegQuality: CGFloat = 0.85
  ) throws -> LiveCapturePacket {
    if let message = snapshot.rejectionMessage(for: .captureStill) {
      throw LiveCaptureViewError.frameRejected(message)
    }
    let matrix = columnMajorValues(from: frame.camera.transform)
    guard let field = ARKitFieldProjection.horizontalCameraFieldPosition(columnMajor4x4: matrix) else {
      throw LiveCaptureViewError.frameRejected("Cannot read camera pose from this frame.")
    }
    let image = try stillImage(from: frame.capturedImage)
    guard let jpeg = image.jpegData(compressionQuality: jpegQuality) else {
      throw LiveCaptureViewError.frameRejected("Could not encode still image.")
    }
    return LiveCapturePacket(photoID: photoID, fieldPosition: field, jpegData: jpeg)
  }

  /// Encodes a still from this frame without reading camera pose (uncertain tracking).
  static func uncertainStillPacket(
    from frame: ARFrame,
    snapshot: LiveTrackingSnapshot,
    fallbackReason: String,
    photoID: String = "live-\(UUID().uuidString)",
    jpegQuality: CGFloat = 0.85
  ) throws -> LiveUncertainStillPacket {
    guard snapshot.cameraAuthorized, snapshot.worldTrackingSupported else {
      throw LiveCaptureViewError.frameRejected(
        snapshot.rejectionMessage(for: .captureStill)
          ?? "Cannot capture still — tracking is not ready."
      )
    }
    let image = try stillImage(from: frame.capturedImage)
    guard let jpeg = image.jpegData(compressionQuality: jpegQuality) else {
      throw LiveCaptureViewError.frameRejected("Could not encode still image.")
    }
    return LiveUncertainStillPacket(
      photoID: photoID,
      jpegData: jpeg,
      reason: snapshot.uncertainCaptureReason ?? fallbackReason
    )
  }

  static func alignmentFieldPosition(
    from frame: ARFrame,
    snapshot: LiveTrackingSnapshot
  ) throws -> CGPoint {
    if let message = snapshot.rejectionMessage(for: .recordAlignmentMark) {
      throw LiveCaptureViewError.frameRejected(message)
    }
    let matrix = columnMajorValues(from: frame.camera.transform)
    guard let field = ARKitFieldProjection.horizontalCameraFieldPosition(columnMajor4x4: matrix) else {
      throw LiveCaptureViewError.frameRejected("Cannot read camera pose from this frame.")
    }
    return field
  }

  static func previewImage(from pixelBuffer: CVPixelBuffer) -> UIImage? {
    try? stillImage(from: pixelBuffer)
  }

  private static let ciContext = CIContext(options: nil)

  private static func stillImage(from pixelBuffer: CVPixelBuffer) throws -> UIImage {
    let ciImage = CIImage(cvPixelBuffer: pixelBuffer)
    guard let cgImage = ciContext.createCGImage(ciImage, from: ciImage.extent) else {
      throw LiveCaptureViewError.frameRejected("Could not render camera frame.")
    }
    return UIImage(cgImage: cgImage, scale: 1, orientation: .right)
  }
}

enum LiveCaptureViewError: LocalizedError {
  case frameRejected(String)

  var errorDescription: String? {
    switch self {
    case .frameRejected(let message): message
    }
  }
}