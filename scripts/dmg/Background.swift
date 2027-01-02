import AppKit

// Finder uses the TIFF's point size. Render at 2x so the instruction stays sharp.
let size = NSSize(width: 640, height: 300)
let bitmap = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: 1280, pixelsHigh: 600,
    bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
    colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
bitmap.size = size
let context = NSGraphicsContext(bitmapImageRep: bitmap)!
NSGraphicsContext.current = context
NSGradient(starting: .white, ending: NSColor(srgbRed: 0.91, green: 0.95, blue: 1, alpha: 1))!
    .draw(in: NSRect(origin: .zero, size: size), angle: 90)
let instruction = NSAttributedString(string: "Drag Hype to Applications", attributes: [
    .font: NSFont.systemFont(ofSize: 23, weight: .semibold),
    .foregroundColor: NSColor(srgbRed: 0.10, green: 0.16, blue: 0.28, alpha: 1)
])
instruction.draw(at: NSPoint(x: (size.width - instruction.size().width) / 2, y: 238))

let arrow = NSBezierPath()
arrow.move(to: NSPoint(x: 278, y: 140))
arrow.line(to: NSPoint(x: 362, y: 140))
arrow.move(to: NSPoint(x: 340, y: 162))
arrow.line(to: NSPoint(x: 362, y: 140))
arrow.line(to: NSPoint(x: 340, y: 118))
arrow.lineWidth = 9
arrow.lineCapStyle = .round
arrow.lineJoinStyle = .round
NSColor(srgbRed: 0.12, green: 0.39, blue: 0.83, alpha: 1).setStroke()
arrow.stroke()
try bitmap.tiffRepresentation!.write(to: URL(fileURLWithPath: CommandLine.arguments[1]))
