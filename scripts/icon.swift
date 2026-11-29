// Draws Kairo's app icon: the black notch surface hanging from the top of a steel tile,
// with the amber held dot in its right wing. Usage: swift scripts/icon.swift out.png [size]
import AppKit

let args = CommandLine.arguments
let out = args.count > 1 ? args[1] : "Kairo-1024.png"
let size = args.count > 2 ? CGFloat(Double(args[2]) ?? 1024) : 1024
let s = size / 1024

func hex(_ v: UInt32, _ a: CGFloat = 1) -> CGColor {
    CGColor(srgbRed: CGFloat((v >> 16) & 0xff) / 255, green: CGFloat((v >> 8) & 0xff) / 255, blue: CGFloat(v & 0xff) / 255, alpha: a)
}

let cs = CGColorSpace(name: CGColorSpace.sRGB)!
let ctx = CGContext(data: nil, width: Int(size), height: Int(size), bitsPerComponent: 8, bytesPerRow: 0,
                    space: cs, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
ctx.translateBy(x: 0, y: size)
ctx.scaleBy(x: 1, y: -1)

// macOS icon grid: an 824pt body inset 100pt, corner radius ~185.
let body = CGRect(x: 100 * s, y: 100 * s, width: 824 * s, height: 824 * s)
let tile = CGPath(roundedRect: body, cornerWidth: 185 * s, cornerHeight: 185 * s, transform: nil)

ctx.saveGState()
ctx.setShadow(offset: CGSize(width: 0, height: 10 * s), blur: 28 * s, color: hex(0x000000, 0.35))
ctx.addPath(tile)
ctx.setFillColor(hex(0x1f2329))
ctx.fillPath()
ctx.restoreGState()

ctx.saveGState()
ctx.addPath(tile)
ctx.clip()
let grad = CGGradient(colorsSpace: cs, colors: [hex(0x3f464d), hex(0x1f2329)] as CFArray, locations: [0, 1])!
ctx.drawLinearGradient(grad, start: CGPoint(x: 0, y: body.minY), end: CGPoint(x: 0, y: body.maxY), options: [])

// The notch surface: flat top flush with the tile edge, outward flares, rounded bottom corners.
let w = 600 * s, h = 188 * s, r = 70 * s, flare = 30 * s
let x0 = (size - w) / 2, y0 = body.minY
let p = CGMutablePath()
p.move(to: CGPoint(x: x0 - flare, y: y0))
p.addQuadCurve(to: CGPoint(x: x0, y: y0 + flare), control: CGPoint(x: x0, y: y0))
p.addLine(to: CGPoint(x: x0, y: y0 + h - r))
p.addQuadCurve(to: CGPoint(x: x0 + r, y: y0 + h), control: CGPoint(x: x0, y: y0 + h))
p.addLine(to: CGPoint(x: x0 + w - r, y: y0 + h))
p.addQuadCurve(to: CGPoint(x: x0 + w, y: y0 + h - r), control: CGPoint(x: x0 + w, y: y0 + h))
p.addLine(to: CGPoint(x: x0 + w, y: y0 + flare))
p.addQuadCurve(to: CGPoint(x: x0 + w + flare, y: y0), control: CGPoint(x: x0 + w, y: y0))
p.closeSubpath()
ctx.addPath(p)
ctx.setFillColor(hex(0x000000))
ctx.fillPath()

// The held dot in the right wing; a short steel bar for the wait in the left.
let d = 84 * s
let cy = y0 + h / 2 + 6 * s
let cx = x0 + w - 112 * s
ctx.setFillColor(hex(0xffb42c))
ctx.fillEllipse(in: CGRect(x: cx - d / 2, y: cy - d / 2, width: d, height: d))
ctx.setFillColor(hex(0x575e67))
ctx.addPath(CGPath(roundedRect: CGRect(x: x0 + 76 * s, y: cy - 13 * s, width: 120 * s, height: 26 * s),
                   cornerWidth: 13 * s, cornerHeight: 13 * s, transform: nil))
ctx.fillPath()
ctx.restoreGState()

let rep = NSBitmapImageRep(cgImage: ctx.makeImage()!)
try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: out))
