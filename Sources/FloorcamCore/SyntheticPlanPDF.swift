import CoreGraphics
import Foundation

enum SyntheticPlanPDF {
    static func makeFixtureData() -> Data {
        let pageRect = CGRect(
            x: 0,
            y: 0,
            width: FixtureLiterals.pageWidth,
            height: FixtureLiterals.pageHeight
        )
        let data = NSMutableData()
        var box = pageRect
        guard let consumer = CGDataConsumer(data: data as CFMutableData),
              let context = CGContext(consumer: consumer, mediaBox: &box, nil)
        else {
            return Data()
        }
        context.beginPDFPage(nil)
        context.setFillColor(CGColor(gray: 0.95, alpha: 1))
        context.fill(pageRect)
        drawMark(at: FixtureLiterals.alignmentPlanA, label: "A", in: context)
        drawMark(at: FixtureLiterals.alignmentPlanB, label: "B", in: context)
        drawMark(at: FixtureLiterals.offAxisPlanMark, label: "P", in: context)
        context.endPDFPage()
        context.closePDF()
        return data as Data
    }

    private static func drawMark(at planPoint: CGPoint, label: String, in context: CGContext) {
        let radius: CGFloat = 6
        let rect = CGRect(
            x: planPoint.x - radius,
            y: planPoint.y - radius,
            width: radius * 2,
            height: radius * 2
        )
        context.setFillColor(CGColor(red: 0.85, green: 0.1, blue: 0.1, alpha: 1))
        context.fillEllipse(in: rect)
        let attrs: [CFString: Any] = [
            kCGPDFContextCreator: "Floorcam",
        ]
        _ = attrs
        _ = label
    }
}