import CoreGraphics

public struct ReviewViewport: Sendable {
    public var scale: CGFloat
    public var contentOffset: CGPoint
    public var pageHeight: CGFloat

    public init(scale: CGFloat, contentOffset: CGPoint, pageHeight: CGFloat) {
        self.scale = scale
        self.contentOffset = contentOffset
        self.pageHeight = pageHeight
    }

    public func viewPoint(for planPoint: CGPoint) -> CGPoint {
        CGPoint(
            x: planPoint.x * scale + contentOffset.x,
            y: (pageHeight - planPoint.y) * scale + contentOffset.y
        )
    }
}