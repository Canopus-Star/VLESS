import AppKit

let S = 1024
let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: S, pixelsHigh: S, bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
NSGraphicsContext.saveGraphicsState()
NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)

let inset: CGFloat = 96
let rect = NSRect(x: inset, y: inset, width: CGFloat(S) - inset * 2, height: CGFloat(S) - inset * 2)
let path = NSBezierPath(roundedRect: rect, xRadius: 190, yRadius: 190)

// soft outer shadow
let shadow = NSShadow()
shadow.shadowColor = NSColor.black.withAlphaComponent(0.35)
shadow.shadowBlurRadius = 36
shadow.shadowOffset = NSSize(width: 0, height: -14)
shadow.set()

// main gradient
let grad = NSGradient(colors: [
    NSColor(calibratedRed: 0.55, green: 0.38, blue: 1.00, alpha: 1),
    NSColor(calibratedRed: 0.33, green: 0.52, blue: 1.00, alpha: 1),
    NSColor(calibratedRed: 0.13, green: 0.76, blue: 1.00, alpha: 1)
])!
grad.draw(in: path, angle: -55)

// inner highlight
NSGraphicsContext.current?.saveGraphicsState()
path.addClip()
let hl = NSBezierPath(ovalIn: NSRect(x: 40, y: 560, width: 620, height: 480))
NSColor.white.withAlphaComponent(0.16).setFill()
hl.fill()
let hl2 = NSBezierPath(ovalIn: NSRect(x: 560, y: 40, width: 520, height: 420))
NSColor(calibratedRed: 0.8, green: 1.0, blue: 1.0, alpha: 0.14).setFill()
hl2.fill()
NSGraphicsContext.current?.restoreGraphicsState()

// border
NSColor.white.withAlphaComponent(0.28).setStroke()
path.lineWidth = 6
path.stroke()

// letter V
let font = NSFont.systemFont(ofSize: 470, weight: .heavy)
let text = NSAttributedString(string: "V", attributes: [.font: font, .foregroundColor: NSColor.white])
let tsize = text.size()
let trect = NSRect(x: (CGFloat(S) - tsize.width) / 2, y: (CGFloat(S) - tsize.height) / 2 - 10, width: tsize.width, height: tsize.height)
let tshadow = NSShadow()
tshadow.shadowColor = NSColor.black.withAlphaComponent(0.30)
tshadow.shadowBlurRadius = 24
tshadow.shadowOffset = NSSize(width: 0, height: -10)
tshadow.set()
text.draw(in: trect)

NSGraphicsContext.restoreGraphicsState()

let data = rep.representation(using: .png, properties: [:])!
try! data.write(to: URL(fileURLWithPath: CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "icon.png"))
print("icon written")
