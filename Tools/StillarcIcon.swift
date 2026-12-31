import AppKit
import ImageIO

// Vector master, in a 1024-point square. Draw at each destination resolution.
func icon(_ pixels: Int, _ file: String) throws {
  let ctx = CGContext(
    data: nil, width: pixels, height: pixels, bitsPerComponent: 8, bytesPerRow: 0,
    space: CGColorSpace(name: CGColorSpace.sRGB)!,
    bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
  let k = CGFloat(pixels) / 1024
  ctx.translateBy(x: 0, y: CGFloat(pixels))
  ctx.scaleBy(x: k, y: -k)
  ctx.setFillColor(CGColor(srgbRed: 0.967, green: 0.94, blue: 0.888, alpha: 1))
  var tile = CGMutablePath()
  tile.move(to: CGPoint(x: 512, y: 100))
  for _ in 0..<4 {
    tile.addLine(to: CGPoint(x: 679, y: 100))
    tile.addCurve(
      to: CGPoint(x: 924, y: 345), control1: CGPoint(x: 857, y: 100),
      control2: CGPoint(x: 924, y: 167))
    tile.addLine(to: CGPoint(x: 924, y: 512))
    var t = CGAffineTransform(a: 0, b: -1, c: 1, d: 0, tx: 0, ty: 1024)
    let rotated = tile.copy(using: &t)!
    tile = CGMutablePath()
    tile.addPath(rotated)
  }
  tile.closeSubpath()
  ctx.addPath(tile)
  ctx.fillPath()
  ctx.setFillColor(CGColor(srgbRed: 0.051, green: 0.05, blue: 0.047, alpha: 1))
  let gap: CGFloat = pixels <= 32 ? 13 : 0
  ctx.move(to: CGPoint(x: 201, y: 228))
  ctx.addLine(to: CGPoint(x: 305, y: 228))
  ctx.addCurve(
    to: CGPoint(x: 628, y: 570 - gap), control1: CGPoint(x: 489, y: 228),
    control2: CGPoint(x: 628, y: 375))
  ctx.addCurve(
    to: CGPoint(x: 260, y: 455 - gap), control1: CGPoint(x: 476, y: 516 - gap),
    control2: CGPoint(x: 346, y: 455 - gap))
  ctx.addLine(to: CGPoint(x: 201, y: 455 - gap))
  ctx.closePath()
  ctx.fillPath()
  ctx.move(to: CGPoint(x: 318, y: 487 + gap))
  ctx.addCurve(
    to: CGPoint(x: 699, y: 600 + gap), control1: CGPoint(x: 472, y: 540 + gap),
    control2: CGPoint(x: 594, y: 600 + gap))
  ctx.addLine(to: CGPoint(x: 823, y: 600 + gap))
  ctx.addLine(to: CGPoint(x: 823, y: 797))
  ctx.addLine(to: CGPoint(x: 635, y: 797))
  ctx.addCurve(
    to: CGPoint(x: 318, y: 487 + gap), control1: CGPoint(x: 456, y: 797),
    control2: CGPoint(x: 318, y: 668))
  ctx.fillPath()
  ctx.setFillColor(CGColor(srgbRed: 0.928, green: 0.231, blue: 0.066, alpha: 1))
  ctx.fillEllipse(in: CGRect(x: 623, y: 224, width: 166, height: 166))
  let out = CGImageDestinationCreateWithURL(
    URL(fileURLWithPath: file) as CFURL, "public.png" as CFString, 1, nil)!
  CGImageDestinationAddImage(out, ctx.makeImage()!, nil)
  precondition(CGImageDestinationFinalize(out))
}
for n in [16, 32, 128, 256, 512] {
  for scale in 1...2 {
    try icon(
      n * scale, CommandLine.arguments[1] + "/icon_\(n)x\(n)" + (scale == 2 ? "@2x" : "") + ".png")
  }
}
