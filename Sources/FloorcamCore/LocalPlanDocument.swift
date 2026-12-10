import CoreGraphics
import Foundation
import PDFKit

/// Read-only view of a user-selected PDF page for review and live alignment.
/// Original `pdfData` bytes are never modified.
public struct LocalPlanDocument: Sendable, Equatable {
    public let pdfData: Data
    public let pageIndex: Int
    public let pageCount: Int
    public let pageSize: CGSize

    public init(pdfData: Data, pageIndex: Int) throws {
        guard let document = PDFDocument(data: pdfData), document.pageCount > 0 else {
            throw LocalPlanDocumentError.unreadable
        }
        guard pageIndex >= 0, pageIndex < document.pageCount else {
            throw LocalPlanDocumentError.pageUnavailable(requested: pageIndex, pageCount: document.pageCount)
        }
        guard let page = document.page(at: pageIndex) else {
            throw LocalPlanDocumentError.pageUnavailable(requested: pageIndex, pageCount: document.pageCount)
        }
        let bounds = page.bounds(for: .mediaBox)
        guard bounds.width > 0, bounds.height > 0 else {
            throw LocalPlanDocumentError.unreadable
        }
        self.pdfData = pdfData
        self.pageIndex = pageIndex
        self.pageCount = document.pageCount
        self.pageSize = bounds.size
    }

    public func withPageIndex(_ newIndex: Int) throws -> LocalPlanDocument {
        try LocalPlanDocument(pdfData: pdfData, pageIndex: newIndex)
    }

    public var captureSession: CaptureReviewSession {
        CaptureReviewSession(planPDF: pdfData)
    }
}

public enum LocalPlanDocumentError: Error, Equatable {
    case unreadable
    case pageUnavailable(requested: Int, pageCount: Int)

    public var userMessage: String {
        switch self {
        case .unreadable:
            return "Could not read this PDF — choose a different file."
        case let .pageUnavailable(requested, pageCount):
            if pageCount == 0 {
                return "Could not read this PDF — choose a different file."
            }
            return "Page \(requested + 1) is not available (document has \(pageCount) page(s))."
        }
    }
}

public enum PlanReferenceSelectionError: Error, Equatable {
    case degenerateSpacing

    public var userMessage: String {
        "Plan reference points are too close — tap two points farther apart."
    }
}

public enum PlanReferenceValidation {
    public static func validate(planA: CGPoint, planB: CGPoint) throws {
        let separation = hypot(planB.x - planA.x, planB.y - planA.y)
        guard separation >= FieldToPlanMapping.minimumReferenceSeparationPoints else {
            throw PlanReferenceSelectionError.degenerateSpacing
        }
    }
}

/// Plan PDF bytes plus user-chosen reference marks and review page for live capture.
public struct LiveCapturePlanContext: Sendable {
    public let planPDF: Data
    public let reviewPageIndex: Int
    public let pageHeight: CGFloat
    public let planReferenceA: CGPoint
    public let planReferenceB: CGPoint

    public init(
        document: LocalPlanDocument,
        planReferenceA: CGPoint,
        planReferenceB: CGPoint
    ) throws {
        try PlanReferenceValidation.validate(planA: planReferenceA, planB: planReferenceB)
        planPDF = document.pdfData
        reviewPageIndex = document.pageIndex
        pageHeight = document.pageSize.height
        self.planReferenceA = planReferenceA
        self.planReferenceB = planReferenceB
    }
}