import CoreGraphics
import Foundation

let pageWidth: CGFloat = 504
let pageHeight: CGFloat = 648
let marks: [CGPoint] = [
    CGPoint(x: 72, y: 144),
    CGPoint(x: 432, y: 144),
    CGPoint(x: 216, y: 468),
]

let pageRect = CGRect(x: 0, y: 0, width: pageWidth, height: pageHeight)
let data = NSMutableData()
var box = pageRect
guard let consumer = CGDataConsumer(data: data as CFMutableData),
      let context = CGContext(consumer: consumer, mediaBox: &box, nil)
else {
    fputs("failed to create PDF context\n", stderr)
    exit(1)
}
context.beginPDFPage(nil)
context.setFillColor(CGColor(gray: 0.95, alpha: 1))
context.fill(pageRect)
for mark in marks {
    let radius: CGFloat = 6
    context.setFillColor(CGColor(red: 0.85, green: 0.1, blue: 0.1, alpha: 1))
    context.fillEllipse(
        in: CGRect(x: mark.x - radius, y: mark.y - radius, width: radius * 2, height: radius * 2)
    )
}
context.endPDFPage()
context.closePDF()

let out = URL(fileURLWithPath: CommandLine.arguments[1])
try (data as Data).write(to: out)
print("wrote \(out.path) (\((data as Data).count) bytes)")