import FloorcamCore
import PDFKit
import UIKit

/// Accessibility snapshot of the live PDF page projection (mediaBox → view space).
@MainActor
enum PlanCanvasAccessibility {
    static func canvasValue(
        pdfView: PDFView,
        page: PDFPage,
        syntheticAlignmentMarks: (CGPoint, CGPoint)? = nil
    ) -> String {
        let mediaBox = page.bounds(for: .mediaBox)
        let pageFrame = pdfView.convert(mediaBox, from: page)
        var tokens = [rectToken("pageFrame", pageFrame)]
        if let syntheticAlignmentMarks {
            let alignA = pdfView.convert(syntheticAlignmentMarks.0, from: page)
            let alignB = pdfView.convert(syntheticAlignmentMarks.1, from: page)
            tokens.append(pointToken("alignA", alignA))
            tokens.append(pointToken("alignB", alignB))
        }
        return tokens.joined(separator: ";")
    }

    private static func rectToken(_ key: String, _ rect: CGRect) -> String {
        String(format: "%@:%.1f,%.1f,%.1f,%.1f", key, rect.minX, rect.minY, rect.width, rect.height)
    }

    private static func pointToken(_ key: String, _ point: CGPoint) -> String {
        String(format: "%@:%.1f,%.1f", key, point.x, point.y)
    }
}

@MainActor
enum PlanPinOverlay {
    static let hitRadiusPoints: CGFloat = 22

    static func accessibilityPlanValue(for planPosition: CGPoint) -> String {
        String(format: "%.1f,%.1f", planPosition.x, planPosition.y)
    }

    static func makePinButton(photoID: String, planPosition: CGPoint, action: UIAction) -> UIButton {
        var config = UIButton.Configuration.filled()
        config.baseBackgroundColor = UIColor.systemBlue.withAlphaComponent(0.35)
        config.cornerStyle = .capsule
        config.contentInsets = NSDirectionalEdgeInsets(top: 4, leading: 8, bottom: 4, trailing: 8)
        let button = UIButton(configuration: config, primaryAction: action)
        button.accessibilityIdentifier = photoID
        button.accessibilityLabel = photoID
        button.accessibilityValue = accessibilityPlanValue(for: planPosition)
        return button
    }

    static func layoutPinButton(_ button: UIButton, planPosition: CGPoint, in pdfView: PDFView, page: PDFPage) {
        let pageDiameter = hitRadiusPoints * 2
        let pageRect = CGRect(
            x: planPosition.x - hitRadiusPoints,
            y: planPosition.y - hitRadiusPoints,
            width: pageDiameter,
            height: pageDiameter
        )
        let viewRect = pdfView.convert(pageRect, from: page)
        button.frame = viewRect
        button.accessibilityValue = accessibilityPlanValue(for: planPosition)
    }

    static func photoID(at pagePoint: CGPoint, pins: [PinSummary]) -> String? {
        for pin in pins {
            if hypot(pagePoint.x - pin.planPosition.x, pagePoint.y - pin.planPosition.y) <= hitRadiusPoints {
                return pin.photoID
            }
        }
        return nil
    }
}

/// Passes touches through except on interactive subviews (pin buttons).
final class PinPassThroughOverlay: UIView {
    override func hitTest(_ point: CGPoint, with event: UIEvent?) -> UIView? {
        let hit = super.hitTest(point, with: event)
        return hit === self ? nil : hit
    }
}