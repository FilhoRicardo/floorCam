import CoreGraphics
import Foundation
#if SWIFT_PACKAGE
import FloorcamCore
#endif

@main
enum BehaviorTestRunner {
    static func main() {
        do {
            try runCaptureToReviewBehaviorTests()
            print("PASS: all behavior tests")
        } catch {
            fputs("FAIL: \(error)\n", stderr)
            exit(1)
        }
    }

    private static func fixturePDFURL() -> URL {
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .appendingPathComponent("Sources/FloorcamCore/Resources/synthetic-floor-plan.pdf")
    }

    private static func runCaptureToReviewBehaviorTests() throws {
        let pdfURL = fixturePDFURL()
        guard FileManager.default.fileExists(atPath: pdfURL.path) else {
            throw TestFailure("missing synthetic PDF at \(pdfURL.path)")
        }
        let pdf = try Data(contentsOf: pdfURL)
        var session = CaptureReviewSession(planPDF: pdf)

        try session.alignTwoKnownPoints(
            fieldA: FixtureLiterals.alignmentFieldA,
            planA: FixtureLiterals.alignmentPlanA,
            fieldB: FixtureLiterals.alignmentFieldB,
            planB: FixtureLiterals.alignmentPlanB
        )
        let pin = try session.placeSimulatedStill(
            fieldPosition: FixtureLiterals.offAxisFieldCapture,
            photoID: FixtureLiterals.offAxisPhotoID
        )
        let planPoint = session.planPosition(for: pin)
        try assertClose(planPoint.x, FixtureLiterals.offAxisPlanMark.x)
        try assertClose(planPoint.y, FixtureLiterals.offAxisPlanMark.y)

        let viewportA = ReviewViewport(
            scale: 2,
            contentOffset: CGPoint(x: 50, y: 30),
            pageHeight: FixtureLiterals.pageHeight
        )
        let viewA = session.viewPosition(for: pin, viewport: viewportA)
        try assertClose(viewA.x, FixtureLiterals.offAxisViewAtZoom2Pan50_30.x)
        try assertClose(viewA.y, FixtureLiterals.offAxisViewAtZoom2Pan50_30.y)

        let viewportB = ReviewViewport(
            scale: 2,
            contentOffset: CGPoint(x: 100, y: 60),
            pageHeight: FixtureLiterals.pageHeight
        )
        let viewB = session.viewPosition(for: pin, viewport: viewportB)
        try assertClose(viewB.x, FixtureLiterals.offAxisViewAtZoom2Pan100_60.x)
        try assertClose(viewB.y, FixtureLiterals.offAxisViewAtZoom2Pan100_60.y)

        let opened = try session.openPin(pin)
        guard opened == FixtureLiterals.offAxisPhotoID else {
            throw TestFailure("opened wrong photo: \(opened)")
        }
    }

    private static func assertClose(_ actual: CGFloat, _ expected: CGFloat, tolerance: CGFloat = 0.5) throws {
        guard abs(actual - expected) <= tolerance else {
            throw TestFailure("expected \(expected), got \(actual)")
        }
    }
}

struct TestFailure: Error, CustomStringConvertible {
    let message: String
    init(_ message: String) { self.message = message }
    var description: String { message }
}