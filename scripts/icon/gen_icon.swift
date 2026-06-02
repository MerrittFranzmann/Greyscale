import AppKit

let size: CGFloat = 1024
let rep = NSBitmapImageRep(
    bitmapDataPlanes: nil, pixelsWide: Int(size), pixelsHigh: Int(size),
    bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
    colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!

let ctx = NSGraphicsContext(bitmapImageRep: rep)!
NSGraphicsContext.saveGraphicsState()
NSGraphicsContext.current = ctx
let cg = ctx.cgContext

cg.clear(CGRect(x: 0, y: 0, width: size, height: size))

// Rounded-rect body (macOS squircle-ish), with margin for the icon grid.
let inset: CGFloat = 100
let body = CGRect(x: inset, y: inset, width: size - 2*inset, height: size - 2*inset)
let radius = body.width * 0.2237
let bodyPath = NSBezierPath(roundedRect: body, xRadius: radius, yRadius: radius)

// Dark neutral vertical gradient fill.
cg.saveGState()
bodyPath.addClip()
let space = CGColorSpaceCreateDeviceRGB()
let bg = CGGradient(colorsSpace: space,
    colors: [NSColor(white: 0.27, alpha: 1).cgColor,
             NSColor(white: 0.12, alpha: 1).cgColor] as CFArray,
    locations: [0, 1])!
cg.drawLinearGradient(bg, start: CGPoint(x: 0, y: body.maxY), end: CGPoint(x: 0, y: body.minY), options: [])
cg.restoreGState()

// Subtle top highlight along the rim for depth.
cg.saveGState()
bodyPath.addClip()
NSColor(white: 1.0, alpha: 0.06).setStroke()
bodyPath.lineWidth = 6
bodyPath.stroke()
cg.restoreGState()

// Centered light-gray disc with a soft drop shadow.
let d = body.width * 0.46
let circle = CGRect(x: (size - d)/2, y: (size - d)/2, width: d, height: d)
let circlePath = NSBezierPath(ovalIn: circle)

cg.saveGState()
cg.setShadow(offset: CGSize(width: 0, height: -16), blur: 46,
             color: NSColor(white: 0, alpha: 0.40).cgColor)
NSColor(white: 0.88, alpha: 1).setFill()
circlePath.fill()
cg.restoreGState()

cg.saveGState()
circlePath.addClip()
let disc = CGGradient(colorsSpace: space,
    colors: [NSColor(white: 0.97, alpha: 1).cgColor,
             NSColor(white: 0.78, alpha: 1).cgColor] as CFArray,
    locations: [0, 1])!
cg.drawLinearGradient(disc, start: CGPoint(x: 0, y: circle.maxY), end: CGPoint(x: 0, y: circle.minY), options: [])
cg.restoreGState()

NSGraphicsContext.restoreGraphicsState()

let out = URL(fileURLWithPath: "/tmp/greyscale_icon_1024.png")
try! rep.representation(using: .png, properties: [:])!.write(to: out)
print("wrote \(out.path)")
