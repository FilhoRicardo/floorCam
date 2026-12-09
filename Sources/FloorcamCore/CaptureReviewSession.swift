import CoreGraphics
import Foundation

public struct PinID: Hashable, Sendable {
    public let rawValue: String
}

public struct PinSummary: Sendable {
    public let id: PinID
    public let photoID: String
    public let planPosition: CGPoint
}

public struct CaptureReviewSession: Sendable {
    private var mapping: FieldToPlanMapping?
    private var pins: [PinID: PhotoPin] = [:]

    public init(planPDF: Data) {
        self.planPDF = planPDF
    }

    public let planPDF: Data

    public static func loadBundledSyntheticPlan() throws -> CaptureReviewSession {
        guard let url = FloorcamCoreResources.url(forResource: "synthetic-floor-plan", withExtension: "pdf") else {
            throw CaptureReviewError.missingFixture
        }
        let data = try Data(contentsOf: url)
        return CaptureReviewSession(planPDF: data)
    }

    public mutating func alignTwoKnownPoints(
        fieldA: CGPoint,
        planA: CGPoint,
        fieldB: CGPoint,
        planB: CGPoint
    ) throws {
        do {
            mapping = try FieldToPlanMapping(fieldA: fieldA, planA: planA, fieldB: fieldB, planB: planB)
        } catch FieldToPlanMappingError.degenerateFieldSpacing {
            throw CaptureReviewError.degenerateAlignment("field reference points are too close")
        } catch FieldToPlanMappingError.degeneratePlanSpacing {
            throw CaptureReviewError.degenerateAlignment("plan reference points are too close")
        }
    }

    public mutating func placeSimulatedStill(fieldPosition: CGPoint, photoID: String) throws -> PinID {
        try placeCapture(fieldPosition: fieldPosition, photoID: photoID)
    }

    /// Places a pin from a live ARKit capture (field pose paired with the same frame’s still).
    public mutating func placeLiveCapture(fieldPosition: CGPoint, photoID: String) throws -> PinID {
        try placeCapture(fieldPosition: fieldPosition, photoID: photoID)
    }

    private mutating func placeCapture(fieldPosition: CGPoint, photoID: String) throws -> PinID {
        guard let mapping else { throw CaptureReviewError.notAligned }
        let planPoint = mapping.planPoint(forField: fieldPosition)
        let id = PinID(rawValue: UUID().uuidString)
        pins[id] = PhotoPin(planPosition: planPoint, photoID: photoID)
        return id
    }

    public func planPosition(for pin: PinID) -> CGPoint {
        pins[pin]!.planPosition
    }

    public func viewPosition(for pin: PinID, viewport: ReviewViewport) -> CGPoint {
        viewport.viewPoint(for: planPosition(for: pin))
    }

    public func photoID(for pin: PinID) -> String {
        pins[pin]!.photoID
    }

    public var allPins: [PinSummary] {
        pins.map { id, pin in
            PinSummary(id: id, photoID: pin.photoID, planPosition: pin.planPosition)
        }
        .sorted { $0.id.rawValue < $1.id.rawValue }
    }

    @discardableResult
    public mutating func openPin(_ pin: PinID) throws -> String {
        guard pins[pin] != nil else { throw CaptureReviewError.unknownPin }
        openedPhotoID = pins[pin]!.photoID
        return openedPhotoID!
    }

    public private(set) var openedPhotoID: String?
}

public enum CaptureReviewError: Error, Equatable {
    case missingFixture
    case notAligned
    case unknownPin
    case degenerateAlignment(String)
}

private struct PhotoPin {
    let planPosition: CGPoint
    let photoID: String
}