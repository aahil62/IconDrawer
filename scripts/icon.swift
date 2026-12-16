import AppKit

let canvas = NSImage(size: NSSize(width: 1024, height: 1024))
canvas.lockFocusFlipped(true)
func color(_ rgb: Int) -> NSColor {
    NSColor(srgbRed: CGFloat(rgb >> 16) / 255, green: CGFloat((rgb >> 8) & 255) / 255,
            blue: CGFloat(rgb & 255) / 255, alpha: 1)
}
func tile(_ rect: NSRect, _ r: CGFloat, _ a: Int, _ b: Int) {
    let path = NSBezierPath(roundedRect: rect, xRadius: r, yRadius: r)
    NSGradient(starting: color(a), ending: color(b))!.draw(in: path, angle: 75)
}
let shadow = NSShadow()
shadow.shadowColor = NSColor.black.withAlphaComponent(0.25)
shadow.shadowBlurRadius = 20
shadow.shadowOffset = NSSize(width: 0, height: -10)
NSGraphicsContext.saveGraphicsState()
shadow.set()
tile(NSRect(x: 100, y: 100, width: 824, height: 824), 193, 0x365b88, 0x0a1c39)
NSGraphicsContext.restoreGraphicsState()
tile(NSRect(x: 225, y: 287, width: 574, height: 345), 92, 0x071c34, 0x173459)
for (i, shade) in [0x76e9db, 0x7ec5ff, 0xb5aaff].enumerated() {
    tile(NSRect(x: 297+i*161, y: 357, width: 108, height: 108), 45, shade, shade)
}
let tray = NSBezierPath()
tray.move(to: NSPoint(x: 225,y: 529))
tray.line(to: NSPoint(x: 388,y: 529))
tray.curve(to: NSPoint(x: 512,y: 618),controlPoint1: NSPoint(x: 418,y: 529),controlPoint2: NSPoint(x: 423,y: 618))
tray.curve(to: NSPoint(x: 636,y: 529),controlPoint1: NSPoint(x: 601,y: 618),controlPoint2: NSPoint(x: 606,y: 529))
tray.line(to: NSPoint(x: 799,y: 529))
tray.line(to: NSPoint(x: 799,y: 641))
tray.curve(to: NSPoint(x: 703,y: 737),controlPoint1: NSPoint(x: 799,y: 698),controlPoint2: NSPoint(x: 760,y: 737))
tray.line(to: NSPoint(x: 321,y: 737))
tray.curve(to: NSPoint(x: 225,y: 641),controlPoint1: NSPoint(x: 264,y: 737),controlPoint2: NSPoint(x: 225,y: 698))
tray.close()
NSGradient(starting: .white, ending: color(0xbce5ff))!.draw(in: tray, angle: 90)
canvas.unlockFocus()
let bitmap = NSBitmapImageRep(data: canvas.tiffRepresentation!)!
try bitmap.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: "IconDrawer.png"))
