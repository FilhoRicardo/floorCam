import XCTest
@testable import FloorcamCore

final class LocalPlanDocumentTests: XCTestCase {
    func testRejectsUnreadableBytes() {
        XCTAssertThrowsError(try LocalPlanDocument(pdfData: Data("not a pdf".utf8), pageIndex: 0)) { error in
            XCTAssertEqual(error as? LocalPlanDocumentError, .unreadable)
        }
    }

    func testRejectsUnavailablePage() throws {
        let pdf = try bundledSyntheticPDFData()
        XCTAssertThrowsError(try LocalPlanDocument(pdfData: pdf, pageIndex: 3)) { error in
            XCTAssertEqual(error as? LocalPlanDocumentError, .pageUnavailable(requested: 3, pageCount: 1))
        }
    }

    func testPreservesOriginalPDFBytes() throws {
        let pdf = try bundledSyntheticPDFData()
        let document = try LocalPlanDocument(pdfData: pdf, pageIndex: 0)
        XCTAssertEqual(document.pdfData, pdf)
        XCTAssertEqual(document.pageSize.width, FixtureLiterals.pageWidth, accuracy: 0.5)
        XCTAssertEqual(document.pageSize.height, FixtureLiterals.pageHeight, accuracy: 0.5)
    }

    func testPlanReferenceValidationRejectsDegenerateSpacing() {
        let a = CGPoint(x: 100, y: 200)
        let b = CGPoint(x: 100.2, y: 200)
        XCTAssertThrowsError(try PlanReferenceValidation.validate(planA: a, planB: b)) { error in
            XCTAssertEqual(error as? PlanReferenceSelectionError, .degenerateSpacing)
            XCTAssertEqual(
                (error as? PlanReferenceSelectionError)?.userMessage,
                PlanReferenceSelectionError.degenerateSpacing.userMessage
            )
        }
    }

    func testLocalPlanLiveContextUsesChosenReferences() throws {
        let pdf = try bundledSyntheticPDFData()
        let document = try LocalPlanDocument(pdfData: pdf, pageIndex: 0)
        let planA = CGPoint(x: 80, y: 120)
        let planB = CGPoint(x: 400, y: 500)
        let context = try LiveCapturePlanContext(document: document, planReferenceA: planA, planReferenceB: planB)
        XCTAssertEqual(context.planPDF, pdf)
        XCTAssertEqual(context.planReferenceA, planA)
        XCTAssertEqual(context.planReferenceB, planB)
        XCTAssertEqual(context.reviewPageIndex, 0)
    }

    func testErrorUserMessagesAreExplicit() {
        XCTAssertTrue(LocalPlanDocumentError.unreadable.userMessage.contains("Could not read"))
        XCTAssertTrue(
            LocalPlanDocumentError.pageUnavailable(requested: 9, pageCount: 2).userMessage.contains("Page 10")
        )
        XCTAssertTrue(PlanReferenceSelectionError.degenerateSpacing.userMessage.contains("too close"))
    }

    private func bundledSyntheticPDFData() throws -> Data {
        guard let url = FloorcamCoreResources.url(forResource: "synthetic-floor-plan", withExtension: "pdf") else {
            throw XCTSkip("bundled synthetic PDF missing")
        }
        return try Data(contentsOf: url)
    }
}