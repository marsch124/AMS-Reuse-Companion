import AppKit
import CoreGraphics

// App icon: a calm violet with a gentle light-to-deep fall, and ONE white hand-drawn symbol: a price tag inside an
// arrow that comes round again. 24-point grid, one 1.9 stroke with round ends, no fill, opaque on iPhone (TestFlight
// refuses transparency). Hand-drawn, because Apple's licence does not allow SF Symbols in app icons.
//   Run from the repo:  swift Tools/make-icon.swift
let top = CGColor(red: 0x8B / 255.0, green: 0x5C / 255.0, blue: 0xF0 / 255.0, alpha: 1)
let bottom = CGColor(red: 0x5F / 255.0, green: 0x2F / 255.0, blue: 0xC8 / 255.0, alpha: 1)
func symbol(_ ctx: CGContext) {
    // The way round: most of a circle, open at the upper right, with its arrowhead.
    let round = CGMutablePath()
    round.addArc(center: CGPoint(x: 12, y: 12.1), radius: 9.1, startAngle: -0.42, endAngle: -1.02, clockwise: false)
    ctx.addPath(round)
    let head = CGMutablePath()
    head.move(to: CGPoint(x: 16.3, y: 7.35))
    head.addCurve(to: CGPoint(x: 20.35, y: 8.2), control1: CGPoint(x: 17.6, y: 7.75), control2: CGPoint(x: 19.0, y: 8.05))
    head.addCurve(to: CGPoint(x: 21.2, y: 4.1), control1: CGPoint(x: 20.75, y: 6.9), control2: CGPoint(x: 21.0, y: 5.5))
    ctx.addPath(head)
    // The tag, tilted a little, with its hole.
    let tag = CGMutablePath()
    tag.move(to: CGPoint(x: 7.9, y: 8.5))
    tag.addCurve(to: CGPoint(x: 11.9, y: 8.35), control1: CGPoint(x: 9.2, y: 8.35), control2: CGPoint(x: 10.6, y: 8.3))
    tag.addLine(to: CGPoint(x: 16.0, y: 12.5))
    tag.addCurve(to: CGPoint(x: 12.2, y: 16.35), control1: CGPoint(x: 14.8, y: 13.8), control2: CGPoint(x: 13.5, y: 15.1))
    tag.addLine(to: CGPoint(x: 7.95, y: 12.3))
    tag.closeSubpath()
    ctx.addPath(tag)
    ctx.setLineWidth(1.9); ctx.strokePath()
    ctx.setFillColor(CGColor(red: 1, green: 1, blue: 1, alpha: 1))
    ctx.fillEllipse(in: CGRect(x: 9.6, y: 10.0, width: 1.9, height: 1.9))
}
/// `tile`: the part of the canvas the coloured tile fills (1 = edge to edge, for iPhone; the Mac tile is smaller and rounded).
func draw(size: Int, tile: CGFloat, rounded: Bool, alpha: Bool) -> CGImage {
    let cs = CGColorSpace(name: CGColorSpace.sRGB)!
    let info = alpha ? CGImageAlphaInfo.premultipliedLast.rawValue : CGImageAlphaInfo.noneSkipLast.rawValue
    let ctx = CGContext(data: nil, width: size, height: size, bitsPerComponent: 8, bytesPerRow: 0, space: cs, bitmapInfo: info)!
    let side = CGFloat(size) * tile, inset = (CGFloat(size) - side) / 2
    let rect = CGRect(x: inset, y: inset, width: side, height: side)
    ctx.saveGState()
    if rounded { ctx.addPath(CGPath(roundedRect: rect, cornerWidth: side * 0.2237, cornerHeight: side * 0.2237, transform: nil)); ctx.clip() } else { ctx.clip(to: rect) }
    let g = CGGradient(colorsSpace: cs, colors: [top, bottom] as CFArray, locations: [0, 1])!
    ctx.drawLinearGradient(g, start: CGPoint(x: 0, y: rect.maxY), end: CGPoint(x: 0, y: rect.minY), options: [])
    ctx.restoreGState()
    let share: CGFloat = 0.78, s = side * share / 24, off = inset + (side - 24 * s) / 2
    ctx.translateBy(x: off, y: CGFloat(size) - off)   // flip so the 24 grid reads top-down like an SVG
    ctx.scaleBy(x: s, y: -s)
    ctx.setStrokeColor(CGColor(red: 1, green: 1, blue: 1, alpha: 1))
    ctx.setLineCap(.round); ctx.setLineJoin(.round)
    symbol(ctx)
    return ctx.makeImage()!
}
let dir = URL(fileURLWithPath: FileManager.default.currentDirectoryPath).appendingPathComponent("App/Resources/Assets.xcassets/AppIcon.appiconset")
try! FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
func write(_ img: CGImage, _ name: String) { try! NSBitmapImageRep(cgImage: img).representation(using: .png, properties: [:])!.write(to: dir.appendingPathComponent(name)) }
write(draw(size: 1024, tile: 1, rounded: false, alpha: false), "icon-1024.png")
for (name, px) in [("mac-16", 16), ("mac-16@2x", 32), ("mac-32", 32), ("mac-32@2x", 64), ("mac-128", 128), ("mac-128@2x", 256), ("mac-256", 256), ("mac-256@2x", 512), ("mac-512", 512), ("mac-512@2x", 1024)] {
    write(draw(size: px, tile: 0.805, rounded: true, alpha: true), name + ".png")
}
print("wrote icons to", dir.path)
