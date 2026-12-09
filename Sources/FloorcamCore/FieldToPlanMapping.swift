import CoreGraphics

/// Two-point similarity transform from **field space** (meters) to **plan space** (PDF page points).
///
/// Coordinate convention (simulation only — no third calibration point):
/// - **Right-handed** field frame: +x east, +y north; positive rotation is counterclockwise
///   (standard right-handed plane).
/// - **Plan space** matches PDFKit page space: origin bottom-left, +x right, +y up.
public struct FieldToPlanMapping: Sendable {
    public static let minimumReferenceSeparationPoints: CGFloat = 1.0
    public static let minimumFieldSeparationMeters: CGFloat = 0.001

    public let scale: CGFloat
    public let rotation: CGFloat
    public let translation: CGPoint

    public init(fieldA: CGPoint, planA: CGPoint, fieldB: CGPoint, planB: CGPoint) throws {
        let fieldDelta = CGPoint(x: fieldB.x - fieldA.x, y: fieldB.y - fieldA.y)
        let planDelta = CGPoint(x: planB.x - planA.x, y: planB.y - planA.y)
        let fieldDistance = hypot(fieldDelta.x, fieldDelta.y)
        let planDistance = hypot(planDelta.x, planDelta.y)
        guard fieldDistance > Self.minimumFieldSeparationMeters else {
            throw FieldToPlanMappingError.degenerateFieldSpacing
        }
        guard planDistance >= Self.minimumReferenceSeparationPoints else {
            throw FieldToPlanMappingError.degeneratePlanSpacing
        }
        scale = planDistance / fieldDistance
        rotation = atan2(planDelta.y, planDelta.x) - atan2(fieldDelta.y, fieldDelta.x)
        let rotatedA = Self.rotate(field: fieldA, angle: rotation, scale: scale)
        translation = CGPoint(x: planA.x - rotatedA.x, y: planA.y - rotatedA.y)
    }

    public func planPoint(forField field: CGPoint) -> CGPoint {
        let scaled = Self.rotate(field: field, angle: rotation, scale: scale)
        return CGPoint(x: scaled.x + translation.x, y: scaled.y + translation.y)
    }

    private static func rotate(field: CGPoint, angle: CGFloat, scale: CGFloat) -> CGPoint {
        let c = cos(angle)
        let sn = sin(angle)
        return CGPoint(
            x: scale * (field.x * c - field.y * sn),
            y: scale * (field.x * sn + field.y * c)
        )
    }
}

public enum FieldToPlanMappingError: Error, Equatable {
    case degenerateFieldSpacing
    case degeneratePlanSpacing
}