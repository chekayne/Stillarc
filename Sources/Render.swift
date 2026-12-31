import AppKit
import CoreImage
import CoreText
import MosaikkCore

enum StudioError: LocalizedError {
  case problem(String)
  var errorDescription: String? {
    if case .problem(let s) = self { return s }
    return nil
  }
}
final class Cube: NSObject {
  static let cache = NSCache<NSString, Cube>()
  let size: Int, data: Data
  init(_ path: String) throws {
    let url = URL(fileURLWithPath: path)
    guard let n = try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize, n <= 60_000_000 else {
      throw StudioError.problem("请重新选择 60 MB 以内的 LUT 文件。")
    }
    let cube = try CubeFileParser.parse(from: url)
    guard cube.size <= 128, cube.domainMin == .zero, cube.domainMax == SIMD3<Float>(repeating: 1),
      cube.data.allSatisfy({ $0.isFinite })
    else { throw StudioError.problem("支持 2–128 阶、范围 0–1 的 3D LUT。") }
    size = cube.size
    var rgba = [Float]()
    rgba.reserveCapacity(size * size * size * 4)
    for i in stride(from: 0, to: cube.data.count, by: 3) {
      rgba.append(cube.data[i])
      rgba.append(cube.data[i + 1])
      rgba.append(cube.data[i + 2])
      rgba.append(1)
    }
    data = rgba.withUnsafeBytes { Data($0) }
  }
  static func versionedPath(_ path: String) -> String {
    let date = try? URL(fileURLWithPath: path).resourceValues(
      forKeys: [.contentModificationDateKey]).contentModificationDate
    return (date.map { String($0.timeIntervalSinceReferenceDate.bitPattern) } ?? "missing") + ":"
      + path
  }
  static func load(_ path: String) throws -> Cube {
    let key = versionedPath(path) as NSString
    if let c = cache.object(forKey: key) { return c }
    let c = try Cube(path)
    cache.totalCostLimit = 90_000_000
    cache.setObject(c, forKey: key, cost: c.data.count)
    return c
  }
}
enum Render {
  static let space = CGColorSpace(name: CGColorSpace.sRGB)!
  static let ci = CIContext(options: [.workingColorSpace: space, .cacheIntermediates: false])
  static let leak: CIImage = {
    let n = 240
    var bytes = [UInt8]()
    for y in 0..<n {
      for x in 0..<n {
        let v = Slit.irradiance(
          depth: Float(x) * 36 / Float(n), lateral: (Float(y) / Float(n) - 0.3) * 24,
          halfOpening: 7, distance: 5)
        bytes += [
          UInt8(min(255, v * 394)), UInt8(min(255, v * v * 176)), UInt8(min(255, v * v * 57)), 255,
        ]
      }
    }
    return CIImage(
      bitmapData: Data(bytes), bytesPerRow: n * 4, size: CGSize(width: n, height: n),
      format: .RGBA8, colorSpace: space)
  }()
  static let gradeCache: NSCache<NSString, CGImage> = {
    let cache = NSCache<NSString, CGImage>()
    cache.totalCostLimit = 160_000_000
    return cache
  }()

  private struct GradeKey: Encodable {
    let photo: UUID
    let width, height: Int
    let look: Look
    let stock, lut: String?
    let controls: [Double]
    let inverted, monochrome: Bool
    let finishing: Finishing?
  }

  static func previewGrade(_ input: CGImage, photo: Photo, style s: Style) throws -> CGImage {
    let inverted = s.roll?.invert == true
    let signature = GradeKey(
      photo: photo.id, width: input.width, height: input.height, look: s.look,
      stock: s.stock, lut: s.lut.map(Cube.versionedPath),
      controls: [
        s.strength, s.brightness, s.contrast, s.saturation, s.warmth, s.vignette,
        s.grain, s.leak,
      ],
      inverted: inverted, monochrome: inverted && Stock.find(s.roll?.stockID(s))?.family == "黑白",
      finishing: s.adjustment)
    let encoder = JSONEncoder()
    encoder.outputFormatting = .sortedKeys
    let key = try encoder.encode(signature).base64EncodedString() as NSString
    if let hit = gradeCache.object(forKey: key) { return hit }
    let image = try adjust(input, s)
    gradeCache.setObject(image, forKey: key, cost: image.bytesPerRow * image.height)
    return image
  }

  static func adjust(_ image: CGImage, _ s: Style) throws -> CGImage {
    var l = MosaikkCore.Look()
    switch s.look {
    case .natural: break
    case .summer: l.filter = .vivid
    case .warm: l.filter = .golden
    case .tea: l.filter = .matte
    case .faded: l.filter = .fade
    case .rose: l.filter = .instant
    case .cobalt: l.filter = .cool
    case .night: l.filter = .dusk
    case .mono: l.filter = .silver
    case .noir: l.filter = .noir
    case .sepia: l.filter = .sepia
    case .soft: l.filter = .film
    }
    l.intensity = s.strength / 100
    l.exposure = s.brightness / 100
    l.contrast = s.contrast / 100
    l.saturation = s.saturation / 100
    l.warmth = s.warmth / 100
    l.vignette = s.vignette / 100
    if let finish = s.adjustment {
      l.highlights = finish.highlights / 100
      l.shadows = finish.shadows / 100
      l.sharpness = finish.sharp / 100
      l.blur = finish.blur / 100
      l.tint = finish.tint / 100
      l.hue = finish.hue / 100
      l.brightness = finish.luminosity / 100
    }
    let base = LookRenderer.apply(l, to: image)
    if s.stock == nil && s.lut == nil && s.grain == 0 && s.leak == 0 && s.roll?.invert != true
      && s.adjustment?.effect == nil
    {
      return base
    }
    var out = CIImage(cgImage: base)
    let e = out.extent
    if let stock = Stock.find(s.stock) {
      let intensity = stock.family == "黑白" ? min(1, l.intensity / 0.85) : l.intensity
      out = out.applyingFilter(
        "CIColorCube", parameters: ["inputCubeDimension": 17, "inputCubeData": try stock.data()]
      ).applyingFilter(
        "CIDissolveTransition",
        parameters: [kCIInputTargetImageKey: out, "inputTime": 1 - intensity])
    }
    if let path = s.lut {
      let c = try Cube.load(path)
      out = out.applyingFilter(
        "CIColorCube", parameters: ["inputCubeDimension": c.size, "inputCubeData": c.data]
      ).applyingFilter(
        "CIDissolveTransition",
        parameters: [kCIInputTargetImageKey: out, "inputTime": 1 - l.intensity])
    }
    if let effect = s.adjustment?.effect {
      out = effect.apply(out, strength: (s.adjustment?.mix ?? 100) / 100)
    }
    if s.roll?.invert == true {
      out = out.applyingFilter("CIColorInvert")
      if Stock.find(s.roll?.stockID(s))?.family != "黑白" {
        out = out.applyingFilter(
          "CIColorMatrix",
          parameters: [
            "inputRVector": CIVector(x: 0.84, y: 0, z: 0, w: 0),
            "inputGVector": CIVector(x: 0, y: 0.57, z: 0, w: 0),
            "inputBVector": CIVector(x: 0, y: 0, z: 0.43, w: 0),
            "inputBiasVector": CIVector(x: 0.14, y: 0.055, z: 0.035, w: 0),
          ])
      }
    }
    if s.leak > 0 {
      let mask = leak.transformed(by: CGAffineTransform(scaleX: e.width / 240, y: e.height / 240))
      out = mask.applyingFilter("CIScreenBlendMode", parameters: [kCIInputBackgroundImageKey: out])
        .applyingFilter(
          "CIDissolveTransition",
          parameters: [kCIInputTargetImageKey: out, "inputTime": 1 - s.leak / 100])
    }
    if s.grain > 0, let noise = CIFilter(name: "CIRandomGenerator")?.outputImage {
      let a = s.grain / 450
      let v = CIVector(x: a, y: 0, z: 0, w: 0)
      let scale = max(1, max(e.width, e.height) / 1900)
      let grain = noise.transformed(by: CGAffineTransform(scaleX: scale, y: scale)).applyingFilter(
        "CIColorMatrix",
        parameters: [
          "inputRVector": v, "inputGVector": v, "inputBVector": v,
          "inputAVector": CIVector(x: 0, y: 0, z: 0, w: 0),
          "inputBiasVector": CIVector(x: 0.5 - a / 2, y: 0.5 - a / 2, z: 0.5 - a / 2, w: 1),
        ])
      // Neutral gray has no effect under overlay. Preserve the photo's original alpha.
      let textured = grain.cropped(to: e).applyingFilter(
        "CIOverlayBlendMode", parameters: [kCIInputBackgroundImageKey: out])
      out = textured.applyingFilter(
        "CISourceAtopCompositing", parameters: [kCIInputBackgroundImageKey: out])
    }
    guard let result = ci.createCGImage(out, from: e, format: .RGBA8, colorSpace: space) else {
      throw StudioError.problem("无法完成图像处理。")
    }
    return result
  }
  static func paint(_ photos: [Photo], _ s: Style, _ edge: Int, preview: Bool = false, board: Board? = nil) throws
    -> CGImage
  {
    guard let first = photos.first else { throw StudioError.problem("请先导入照片。") }
    let b = board ?? Board.make(photos, s, edge)
    let u = b.unit
    let size = b.size
    let f = s.frame
    guard size.width * size.height <= 83_000_000,
      let ctx = CGContext(
        data: nil, width: Int(size.width), height: Int(size.height), bitsPerComponent: 8,
        bytesPerRow: 0, space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
    else { throw StudioError.problem("画布过大，请降低导出尺寸。") }
    let full = CGRect(origin: .zero, size: size)
    func flip(_ r: CGRect) -> CGRect {
      CGRect(x: r.minX, y: size.height - r.maxY, width: r.width, height: r.height)
    }
    func fill(_ r: CGRect, _ color: String, _ radius: Double = 0) {
      ctx.setFillColor(NSColor(hex: color).cgColor)
      ctx.addPath(
        CGPath(roundedRect: flip(r), cornerWidth: radius, cornerHeight: radius, transform: nil))
      ctx.fillPath()
    }
    var paper = s.paper
    if s.autoPaper {
      let c = ColorExtractor.extractDominantColor(from: first.thumb).rgbComponents
      paper = NSColor(srgbRed: c.r, green: c.g, blue: c.b, alpha: 1).rgbHex
    }
    fill(full, paper)
    if s.gradient,
      let gradient = CGGradient(
        colorsSpace: space,
        colors: [NSColor(hex: paper).cgColor, NSColor(hex: "111016").cgColor] as CFArray,
        locations: [0, 1])
    {
      let center = CGPoint(x: full.midX, y: full.midY)
      ctx.drawRadialGradient(
        gradient, startCenter: center, startRadius: 0, endCenter: center,
        endRadius: max(full.width, full.height) * 0.60, options: .drawsAfterEndLocation)
    }
    if f == .mat {
      for (i, color) in ["3A261A", "77543A", "AC845E", "68452E", "3F2F23", s.paper].enumerated() {
        let d = Double(i) * 0.005 * u
        fill(full.insetBy(dx: d, dy: d), color)
      }
    }
    if let roll = s.roll { for t in b.tiles { t.draw(ctx, size.height, s, roll, front: false) } }
    ctx.interpolationQuality = preview ? .medium : .high
    let free =
      s.cinema?.stacked != true && s.layout == .free && photos.count > 1
      && (s.roll?.strip ?? .one) == .one
    for (i, p) in photos.enumerated() {
      try autoreleasepool {
        guard i < b.cells.count else { return }
        let cell = b.cells[i]
        let r = flip(cell)
        let pos = p.pos
        let need = min(
          14500,
          Int(
            ceil(max(max(r.width, r.height * p.ratio), max(r.height, r.width / p.ratio)) * pos.zoom)
          ))
        guard
          let input = p.image(
            preview ? min(edge, max(need, 240)) : max(need, 512), preview: preview)
        else {
          throw StudioError.problem("无法读取原片「\(p.name)」，请确认文件仍在原位。")
        }
        let image = try preview ? previewGrade(input, photo: p, style: s) : adjust(input, s)
        if i == 0 && f == .glass {
          let blurred = LookRenderer.background(image, blur: 0.75, dim: 0.28)
          let z = max(size.width / Double(image.width), size.height / Double(image.height))
          let w = Double(image.width) * z
          let h = Double(image.height) * z
          ctx.draw(
            blurred,
            in: CGRect(x: (size.width - w) / 2, y: (size.height - h) / 2, width: w, height: h))
        }
        ctx.saveGState()
        if free {
          ctx.clip(to: flip(b.photoArea))
          ctx.translateBy(x: r.midX, y: r.midY)
          ctx.rotate(by: -pos.tilt * .pi / 180)
          ctx.translateBy(x: -r.midX, y: -r.midY)
        }
        let radius = min(min(r.width, r.height) / 2, s.radius / 100 * u)
        var transform = CGAffineTransform(a: 1, b: 0, c: 0, d: -1, tx: 0, ty: size.height)
        let shape = b.shapes.indices.contains(i) ? b.shapes[i] : FrameShape.rectangle
        let original = ShapePath.frame(shape, in: cell, cornerRadius: radius)
        let path = original.copy(using: &transform) ?? original
        if b.borders.indices.contains(i) && b.borders[i] > 0 {
          ctx.setStrokeColor(NSColor(hex: paper).cgColor)
          ctx.setLineWidth(2 * b.borders[i])
          ctx.addPath(path)
          ctx.strokePath()
        }
        if f == .float || f == .glass || free {
          ctx.saveGState()
          ctx.setShadow(
            offset: CGSize(width: 0, height: -u * 0.012), blur: u * 0.03,
            color: NSColor.black.withAlphaComponent(0.34).cgColor)
          ctx.setFillColor(NSColor.white.cgColor)
          ctx.addPath(path)
          ctx.fillPath()
          ctx.restoreGState()
        }
        if f == .line {
          let d = u * 0.009
          ctx.setLineWidth(u * 0.0014)
          ctx.setStrokeColor(NSColor(hex: "84755E").cgColor)
          ctx.addPath(
            CGPath(
              roundedRect: r.insetBy(dx: -d, dy: -d), cornerWidth: radius, cornerHeight: radius,
              transform: nil))
          ctx.strokePath()
        }
        ctx.addPath(path)
        ctx.clip()
        let w =
          (s.roll?.fit == true || s.cinema?.fit == true
            ? min(r.width, r.height * p.ratio) : max(r.width, r.height * p.ratio)) * pos.zoom
        let h = w / p.ratio
        ctx.translateBy(
          x: r.midX + pos.x * max(0, w - r.width) / 2, y: r.midY - pos.y * max(0, h - r.height) / 2)
        if pos.flip { ctx.scaleBy(x: -1, y: 1) }
        ctx.rotate(by: -Double(pos.rotation) * Double.pi / 2)
        let (dw, dh) = pos.rotation % 2 == 0 ? (w, h) : (h, w)
        ctx.draw(image, in: CGRect(x: -dw / 2, y: -dh / 2, width: dw, height: dh))
        ctx.restoreGState()
      }
    }
    if let roll = s.roll {
      for tile in b.tiles { tile.draw(ctx, size.height, s, roll, front: true) }
    }
    if let overlay = s.overlay {
      let url = URL(fileURLWithPath: overlay)
      guard let source = CGImageSourceCreateWithURL(url as CFURL, nil),
        let image = Photo.decode(source, edge)
      else { throw StudioError.problem("请恢复或移除丢失的 PNG 相框。") }
      ctx.saveGState()
      ctx.setAlpha(s.overlayOpacity / 100)
      ctx.draw(image, in: full)
      ctx.restoreGState()
    }
    if let st = s.stamp, let sticker = Stickers.sticker(st.id) {
      let box = b.photoArea
      let d = min(box.width, box.height) * st.size / 100
      let w = min(d, d * sticker.aspect)
      let h = w / sticker.aspect
      let rect = CGRect(
        x: box.minX + (box.width - w) * st.x / 100, y: box.minY + (box.height - h) * st.y / 100,
        width: w, height: h)
      ctx.saveGState()
      ctx.translateBy(x: 0, y: size.height)
      ctx.scaleBy(x: 1, y: -1)
      ctx.addPath(sticker.path(in: rect))
      ctx.setFillColor(NSColor(hex: st.color).cgColor)
      ctx.fillPath()
      ctx.restoreGState()
    }
    func label(
      _ str: String, _ x: Double, _ y: Double, _ maxW: Double, _ pts: Double, _ color: String,
      _ font: String = "HelveticaNeue-Medium", align: Double = 0, alpha: Double = 1
    ) {
      guard !str.isEmpty, maxW > 0 else { return }
      let face = CTFontCreateWithName(font as CFString, pts, nil)
      let ink = NSColor(hex: color).withAlphaComponent(alpha).cgColor
      let line = CTLineCreateWithAttributedString(
        NSAttributedString(
          string: String(str.prefix(160)), attributes: [.font: face, .foregroundColor: ink]))
      let width = CTLineGetTypographicBounds(line, nil, nil, nil)
      let z = min(1, maxW / max(width, 0.1))
      ctx.saveGState()
      ctx.textMatrix = .identity
      ctx.translateBy(x: x - width * z * align, y: size.height - y - pts * z * 0.34)
      ctx.scaleBy(x: z, y: z)
      ctx.textPosition = .zero
      CTLineDraw(line, ctx)
      ctx.restoreGState()
    }
    let a = b.photoArea
    let col = NSColor(hex: paper)
    let ink =
      (f == .glass || s.gradient
        || col.redComponent * 0.30 + col.greenComponent * 0.59 + col.blueComponent * 0.11 < 0.52)
      ? "FDFCF6" : "212223"
    let type =
      s.face == .book
      ? "Baskerville"
      : s.face == .mono ? "Menlo" : s.face == .script ? "SnellRoundhand" : "HelveticaNeue-Bold"
    let filmInk = ink == "212223" ? "683E21" : "FFAD51"
    if f == .negative {
      let n = max(4, Int(size.width / (u * 0.075)))
      let step = size.width / Double(n)
      for i in 0..<n {
        let x = (Double(i) + 0.5) * step - u * 0.016
        for y in [0.014 * u, size.height - 0.046 * u] {
          fill(CGRect(x: x, y: y, width: u * 0.032, height: u * 0.032), "EFE9D8", 0.005 * u)
        }
      }
    }
    if (f == .negative || f == .medium)
      && !(f == .negative && photos.count > 1 && s.layout == .wide)
    {
      let y = (a.minY + (f == .negative ? 0.046 * u : 0)) / 2
      label(
        Stock.find(s.stock)?.name.uppercased()
          ?? (f == .negative ? "FRAME   135   •   400" : "FRAME   120   •   100"),
        a.minX + 0.012 * u, y,
        a.width * 0.58, u * 0.019, filmInk, "Menlo-Bold")
      label(
        "▶   0\(1+(first.demo ?? 0))", a.maxX - 0.012 * u, y, a.width * 0.34, u * 0.019, filmInk,
        "Menlo-Bold", align: 1)
    }
    if f == .negative && photos.count > 1 && s.layout == .wide {
      for (i, rect) in b.cells.enumerated() {
        let y = (a.minY + 0.046 * u) / 2
        label(
          (Stock.find(s.stock)?.name.uppercased() ?? "FRAME 135") + "    "
            + String(format: "%02d  ▸", i + 1), rect.midX, y, rect.width * 0.9, u * 0.019, filmInk,
          "Menlo-Bold", align: 0.5)
      }
    }
    if let movie = s.cinema {
      if movie.stacked && photos.count > 1 {
        for (i, photo) in photos.enumerated() {
          var scene = b
          scene.photoArea = b.cells[i]
          movie.draw(ctx, scene, photo, s)
        }
      } else {
        movie.draw(ctx, b, first, s)
      }
    }
    if s.cinema == nil && s.caption != .off && s.badge == nil && s.roll == nil {
      let demo = first.demo != nil
      var title = s.title
      var detail = s.detail
      if title.isEmpty && s.caption != .custom {
        title =
          photos.count > 1
          ? "Photo Series"
          : demo
            ? ["Coastal Drive", "Citrus Season", "By the Sea"][first.demo!]
            : first.camera.isEmpty ? first.name : first.camera
        if s.caption == .file { title = first.name }
        if s.caption == .date { title = first.date }
      }
      if detail.isEmpty && s.caption == .auto {
        detail =
          photos.count > 1
          ? "\(photos.count)  /  FRAMES"
          : demo
            ? "SUMMER    /    0\(1+(first.demo ?? 0))"
            : first.details.isEmpty ? first.date : first.details
      }
      title = first.metadata.resolve(title, first, s)
      detail = first.metadata.resolve(detail, first, s)
      let x = max(a.minX, u * 0.034)
      let pad = size.width - 2 * x
      let y = (a.maxY + size.height - (f == .negative ? 0.046 * u : 0)) / 2
      let point =
        u * (f == .medium || f == .negative ? 0.018 : f == .polaroid ? 0.046 : 0.033) * s.typeSize
        / 100
      let color = f == .medium || f == .negative ? filmInk : ink
      if s.centered {
        label(
          [title, detail].filter { !$0.isEmpty }.joined(separator: "   ·   "), size.width / 2, y,
          pad, point, color, type, align: 0.5)
      } else if f == .polaroid {
        label(
          title, size.width / 2, y - (detail.isEmpty ? 0 : u * 0.019), pad, point, color,
          s.face == .modern ? "Baskerville-Italic" : type, align: 0.5)
        label(detail, size.width / 2, y + u * 0.04, pad, u * 0.017, color, "Menlo", align: 0.5)
      } else {
        label(
          title, x, y, pad * (detail.isEmpty ? 1 : 0.45), point, color,
          f == .negative || f == .medium ? "Menlo-Bold" : type)
        label(
          detail, size.width - x, y, pad * (title.isEmpty ? 1 : 0.51), min(point * 0.74, u * 0.022),
          color, "Menlo", align: 1)
      }
    }
    label(
      first.metadata.resolve(s.watermark, first, s), a.maxX - u * 0.026, a.maxY - u * 0.044,
      a.width * 0.7, u * 0.032, "FFFFFF", type,
      align: 1, alpha: s.opacity / 100)
    if let badge = s.badge { try badge.draw(ctx, b, photos, s) }
    guard let output = ctx.makeImage() else { throw StudioError.problem("生成图片失败。") }
    return output
  }
}
