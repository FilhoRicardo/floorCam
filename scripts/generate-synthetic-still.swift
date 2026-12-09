import CoreGraphics
import CoreText
import Foundation
import ImageIO

let width = 320
let height = 240
let colorSpace = CGColorSpaceCreateDeviceRGB()
guard let context = CGContext(
    data: nil,
    width: width,
    height: height,
    bitsPerComponent: 8,
    bytesPerRow: 0,
    space: colorSpace,
    bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
) else {
    fputs("failed to create CGContext\n", stderr)
    exit(1)
}

context.setFillColor(CGColor(red: 0.15, green: 0.35, blue: 0.55, alpha: 1))
context.fill(CGRect(x: 0, y: 0, width: width, height: height))
context.setFillColor(CGColor(red: 0.95, green: 0.85, blue: 0.2, alpha: 1))
context.fill(CGRect(x: 40, y: 60, width: 240, height: 120))
context.setStrokeColor(CGColor(red: 0.1, green: 0.1, blue: 0.1, alpha: 1))
context.setLineWidth(3)
context.stroke(CGRect(x: 40, y: 60, width: 240, height: 120))

let text = "OFF-AXIS STILL" as CFString
let font = CTFontCreateWithName("Helvetica-Bold" as CFString, 22, nil)
let attributes: [CFString: Any] = [
    kCTFontAttributeName: font,
    kCTForegroundColorAttributeName: CGColor(red: 0.05, green: 0.05, blue: 0.05, alpha: 1),
]
let attributed = CFAttributedStringCreate(nil, text, attributes as CFDictionary)!
let line = CTLineCreateWithAttributedString(attributed)
context.textPosition = CGPoint(x: 52, y: 110)
CTLineDraw(line, context)

guard let image = context.makeImage() else {
    fputs("failed to make image\n", stderr)
    exit(1)
}
let url = URL(fileURLWithPath: CommandLine.arguments[1])
guard let dest = CGImageDestinationCreateWithURL(url as CFURL, "public.png" as CFString, 1, nil) else {
    fputs("failed to create destination\n", stderr)
    exit(1)
}
CGImageDestinationAddImage(dest, image, nil)
guard CGImageDestinationFinalize(dest) else {
    fputs("failed to write png\n", stderr)
    exit(1)
}
print("wrote \(url.path)")