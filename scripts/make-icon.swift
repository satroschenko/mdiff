// Draws the mDiff app icon and writes the AppIcon asset catalog.
// usage: swift scripts/make-icon.swift [output dir]   (default: App/Assets.xcassets/AppIcon.appiconset)
import AppKit

let outDir = CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "App/Assets.xcassets/AppIcon.appiconset"

func rgb(_ hex: UInt32, _ a: CGFloat = 1) -> CGColor {
    CGColor(srgbRed: CGFloat((hex >> 16) & 0xff) / 255, green: CGFloat((hex >> 8) & 0xff) / 255,
            blue: CGFloat(hex & 0xff) / 255, alpha: a)
}

func roundedRect(_ r: CGRect, _ radius: CGFloat) -> CGPath {
    CGPath(roundedRect: r, cornerWidth: radius, cornerHeight: radius, transform: nil)
}

func linearGradient(_ ctx: CGContext, _ path: CGPath, _ colors: [CGColor], from: CGPoint, to: CGPoint) {
    ctx.saveGState()
    ctx.addPath(path); ctx.clip()
    let g = CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB), colors: colors as CFArray, locations: nil)!
    ctx.drawLinearGradient(g, start: from, end: to, options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
    ctx.restoreGState()
}

/// Draws on a 1024×1024 canvas, y going up (Core Graphics default).
func drawIcon(_ ctx: CGContext) {
    // macOS icon grid: 824 pt body centred on the canvas
    let body = CGRect(x: 100, y: 100, width: 824, height: 824)
    let bodyPath = roundedRect(body, 185)

    // drop shadow under the body
    ctx.saveGState()
    ctx.setShadow(offset: CGSize(width: 0, height: -12), blur: 28, color: rgb(0x000000, 0.35))
    ctx.addPath(bodyPath); ctx.setFillColor(rgb(0x1B1F4B)); ctx.fillPath()
    ctx.restoreGState()

    // background: deep indigo to violet
    linearGradient(ctx, bodyPath, [rgb(0x4B4FD8), rgb(0x2A2C8F), rgb(0x17184F)],
                   from: CGPoint(x: 300, y: 924), to: CGPoint(x: 724, y: 100))
    // soft light from the top
    ctx.saveGState()
    ctx.addPath(bodyPath); ctx.clip()
    let glow = CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB),
                          colors: [rgb(0xFFFFFF, 0.22), rgb(0xFFFFFF, 0)] as CFArray, locations: [0, 1])!
    ctx.drawRadialGradient(glow, startCenter: CGPoint(x: 512, y: 980), startRadius: 0,
                           endCenter: CGPoint(x: 512, y: 980), endRadius: 620, options: [])
    ctx.restoreGState()

    // two code panes
    let paneW: CGFloat = 300, paneH: CGFloat = 470, gap: CGFloat = 36
    let left = CGRect(x: 512 - gap / 2 - paneW, y: 340, width: paneW, height: paneH)
    let right = CGRect(x: 512 + gap / 2, y: 340, width: paneW, height: paneH)
    for pane in [left, right] {
        ctx.saveGState()
        ctx.setShadow(offset: CGSize(width: 0, height: -10), blur: 24, color: rgb(0x000000, 0.35))
        ctx.addPath(roundedRect(pane, 34)); ctx.setFillColor(rgb(0xF7F8FC)); ctx.fillPath()
        ctx.restoreGState()
    }

    // code lines: (indent, length as a fraction of the pane, highlight)
    enum Mark { case none, removed, added }
    let leftLines: [(CGFloat, CGFloat, Mark)] = [(0, 0.55, .none), (1, 0.62, .none), (1, 0.70, .removed),
                                                (1, 0.48, .none), (0, 0.30, .none), (0, 0.60, .none)]
    let rightLines: [(CGFloat, CGFloat, Mark)] = [(0, 0.55, .none), (1, 0.62, .none), (1, 0.66, .added),
                                                 (1, 0.52, .added), (0, 0.30, .none), (0, 0.60, .none)]
    func drawLines(_ lines: [(CGFloat, CGFloat, Mark)], in pane: CGRect) {
        let top = pane.maxY - 58, step: CGFloat = 64, inset: CGFloat = 30, h: CGFloat = 20
        for (i, (indent, len, mark)) in lines.enumerated() {
            let y = top - CGFloat(i) * step
            if mark != .none {
                let band = CGRect(x: pane.minX, y: y - 22, width: pane.width, height: h + 44)
                ctx.saveGState()
                ctx.addPath(roundedRect(pane, 34)); ctx.clip()
                ctx.setFillColor(mark == .removed ? rgb(0xFF5A5F, 0.22) : rgb(0x2FD27A, 0.24))
                ctx.fill(band)
                ctx.restoreGState()
            }
            let x = pane.minX + inset + indent * 34
            let w = (pane.width - inset * 2) * len
            let color: CGColor = switch mark {
            case .none: rgb(0x9AA0B8)
            case .removed: rgb(0xE5484D)
            case .added: rgb(0x18A957)
            }
            ctx.addPath(roundedRect(CGRect(x: x, y: y, width: w, height: h), h / 2))
            ctx.setFillColor(color); ctx.fillPath()
        }
    }
    drawLines(leftLines, in: left)
    drawLines(rightLines, in: right)

    // comment bubble, bottom right, overlapping the right pane
    let bubble = CGRect(x: 548, y: 214, width: 300, height: 196)
    let tail = CGMutablePath()
    tail.move(to: CGPoint(x: bubble.minX + 70, y: bubble.minY + 10))
    tail.addLine(to: CGPoint(x: bubble.minX + 40, y: bubble.minY - 46))
    tail.addLine(to: CGPoint(x: bubble.minX + 128, y: bubble.minY + 10))
    tail.closeSubpath()
    let bubblePath = CGMutablePath()
    bubblePath.addPath(roundedRect(bubble, 56))
    bubblePath.addPath(tail)
    ctx.saveGState()
    ctx.setShadow(offset: CGSize(width: 0, height: -14), blur: 30, color: rgb(0x000000, 0.4))
    ctx.addPath(bubblePath); ctx.setFillColor(rgb(0xFFC83D)); ctx.fillPath()
    ctx.restoreGState()
    linearGradient(ctx, bubblePath, [rgb(0xFFE07A), rgb(0xFFB81F)],
                   from: CGPoint(x: 0, y: bubble.maxY), to: CGPoint(x: 0, y: bubble.minY - 46))
    // text lines in the bubble
    for (i, len) in [CGFloat(0.72), 0.48].enumerated() {
        let r = CGRect(x: bubble.minX + 46, y: bubble.maxY - 72 - CGFloat(i) * 54, width: (bubble.width - 92) * len, height: 22)
        ctx.addPath(roundedRect(r, 11)); ctx.setFillColor(rgb(0x6B4A00, 0.75)); ctx.fillPath()
    }
}

func render(_ px: Int) -> Data {
    let cs = CGColorSpace(name: CGColorSpace.sRGB)!
    let ctx = CGContext(data: nil, width: px, height: px, bitsPerComponent: 8, bytesPerRow: 0, space: cs,
                        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    ctx.interpolationQuality = .high
    ctx.scaleBy(x: CGFloat(px) / 1024, y: CGFloat(px) / 1024)
    drawIcon(ctx)
    let rep = NSBitmapImageRep(cgImage: ctx.makeImage()!)
    return rep.representation(using: .png, properties: [:])!
}

try FileManager.default.createDirectory(atPath: outDir, withIntermediateDirectories: true)
var images: [[String: String]] = []
for pt in [16, 32, 128, 256, 512] {
    for scale in [1, 2] {
        let name = "icon_\(pt)x\(pt)\(scale == 2 ? "@2x" : "").png"
        try render(pt * scale).write(to: URL(fileURLWithPath: "\(outDir)/\(name)"))
        images.append(["idiom": "mac", "size": "\(pt)x\(pt)", "scale": "\(scale)x", "filename": name])
    }
}
let contents: [String: Any] = ["images": images, "info": ["version": 1, "author": "xcode"]]
try JSONSerialization.data(withJSONObject: contents, options: [.prettyPrinted, .sortedKeys])
    .write(to: URL(fileURLWithPath: "\(outDir)/Contents.json"))
let catalog = (outDir as NSString).deletingLastPathComponent
try #"{ "info" : { "author" : "xcode", "version" : 1 } }"#.write(toFile: "\(catalog)/Contents.json", atomically: true, encoding: .utf8)
print("wrote \(outDir)")
