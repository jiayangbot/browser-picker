import AppKit
let out = CommandLine.arguments[1]
let N: CGFloat = 1024
let cs = CGColorSpace(name: CGColorSpace.sRGB)!
let ctx = CGContext(data: nil, width: Int(N), height: Int(N), bitsPerComponent: 8, bytesPerRow: 0, space: cs, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
func c(_ h: UInt32, _ a: CGFloat = 1) -> CGColor { CGColor(srgbRed: CGFloat(h>>16 & 255)/255, green: CGFloat(h>>8 & 255)/255, blue: CGFloat(h & 255)/255, alpha: a) }
let tile = CGRect(x: 100, y: 100, width: 824, height: 824)
let shape = CGPath(roundedRect: tile, cornerWidth: 185, cornerHeight: 185, transform: nil)
// drop shadow
ctx.saveGState(); ctx.setShadow(offset: CGSize(width: 0, height: -12), blur: 28, color: c(0x000000, 0.35))
ctx.addPath(shape); ctx.setFillColor(c(0x1B1F4B)); ctx.fillPath(); ctx.restoreGState()
// background gradient
ctx.saveGState(); ctx.addPath(shape); ctx.clip()
let bg = CGGradient(colorsSpace: cs, colors: [c(0x6A5BFF), c(0x2B2E83)] as CFArray, locations: [0, 1])!
ctx.drawLinearGradient(bg, start: CGPoint(x: 300, y: 924), end: CGPoint(x: 724, y: 100), options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
let gloss = CGGradient(colorsSpace: cs, colors: [c(0xFFFFFF, 0.18), c(0xFFFFFF, 0)] as CFArray, locations: [0, 1])!
ctx.drawLinearGradient(gloss, start: CGPoint(x: 512, y: 924), end: CGPoint(x: 512, y: 560), options: [])
ctx.restoreGState()
// branches: one stem from bottom node splitting to three targets
let origin = CGPoint(x: 512, y: 270), fork = CGPoint(x: 512, y: 470)
let targets: [(CGPoint, UInt32)] = [(CGPoint(x: 305, y: 735), 0xFF9F43), (CGPoint(x: 512, y: 770), 0x4CC9F0), (CGPoint(x: 719, y: 735), 0x52E3A4)]
ctx.setLineCap(.round); ctx.setLineJoin(.round); ctx.setLineWidth(46)
ctx.setStrokeColor(c(0xFFFFFF))
ctx.move(to: origin); ctx.addLine(to: fork); ctx.strokePath()
for (t, _) in targets {
  ctx.move(to: fork)
  ctx.addCurve(to: CGPoint(x: t.x, y: t.y - 70), control1: CGPoint(x: fork.x, y: fork.y + 120), control2: CGPoint(x: t.x, y: t.y - 190))
  ctx.strokePath()
}
// target dots with ring
for (t, col) in targets {
  ctx.setShadow(offset: CGSize(width: 0, height: -6), blur: 14, color: c(0x000000, 0.3))
  ctx.setFillColor(c(0xFFFFFF)); ctx.fillEllipse(in: CGRect(x: t.x-78, y: t.y-78, width: 156, height: 156))
  ctx.setShadow(offset: .zero, blur: 0, color: nil)
  ctx.setFillColor(c(col)); ctx.fillEllipse(in: CGRect(x: t.x-56, y: t.y-56, width: 112, height: 112))
}
// origin node (the link)
ctx.setShadow(offset: CGSize(width: 0, height: -6), blur: 14, color: c(0x000000, 0.3))
ctx.setFillColor(c(0xFFFFFF)); ctx.fillEllipse(in: CGRect(x: origin.x-62, y: origin.y-62, width: 124, height: 124))
ctx.setShadow(offset: .zero, blur: 0, color: nil)
ctx.setFillColor(c(0x2B2E83)); ctx.fillEllipse(in: CGRect(x: origin.x-28, y: origin.y-28, width: 56, height: 56))
let rep = NSBitmapImageRep(cgImage: ctx.makeImage()!)
try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: out))
