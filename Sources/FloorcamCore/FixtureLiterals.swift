import CoreGraphics

/// Independent source-of-truth constants for the bundled synthetic floor plan.
/// Expected values in tests must match these literals, not recomputation inside production code.
public enum FixtureLiterals {
    public static let pageWidth: CGFloat = 504
    public static let pageHeight: CGFloat = 648

    /// Plan marks (PDF page space, origin bottom-left).
    public static let alignmentPlanA = CGPoint(x: 72, y: 144)
    public static let alignmentPlanB = CGPoint(x: 432, y: 144)
    public static let offAxisPlanMark = CGPoint(x: 216, y: 468)

    /// Field space (meters) paired with alignment marks.
    public static let alignmentFieldA = CGPoint(x: 0, y: 0)
    public static let alignmentFieldB = CGPoint(x: 10, y: 0)
    public static let offAxisFieldCapture = CGPoint(x: 4, y: 9)

    public static let offAxisPhotoID = "sim-still-off-axis"
    public static let offAxisStillImageBaseName = "sim-still-off-axis"
    public static let offAxisStillImageAccessibilityLabel = "OFF-AXIS STILL"

    /// View-space expectation after zoom 2 and pan (50, 30), page height 648 — hand-derived.
    public static let offAxisViewAtZoom2Pan50_30 = CGPoint(x: 482, y: 390)

    /// View-space after pan changes to (100, 60), scale still 2 — hand-derived.
    public static let offAxisViewAtZoom2Pan100_60 = CGPoint(x: 532, y: 420)
}