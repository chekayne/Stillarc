import AppKit
import CoreText

struct Seed {
  var state: UInt64 = 733
  mutating func sample() -> Double {
    state = state &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
    return Double(state >> 32) / Double(UInt32.max)
  }
}
struct Ink {
  let ctx: CGContext
  func color(_ hex: String, _ alpha: Double = 1) -> CGColor {
    NSColor(hex: hex).withAlphaComponent(alpha).cgColor
  }
  func fill(_ rect: CGRect, _ hex: String, _ radius: Double = 0, _ alpha: Double = 1) {
    ctx.setFillColor(color(hex, alpha))
    ctx.addPath(
      CGPath(roundedRect: rect, cornerWidth: radius, cornerHeight: radius, transform: nil))
    ctx.fillPath()
  }
  // CoreText, baseline corrected by the typographic cap height.
  func write(
    _ text: String, _ box: CGRect, _ font: String, _ size: Double, _ hex: String, align: Double = 0,
    stretch: Bool = false, tracking: Double = 0, alpha: Double = 1
  ) {
    guard !text.isEmpty, box.width > 0, box.height > 0, size > 0 else { return }
    let face = CTFontCreateWithName(font as CFString, size, nil)
    let run = NSAttributedString(
      string: String(text.prefix(240)),
      attributes: [.font: face, .foregroundColor: color(hex, alpha), .kern: tracking])
    let line = CTLineCreateWithAttributedString(run)
    let w = max(0.00001, CTLineGetTypographicBounds(line, nil, nil, nil))
    let cap = max(0.001, CTFontGetCapHeight(face))
    let fit = min(1, box.width / w, box.height / cap)
    let sx = stretch ? box.width / w : fit
    let sy = stretch ? box.height / cap : fit
    ctx.saveGState()
    ctx.textMatrix = .identity
    ctx.textPosition = .zero
    ctx.translateBy(x: box.minX + (box.width - w * sx) * align, y: box.midY - cap * sy / 2)
    ctx.scaleBy(x: sx, y: sy)
    CTLineDraw(line, ctx)
    ctx.restoreGState()
  }
}
extension FilmTile {
  func draw(_ ctx: CGContext, _ height: Double, _ s: Style, _ roll: Roll, front: Bool) {
    ctx.saveGState()
    defer { ctx.restoreGState() }
    let w = cut.w
    let h = cut.h
    let body = CGRect(x: 0, y: 0, width: w, height: h)
    let g = roll.gauge
    ctx.translateBy(x: rect.minX, y: height - rect.maxY)
    ctx.scaleBy(x: rect.width / cut.width, y: rect.height / cut.height)
    if cut.turned {
      ctx.translateBy(x: 0, y: w)
      ctx.rotate(by: -Double.pi / 2)
    }
    ctx.clip(to: body)
    let pen = Ink(ctx: ctx)
    let gate = cut.gate
    let base = roll.base
    let c = roll.ink
    let id = roll.stockID(s)
    if !front {
      pen.fill(body, base)
      if let gradient = CGGradient(
        colorsSpace: Render.space,
        colors: [pen.color("FFFFFF", 0.065), pen.color(base, 0.0), pen.color("000000", 0.12)]
          as CFArray, locations: [0, 0.43, 1])
      {
        ctx.drawLinearGradient(
          gradient, start: CGPoint(x: 0, y: h), end: CGPoint(x: w, y: 0), options: [])
      }
      if g == .mount || g == .carrier {
        let d = g == .mount ? 0.72 : 0.28
        pen.fill(gate.insetBy(dx: -d, dy: -d), "050505", 0.35, 0.75)
        if g == .mount {
          pen.fill(CGRect(x: 2, y: h - 3, width: w - 4, height: 0.12), c, 0, 0.32)
          for j in 0..<4 {
            let x = (j % 2 == 0 ? 2 : w - 2)
            let y = (j < 2 ? 2 : h - 2)
            pen.fill(CGRect(x: x - 0.4, y: y - 0.4, width: 0.8, height: 0.8), c, 0.4, 0.25)
          }
        }
      }
      return
    }
    if g == .sheet {
      for i in 0...2 {
        let x = 10.0 + Double(i) * 4.2
        pen.fill(CGRect(x: x, y: h - 1.65, width: 3, height: 3.3), roll.light, 1.5)
      }
    }
    if let record = EdgeRecord.get(id, g), g != .half {
      let vertical = g.code == "120" || g.isCine
      ctx.saveGState()
      if vertical {
        ctx.translateBy(x: w, y: 0)
        ctx.rotate(by: Double.pi / 2)
      }
      let length = vertical ? h : w
      let frames = max(1, Int(ceil(length / 38)))
      let printing = record.run(
        from: number, frames: g.code == "120" ? 1 : frames, pitchMM: g.code == "120" ? length : 38)
      if roll.barcode && g.code == "35mm" && roll.name.isEmpty {
        ctx.setFillColor(pen.color(c))
        for bar in record.barcodeRun(from: number, frames: frames, pitchMM: 38) {
          ctx.fill(
            CGRect(x: bar.xMM, y: bar.yMM * 0.85, width: bar.widthMM, height: bar.heightMM * 0.85))
        }
      }
      if roll.text && roll.name.isEmpty {
        for mark in printing.marks {
          let box = CGRect(x: mark.xMM, y: mark.yMM, width: mark.widthMM, height: mark.heightMM)
          let font: String
          switch mark.face {
          case .bold: font = "HelveticaNeue-Bold"
          case .typewriter: font = "Courier-Bold"
          case .futura, .geometric: font = "Futura-Medium"
          case .light: font = "HelveticaNeue-Light"
          default: font = "HelveticaNeue-Medium"
          }
          if let dots = mark.dots, dots.count >= 2 {
            let d = FilmEdgePrinting.dotRadiusMM(heightMM: mark.heightMM)
            ctx.setFillColor(pen.color(c))
            for i in stride(from: 0, to: dots.count - 1, by: 2) {
              ctx.fillEllipse(
                in: CGRect(x: dots[i] - d, y: dots[i + 1] - d, width: d * 2, height: d * 2))
            }
          } else {
            pen.write(
              mark.text, box, font, 2, c, stretch: true, tracking: mark.spaced == true ? 0.55 : 0)
          }
        }
      }
      ctx.restoreGState()
    }
    let title = roll.name.isEmpty ? Stock.find(id)?.name.uppercased() ?? "STILLARC" : roll.name
    if roll.text && (EdgeRecord.get(id, g) == nil || !roll.name.isEmpty || g == .half) {
      let num = String(format: "%02d", number)
      if g.paper {
        let pts = min(gate.minY * 0.45, w * 0.058)
        let caption =
          roll.name.isEmpty ? (s.title.isEmpty ? (g == .mount ? title : "") : s.title) : roll.name
        pen.write(
          caption, CGRect(x: w * 0.08, y: 0, width: w * 0.84, height: gate.minY),
          g == .mount ? "Menlo-Bold" : "Baskerville-Italic", pts, c, align: 0.5)
        if g == .mount {
          pen.write(
            "SLIDE   /   " + num, CGRect(x: 3, y: h - 10, width: w - 6, height: 7), "Menlo-Bold",
            1.8, c, align: 0.5)
        }
      } else if g.isCine || g.code == "120" {
        ctx.saveGState()
        ctx.translateBy(x: w, y: 0)
        ctx.rotate(by: Double.pi / 2)
        let thickness = g.isCine ? (cut.source?.perforation?.dimensions.edge ?? 1) * 0.78 : 1.65
        pen.write(
          title + "   " + num,
          CGRect(x: h * 0.05, y: w - thickness * 1.15, width: h * 0.9, height: thickness),
          "Menlo-Bold", thickness, c, align: 0.5)
        ctx.restoreGState()
      } else {
        let d = g == .sheet ? 1.8 : 1.05
        pen.write(
          title, CGRect(x: w * 0.07, y: h - d - 0.42, width: 0.68 * w, height: d), "Menlo-Bold",
          d * 1.18, c)
        pen.write(
          "▶ " + num, CGRect(x: w * 0.76, y: h - d - 0.42, width: w * 0.18, height: d),
          "Menlo-Bold", d * 1.15, c, align: 1)
        pen.write(
          num + "A", CGRect(x: w * 0.1, y: 0.28, width: w * 0.3, height: d), "Menlo-Bold", d, c)
      }
    }
    if let source = cut.source, let kind = source.perforation, roll.holes {
      let d = kind.dimensions
      let n = max(1, Int(((source.horizontalTransport ? w : h) / source.pitchMM).rounded()))
      for i in 0..<n {
        let v = (Double(i) + 0.5) * source.pitchMM
        for side in 0..<source.rows {
          let offset = side == 0 ? d.edge : (source.horizontalTransport ? h : w) - d.edge - d.width
          let r =
            source.horizontalTransport
            ? CGRect(x: v - d.height / 2, y: offset, width: d.height, height: d.width)
            : CGRect(x: offset, y: v - d.height / 2, width: d.width, height: d.height)
          let rad = kind == .bellHowell ? 0.62 : d.radius
          pen.fill(r.insetBy(dx: -0.035, dy: -0.035), "000000", rad, 0.75)
          pen.fill(r, roll.light, rad)
        }
      }
    }
    if roll.wear > 0 {
      var rng = Seed(state: UInt64(225 + number))
      let amp = min(gate.width, gate.height) * roll.wear / 6500
      ctx.setFillColor(pen.color(base))
      for j in 0..<4 {
        let path = CGMutablePath()
        func point(_ t: Double, _ d: Double) -> CGPoint {
          switch j {
          case 0: return CGPoint(x: gate.minX + t * gate.width, y: gate.minY + d)
          case 1: return CGPoint(x: gate.minX + t * gate.width, y: gate.maxY - d)
          case 2: return CGPoint(x: gate.minX + d, y: gate.minY + t * gate.height)
          default: return CGPoint(x: gate.maxX - d, y: gate.minY + t * gate.height)
          }
        }
        path.move(to: point(0, -0.01))
        var drift = 0.5
        for n in 0...850 {
          drift = drift * 0.9 + rng.sample() * 0.1
          path.addLine(to: point(Double(n) / 850, amp * (drift + rng.sample() * 0.37)))
        }
        path.addLine(to: point(1, -0.01))
        path.closeSubpath()
        ctx.addPath(path)
        ctx.fillPath()
      }
    }
    if roll.scratch + roll.dust > 0 {
      var rng = Seed(state: UInt64(number + 791))
      let d = min(w, h)
      for _ in 0..<Int(roll.dust * 13) {
        let x = w * rng.sample()
        let y = h * rng.sample()
        let r = (0.00013 + pow(rng.sample(), 6) * 0.0011) * d
        ctx.setFillColor(
          pen.color(rng.sample() > 0.23 ? "FFF6EB" : "0A0807", 0.2 + rng.sample() * 0.57))
        ctx.fillEllipse(in: CGRect(x: x, y: y, width: r * 1.4, height: r * 2.5))
      }
      for _ in 0..<Int(roll.scratch * 0.42) {
        let x = w * rng.sample()
        let y = h * rng.sample()
        let len = d * (0.05 + 0.56 * rng.sample())
        ctx.setLineWidth(d * (0.0001 + 0.00048 * rng.sample()))
        ctx.setStrokeColor(pen.color("FFF8E9", 0.06 + rng.sample() * 0.27))
        ctx.move(to: CGPoint(x: x, y: y))
        ctx.addQuadCurve(
          to: CGPoint(x: x + 0.006 * len, y: y + len),
          control: CGPoint(x: x - 0.02 * len * rng.sample(), y: y + len * 0.5))
        ctx.strokePath()
      }
    }
  }
}
