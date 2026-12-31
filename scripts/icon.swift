import AppKit

// Render at a fixed pixel size regardless of the connected display.
let image = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: 1024, pixelsHigh: 1024,
    bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
    colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
NSGraphicsContext.saveGraphicsState()
NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: image)
let tile = NSBezierPath(roundedRect: NSRect(x: 100, y: 100, width: 824, height: 824),
                        xRadius: 190, yRadius: 190)
NSGraphicsContext.saveGraphicsState()
let shadow = NSShadow()
shadow.shadowColor = NSColor.black.withAlphaComponent(0.18)
shadow.shadowBlurRadius = 18
shadow.shadowOffset = NSSize(width: 0, height: -9)
shadow.set()
NSColor(white: 0.975, alpha: 1).setFill()
tile.fill()
NSGraphicsContext.restoreGraphicsState()

// The stem reads as I on its own and completes the D across the gap.
NSColor(white: 0.105, alpha: 1).setFill()
NSBezierPath(roundedRect: NSRect(x: 293, y: 275, width: 104, height: 474),
             xRadius: 24, yRadius: 24).fill()
let bowl = NSBezierPath()
bowl.move(to: NSPoint(x: 474, y: 749))
bowl.line(to: NSPoint(x: 515, y: 749))
bowl.appendArc(withCenter: NSPoint(x: 515, y: 512), radius: 237, startAngle: 90, endAngle: -90, clockwise: true)
bowl.line(to: NSPoint(x: 474, y: 275))
bowl.appendArc(withCenter: NSPoint(x: 474, y: 299), radius: 24, startAngle: -90, endAngle: -180, clockwise: true)
bowl.line(to: NSPoint(x: 450, y: 355))
bowl.appendArc(withCenter: NSPoint(x: 474, y: 355), radius: 24, startAngle: 180, endAngle: 90, clockwise: true)
bowl.line(to: NSPoint(x: 515, y: 379))
bowl.appendArc(withCenter: NSPoint(x: 515, y: 512), radius: 133, startAngle: -90, endAngle: 90)
bowl.line(to: NSPoint(x: 474, y: 645))
bowl.appendArc(withCenter: NSPoint(x: 474, y: 669), radius: 24, startAngle: -90, endAngle: -180, clockwise: true)
bowl.line(to: NSPoint(x: 450, y: 725))
bowl.appendArc(withCenter: NSPoint(x: 474, y: 725), radius: 24, startAngle: 180, endAngle: 90, clockwise: true)
bowl.close()
bowl.fill()
NSGraphicsContext.restoreGraphicsState()
try image.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: "Resources/IconDrawer.png"))
