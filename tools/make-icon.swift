// Draws OmniLens's 1024 px app icon: a camera lens (graphite barrel, glass, rings) with one amber glint, the app's accent.
// Usage: swift tools/make-icon.swift out.png
import AppKit

let size: CGFloat = 1024
let image = NSImage(size: NSSize(width: size, height: size))
image.lockFocus()
let ctx = NSGraphicsContext.current!.cgContext

// macOS icon tile: 824 px rounded square centred on the canvas
let tile = CGRect(x: 100, y: 100, width: 824, height: 824)
ctx.addPath(CGPath(roundedRect: tile, cornerWidth: 185, cornerHeight: 185, transform: nil))
ctx.clip()
let bg = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(),
                    colors: [CGColor(red: 0.20, green: 0.21, blue: 0.24, alpha: 1), CGColor(red: 0.08, green: 0.09, blue: 0.11, alpha: 1)] as CFArray,
                    locations: [0, 1])!
ctx.drawLinearGradient(bg, start: CGPoint(x: 512, y: 924), end: CGPoint(x: 512, y: 100), options: [])

let c = CGPoint(x: 512, y: 512)
func circle(_ r: CGFloat) -> CGRect { CGRect(x: c.x - r, y: c.y - r, width: r * 2, height: r * 2) }

// barrel and rings
ctx.setFillColor(CGColor(red: 0.04, green: 0.04, blue: 0.05, alpha: 1))
ctx.fillEllipse(in: circle(330))
for (r, w, g) in [(318.0, 14.0, 0.42), (262.0, 6.0, 0.30), (214.0, 4.0, 0.24)] {
    ctx.setStrokeColor(CGColor(gray: g, alpha: 1))
    ctx.setLineWidth(w)
    ctx.strokeEllipse(in: circle(r))
}
// glass
let glass = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(),
                       colors: [CGColor(red: 0.16, green: 0.20, blue: 0.30, alpha: 1), CGColor(red: 0.02, green: 0.03, blue: 0.06, alpha: 1)] as CFArray,
                       locations: [0, 1])!
ctx.saveGState()
ctx.addEllipse(in: circle(200))
ctx.clip()
ctx.drawRadialGradient(glass, startCenter: CGPoint(x: 460, y: 580), startRadius: 0, endCenter: c, endRadius: 200, options: [])
ctx.restoreGState()
// amber glint, upper left
ctx.setStrokeColor(CGColor(red: 0xE0 / 255, green: 0xB0 / 255, blue: 0x4A / 255, alpha: 1))
ctx.setLineWidth(26)
ctx.setLineCap(.round)
ctx.addArc(center: c, radius: 150, startAngle: .pi * 0.58, endAngle: .pi * 0.88, clockwise: false)
ctx.strokePath()
ctx.setFillColor(CGColor(red: 1, green: 0.92, blue: 0.75, alpha: 0.9))
ctx.fillEllipse(in: CGRect(x: 560, y: 590, width: 34, height: 34))

image.unlockFocus()
let rep = NSBitmapImageRep(data: image.tiffRepresentation!)!
try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: CommandLine.arguments[1]))
