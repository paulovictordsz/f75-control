// Desenha o ícone do app (1024x1024) em PNG.
// uso: swift scripts/make-icon.swift <Layout.swift> <saida.png>
import AppKit
import CoreGraphics
import Foundation

let args = CommandLine.arguments
let layoutSource = try! String(contentsOfFile: args[1], encoding: .utf8)
let output = args[2]

// Key rectangles straight from the app's layout (official app canvas, 600x231).
struct Key { let legend: String; let r: CGRect }
let regex = try! NSRegularExpression(pattern: #"k\((\d+), "((?:[^"\\]|\\.)*)", (\d+), (\d+), (\d+), (\d+)\)"#)
var keys: [Key] = []
for m in regex.matches(in: layoutSource, range: NSRange(layoutSource.startIndex..., in: layoutSource)) {
    func n(_ i: Int) -> CGFloat { CGFloat(Double(layoutSource[Range(m.range(at: i), in: layoutSource)!])!) }
    let legend = String(layoutSource[Range(m.range(at: 2), in: layoutSource)!])
    keys.append(Key(legend: legend, r: CGRect(x: n(3), y: n(4), width: n(5) - n(3), height: n(6) - n(4))))
}

func rgb(_ hex: UInt32, _ a: CGFloat = 1) -> CGColor {
    CGColor(srgbRed: CGFloat(hex >> 16 & 0xff) / 255, green: CGFloat(hex >> 8 & 0xff) / 255, blue: CGFloat(hex & 0xff) / 255, alpha: a)
}
func mix(_ a: UInt32, _ b: UInt32, _ t: CGFloat) -> CGColor {
    func c(_ v: UInt32, _ s: UInt32) -> CGFloat { CGFloat(v >> s & 0xff) / 255 }
    func m(_ s: UInt32) -> CGFloat { c(a, s) + (c(b, s) - c(a, s)) * t }
    return CGColor(srgbRed: m(16), green: m(8), blue: m(0), alpha: 1)
}

let lime: UInt32 = 0xD6FF91, deepGreen: UInt32 = 0x3D7400, ink: UInt32 = 0x0A0A0A

let size = 1024
let ctx = CGContext(data: nil, width: size, height: size, bitsPerComponent: 8, bytesPerRow: 0,
                    space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
// Flip to top-left origin, like the layout coordinates.
ctx.translateBy(x: 0, y: CGFloat(size))
ctx.scaleBy(x: 1, y: -1)

// macOS icon grid: 824pt squircle centred in 1024, with a soft shadow.
let tile = CGRect(x: 100, y: 100, width: 824, height: 824)
let tilePath = CGPath(roundedRect: tile, cornerWidth: 186, cornerHeight: 186, transform: nil)
ctx.saveGState()
ctx.setShadow(offset: CGSize(width: 0, height: 14), blur: 28, color: rgb(0x000000, 0.45))
ctx.addPath(tilePath); ctx.setFillColor(rgb(ink)); ctx.fillPath()
ctx.restoreGState()

ctx.saveGState()
ctx.addPath(tilePath); ctx.clip()
// Background: near-black with a faint lift at the top.
let bg = CGGradient(colorsSpace: nil, colors: [rgb(0x1E1F1B), rgb(ink)] as CFArray, locations: [0, 1])!
ctx.drawLinearGradient(bg, start: CGPoint(x: 512, y: 100), end: CGPoint(x: 512, y: 924), options: [])
// Green glow behind the keyboard.
let glow = CGGradient(colorsSpace: nil, colors: [rgb(lime, 0.30), rgb(deepGreen, 0.12), rgb(deepGreen, 0)] as CFArray, locations: [0, 0.45, 1])!
ctx.drawRadialGradient(glow, startCenter: CGPoint(x: 512, y: 470), startRadius: 0, endCenter: CGPoint(x: 512, y: 470), endRadius: 430, options: [])

// Keyboard placement: 600x231 canvas scaled into the tile.
let kbScale: CGFloat = 1.06
let kbW = 600 * kbScale + 52, kbH = 231 * kbScale + 50
let kbOrigin = CGPoint(x: 512 - kbW / 2, y: 470 - kbH / 2)
let body = CGRect(origin: kbOrigin, size: CGSize(width: kbW, height: kbH))

// Case with a lime rim light.
ctx.saveGState()
ctx.setShadow(offset: CGSize(width: 0, height: 18), blur: 40, color: rgb(0x000000, 0.7))
ctx.addPath(CGPath(roundedRect: body, cornerWidth: 30, cornerHeight: 30, transform: nil))
ctx.setFillColor(rgb(0x161714)); ctx.fillPath()
ctx.restoreGState()
ctx.addPath(CGPath(roundedRect: body.insetBy(dx: 1.5, dy: 1.5), cornerWidth: 29, cornerHeight: 29, transform: nil))
ctx.setStrokeColor(rgb(lime, 0.35)); ctx.setLineWidth(3); ctx.strokePath()

// Keys: a diagonal lime wave sweeping across dark keycaps.
let minX: CGFloat = 30, minY: CGFloat = 30
for k in keys {
    let r = CGRect(x: kbOrigin.x + 26 + (k.r.minX - minX) * kbScale, y: kbOrigin.y + 25 + (k.r.minY - minY) * kbScale,
                   width: k.r.width * kbScale, height: k.r.height * kbScale).insetBy(dx: -4.5 * kbScale, dy: -3.5 * kbScale)
    let tx = (k.r.midX - minX) / 600, ty = (k.r.midY - minY) / 231
    let wave = max(0, cos((tx * 1.15 - ty * 0.45 - 0.42) * .pi * 1.6))
    let lit = pow(wave, 2.2)
    let face = mix(0x2A2B27, lime, lit)
    ctx.saveGState()
    if lit > 0.35 { ctx.setShadow(offset: .zero, blur: 22 * lit, color: rgb(lime, 0.75 * lit)) }
    ctx.addPath(CGPath(roundedRect: r, cornerWidth: 7, cornerHeight: 7, transform: nil))
    ctx.setFillColor(face); ctx.fillPath()
    ctx.restoreGState()
    // Keycap top highlight.
    let top = CGRect(x: r.minX + 5, y: r.minY + 4, width: r.width - 10, height: r.height * 0.62)
    ctx.addPath(CGPath(roundedRect: top, cornerWidth: 6, cornerHeight: 6, transform: nil))
    ctx.setFillColor(rgb(0xFFFFFF, 0.035 + 0.12 * lit)); ctx.fillPath()
}

// Knob, top right: lime ring.
let knobC = CGPoint(x: kbOrigin.x + 26 + (606 - minX) * kbScale, y: kbOrigin.y + 25 + (43 - minY) * kbScale)
ctx.saveGState()
ctx.setShadow(offset: .zero, blur: 18, color: rgb(lime, 0.8))
ctx.addEllipse(in: CGRect(x: knobC.x - 17, y: knobC.y - 17, width: 34, height: 34))
ctx.setFillColor(rgb(0x1C1D19)); ctx.fillPath()
ctx.restoreGState()
ctx.addEllipse(in: CGRect(x: knobC.x - 17, y: knobC.y - 17, width: 34, height: 34))
ctx.setStrokeColor(rgb(lime)); ctx.setLineWidth(4); ctx.strokePath()

// Wordmark.
ctx.restoreGState()
ctx.saveGState()
ctx.addPath(tilePath); ctx.clip()
let font = NSFont.systemFont(ofSize: 150, weight: .black)
let rounded = font.fontDescriptor.withDesign(.rounded).flatMap { NSFont(descriptor: $0, size: 150) } ?? font
let text = NSAttributedString(string: "F75", attributes: [
    .font: rounded,
    .foregroundColor: NSColor(cgColor: rgb(lime))!,
    .kern: -4,
])
let line = CTLineCreateWithAttributedString(text)
let bounds = CTLineGetImageBounds(line, ctx)
ctx.textMatrix = CGAffineTransform(scaleX: 1, y: -1)
ctx.setShadow(offset: .zero, blur: 30, color: rgb(lime, 0.45))
ctx.textPosition = CGPoint(x: 512 - bounds.width / 2 - bounds.minX, y: 800)
CTLineDraw(line, ctx)
ctx.restoreGState()

let image = ctx.makeImage()!
let rep = NSBitmapImageRep(cgImage: image)
try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: output))
print("ok", keys.count, "teclas")
