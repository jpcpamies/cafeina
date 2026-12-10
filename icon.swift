// Builds the app icon as an .iconset:  swiftc icon.swift -o icon && ./icon AppIcon.iconset
// Style: white tile; main shape filled with a vertical lilac → periwinkle → strong blue gradient
// (colors measured from the reference icon), no shadow behind it; details in translucent white "glass".
import AppKit

func rgb(_ hex: UInt32, _ a: CGFloat = 1) -> CGColor {
    CGColor(srgbRed: CGFloat((hex >> 16) & 0xFF) / 255, green: CGFloat((hex >> 8) & 0xFF) / 255, blue: CGFloat(hex & 0xFF) / 255, alpha: a)
}

/// Draws the icon on a 1024×1024 canvas (y up).
func drawIcon(_ c: CGContext) {
    let space = CGColorSpace(name: CGColorSpace.sRGB)!
    func gradient(_ colors: [CGColor], _ locs: [CGFloat]) -> CGGradient {
        CGGradient(colorsSpace: space, colors: colors as CFArray, locations: locs)!
    }

    // 1. Tile: macOS grid (824 px square, 100 px margin), white → very light gray, hairline edge, faint shadow.
    let tile = CGRect(x: 100, y: 100, width: 824, height: 824)
    let tilePath = CGPath(roundedRect: tile, cornerWidth: 185, cornerHeight: 185, transform: nil)
    c.saveGState()
    c.setShadow(offset: CGSize(width: 0, height: -6), blur: 18, color: rgb(0x000000, 0.18))
    c.addPath(tilePath); c.setFillColor(rgb(0xFFFFFF)); c.fillPath()
    c.restoreGState()
    c.saveGState(); c.addPath(tilePath); c.clip()
    c.drawLinearGradient(gradient([rgb(0xFFFEFF), rgb(0xF3F3F4)], [0, 1]),
                         start: CGPoint(x: 512, y: 924), end: CGPoint(x: 512, y: 100), options: [])
    c.restoreGState()
    c.addPath(CGPath(roundedRect: tile.insetBy(dx: 1, dy: 1), cornerWidth: 184, cornerHeight: 184, transform: nil))
    c.setStrokeColor(rgb(0x000000, 0.07)); c.setLineWidth(2); c.strokePath()

    // 2. Main shape: a coffee bean (tilted oval). No shadow behind it.
    let a: CGFloat = 322, b: CGFloat = 240                 // half axes of the bean
    var bean = CGAffineTransform(translationX: 512, y: 512).rotated(by: 35 * .pi / 180)
    let bodyPath = CGPath(ellipseIn: CGRect(x: -a, y: -b, width: 2 * a, height: 2 * b), transform: &bean)
    let body = bodyPath.boundingBoxOfPath
    c.saveGState(); c.addPath(bodyPath); c.clip()
    // Saturated vertical gradient: lilac at the top, periwinkle in the middle, deep violet-blue at the bottom.
    c.drawLinearGradient(gradient([rgb(0xC3A8FF), rgb(0xAE95FC), rgb(0x8C8CF9), rgb(0x6F86F9), rgb(0x4A4FF6), rgb(0x3328F4)],
                                  [0, 0.22, 0.45, 0.62, 0.82, 1]),
                         start: CGPoint(x: 512, y: body.maxY), end: CGPoint(x: 512, y: body.minY), options: [])
    // Three colour blooms: lilac top centre, periwinkle left, deep violet-blue bottom.
    func bloom(_ hex: UInt32, _ a: CGFloat, _ p: CGPoint, _ r: CGFloat) {
        c.drawRadialGradient(gradient([rgb(hex, a), rgb(hex, 0)], [0, 1]), startCenter: p, startRadius: 0, endCenter: p, endRadius: r, options: [])
    }
    bloom(0xC2A4FF, 0.9, CGPoint(x: body.midX + 30, y: body.maxY - body.height * 0.22), 300)
    bloom(0x7FA4FB, 0.8, CGPoint(x: body.minX + body.width * 0.22, y: body.minY + body.height * 0.50), 250)
    bloom(0x2C1FF2, 0.7, CGPoint(x: body.midX + 60, y: body.minY + 30), 260)
    // Soft rim light just inside the outline (clipped, so it only glows inwards).
    c.saveGState(); c.setShadow(offset: .zero, blur: 18, color: rgb(0xDCE4FF, 0.9))
    c.addPath(bodyPath); c.setStrokeColor(rgb(0xDCE4FF, 0.55)); c.setLineWidth(10); c.strokePath(); c.restoreGState()
    c.restoreGState()

    // 3. Detail in frosted "glass": the bean's groove, an S curve from tip to tip that
    //    splits the bean into its two halves. Clipped to the bean, so it ends at the outline.
    let t: CGFloat = 42
    let groove = CGMutablePath()
    groove.move(to: CGPoint(x: -a - 40, y: -18), transform: bean)
    groove.addCurve(to: CGPoint(x: a + 40, y: 18),
                    control1: CGPoint(x: -a * 0.30, y: b * 0.62), control2: CGPoint(x: a * 0.30, y: -b * 0.62), transform: bean)
    let path = groove.copy(strokingWithWidth: t, lineCap: .round, lineJoin: .round, miterLimit: 10).normalized()
    let r = path.boundingBoxOfPath
    c.saveGState(); c.addPath(bodyPath); c.clip()
    c.saveGState()
    c.setShadow(offset: .zero, blur: 16, color: rgb(0xF0F4FF, 0.55))
    c.addPath(path); c.setFillColor(rgb(0xEEF2FE, 0.5)); c.fillPath()
    c.restoreGState()
    c.saveGState(); c.addPath(path); c.clip()
    c.drawLinearGradient(gradient([rgb(0xF4F6FF, 0.92), rgb(0xE6ECFE, 0.78)], [0, 1]),
                         start: CGPoint(x: r.midX, y: r.maxY), end: CGPoint(x: r.midX, y: r.minY), options: [])
    c.restoreGState()
    c.addPath(path); c.setStrokeColor(rgb(0xFFFFFF, 0.6)); c.setLineWidth(2); c.strokePath()
    c.restoreGState()
}

let out = CommandLine.arguments[1]
for (px, name) in [(16,"16x16"),(32,"16x16@2x"),(32,"32x32"),(64,"32x32@2x"),(128,"128x128"),(256,"128x128@2x"),(256,"256x256"),(512,"256x256@2x"),(512,"512x512"),(1024,"512x512@2x")] {
    let c = CGContext(data: nil, width: px, height: px, bitsPerComponent: 8, bytesPerRow: 0,
                      space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    c.interpolationQuality = .high
    c.scaleBy(x: CGFloat(px) / 1024, y: CGFloat(px) / 1024)
    drawIcon(c)
    let rep = NSBitmapImageRep(cgImage: c.makeImage()!)
    try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: "\(out)/icon_\(name).png"))
}
