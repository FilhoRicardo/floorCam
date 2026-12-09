import CoreGraphics

/// Projects ARKit world-tracking camera pose into **field space** (horizontal meters).
///
/// ARKit world space uses +y up; translation is taken from a column-major 4×4 transform
/// (SIMD / `matrix_float4x4` memory layout). Field space matches ``FieldToPlanMapping``:
/// +x east, +y north.
public enum ARKitFieldProjection {
  public static let transformElementCount = 16

  /// Horizontal field position (meters) from an AR camera world transform.
  /// - Parameter columnMajor4x4: 16 floats, column-major (indices 12–14 are translation x, y, z).
  public static func horizontalCameraFieldPosition(columnMajor4x4: [CGFloat]) -> CGPoint? {
    guard columnMajor4x4.count == transformElementCount else { return nil }
    let east = columnMajor4x4[12]
    let north = -columnMajor4x4[14]
    return CGPoint(x: east, y: north)
  }
}