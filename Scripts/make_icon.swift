import Foundation
import CoreGraphics
import ImageIO
import UniformTypeIdentifiers

func drawIcon(size: Int) -> CGImage? {
    let s = CGFloat(size)
    let cs = CGColorSpaceCreateDeviceRGB()
    guard let ctx = CGContext(data: nil,
                              width: size,
                              height: size,
                              bitsPerComponent: 8,
                              bytesPerRow: 0,
                              space: cs,
                              bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
    ctx.scaleBy(x: s / 1024.0, y: s / 1024.0)
    ctx.setAllowsAntialiasing(true)
    ctx.interpolationQuality = .high

    // Background rounded square with blue gradient
    let bgRect = CGRect(x: 0, y: 0, width: 1024, height: 1024)
    let bgPath = CGPath(roundedRect: bgRect, cornerWidth: 230, cornerHeight: 230, transform: nil)
    ctx.saveGState()
    ctx.addPath(bgPath)
    ctx.clip()
    let colors = [CGColor(red: 0.36, green: 0.80, blue: 1.0, alpha: 1.0),
                  CGColor(red: 0.04, green: 0.42, blue: 1.0, alpha: 1.0)] as CFArray
    let grad = CGGradient(colorsSpace: cs, colors: colors, locations: [0, 1])!
    ctx.drawLinearGradient(grad,
                           start: CGPoint(x: 200, y: 1024),
                           end: CGPoint(x: 824, y: 0),
                           options: [])
    let hl = [CGColor(red: 1, green: 1, blue: 1, alpha: 0.32),
              CGColor(red: 1, green: 1, blue: 1, alpha: 0.0)] as CFArray
    let hlg = CGGradient(colorsSpace: cs, colors: hl, locations: [0, 1])!
    ctx.drawRadialGradient(hlg,
                           startCenter: CGPoint(x: 260, y: 900), startRadius: 0,
                           endCenter: CGPoint(x: 260, y: 900), endRadius: 520,
                           options: [])
    ctx.restoreGState()

    // White "screen / menu bar" card
    let card = CGRect(x: 196, y: 232, width: 632, height: 560)
    let cardPath = CGPath(roundedRect: card, cornerWidth: 92, cornerHeight: 92, transform: nil)
    ctx.saveGState()
    ctx.setShadow(offset: CGSize(width: 0, height: -14), blur: 40,
                  color: CGColor(red: 0, green: 0.15, blue: 0.5, alpha: 0.35))
    ctx.addPath(cardPath)
    ctx.setFillColor(CGColor(red: 1, green: 1, blue: 1, alpha: 0.97))
    ctx.fillPath()
    ctx.restoreGState()

    // Top strip (menu bar) inside the card
    ctx.saveGState()
    ctx.addPath(cardPath)
    ctx.clip()
    let strip = CGRect(x: 196, y: 660, width: 632, height: 132)
    ctx.addPath(CGPath(rect: strip, transform: nil))
    ctx.clip()
    let sc = [CGColor(red: 0.25, green: 0.72, blue: 1.0, alpha: 1.0),
              CGColor(red: 0.04, green: 0.46, blue: 1.0, alpha: 1.0)] as CFArray
    let sg = CGGradient(colorsSpace: cs, colors: sc, locations: [0, 1])!
    ctx.drawLinearGradient(sg,
                           start: CGPoint(x: 196, y: 792),
                           end: CGPoint(x: 828, y: 660),
                           options: [])
    ctx.restoreGState()

    // Three dots on the strip
    ctx.setFillColor(CGColor(red: 1, green: 1, blue: 1, alpha: 1.0))
    for i in 0..<3 {
        let cx = 300 + CGFloat(i) * 78
        let cy: CGFloat = 726
        ctx.fillEllipse(in: CGRect(x: cx - 21, y: cy - 21, width: 42, height: 42))
    }

    // Chevron-down on the right side of the strip
    ctx.setStrokeColor(CGColor(red: 1, green: 1, blue: 1, alpha: 0.95))
    ctx.setLineWidth(24)
    ctx.setLineCap(.round)
    ctx.setLineJoin(.round)
    ctx.move(to: CGPoint(x: 700, y: 744))
    ctx.addLine(to: CGPoint(x: 736, y: 708))
    ctx.addLine(to: CGPoint(x: 772, y: 744))
    ctx.strokePath()

    // Big ellipsis in the card body
    ctx.setFillColor(CGColor(red: 0.04, green: 0.47, blue: 1.0, alpha: 1.0))
    for i in 0..<3 {
        let cx = 384 + CGFloat(i) * 128
        let cy: CGFloat = 472
        ctx.fillEllipse(in: CGRect(x: cx - 44, y: cy - 44, width: 88, height: 88))
    }

    // Soft pill at the bottom of the card
    ctx.setFillColor(CGColor(red: 0.04, green: 0.47, blue: 1.0, alpha: 0.16))
    let pill = CGRect(x: 300, y: 296, width: 424, height: 46)
    ctx.addPath(CGPath(roundedRect: pill, cornerWidth: 23, cornerHeight: 23, transform: nil))
    ctx.fillPath()

    return ctx.makeImage()
}

func writePNG(_ image: CGImage, to url: URL) {
    guard let dest = CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil) else {
        print("failed to create destination: \(url.path)")
        return
    }
    CGImageDestinationAddImage(dest, image, nil)
    CGImageDestinationFinalize(dest)
}

let outDir = CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "/tmp/BarHider.iconset"
let fm = FileManager.default
try? fm.removeItem(atPath: outDir)
try! fm.createDirectory(atPath: outDir, withIntermediateDirectories: true)

let entries: [(String, Int)] = [
    ("icon_16x16.png", 16),
    ("icon_16x16@2x.png", 32),
    ("icon_32x32.png", 32),
    ("icon_32x32@2x.png", 64),
    ("icon_128x128.png", 128),
    ("icon_128x128@2x.png", 256),
    ("icon_256x256.png", 256),
    ("icon_256x256@2x.png", 512),
    ("icon_512x512.png", 512),
    ("icon_512x512@2x.png", 1024)
]

for (name, size) in entries {
    guard let image = drawIcon(size: size) else {
        print("failed to draw \(size)")
        continue
    }
    writePNG(image, to: URL(fileURLWithPath: outDir).appendingPathComponent(name))
}
print("iconset written to \(outDir)")
