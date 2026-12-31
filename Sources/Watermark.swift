import AppKit
import CoreText

struct Metadata: Equatable {
  var make = "", camera = "", lens = "", iso = "", aperture = "", shutter = "", focal = "",
    date = "", time = "", ev = "", equiv = "", artist = "", copyright = ""
  init() {}
  init(_ ex: [String: Any], _ tiff: [String: Any], _ demo: Int?) {
    func clean(_ v: Any?) -> String {
      (v as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
    }
    func num(_ key: String) -> Double? { (ex[key] as? NSNumber)?.doubleValue }
    make = clean(tiff["Make"])
    camera = clean(tiff["Model"])
    lens = clean(ex["LensModel"])
    if let v = num("FNumber"), v > 0 { aperture = String(format: "%g", v) }
    if let v = num("FocalLength"), v > 0 {
      focal = String(format: "%.1f", v).replacingOccurrences(of: ".0", with: "")
    }
    if let v = num("FocalLenIn35mmFilm"), v > 0 { equiv = String(format: "%.0fmm", v) }
    if let v = num("ExposureTime"), v > 0 {
      shutter = v < 1 ? String(format: "1/%.0fs", 1 / v) : String(format: "%gs", v)
    }
    if let v = num("ExposureBiasValue") { ev = String(format: "%+.1f EV", v) }
    if let v = (ex["ISOSpeedRatings"] as? [NSNumber])?.first {
      iso = v.stringValue
    } else if let v = num("PhotographicSensitivity") {
      iso = String(format: "%.0f", v)
    }
    let raw = clean(ex["DateTimeOriginal"] ?? ex["DateTimeDigitized"] ?? tiff["DateTime"])
    if raw.count >= 10 { date = String(raw.prefix(10)).replacingOccurrences(of: ":", with: "-") }
    if raw.count >= 19 { time = String(raw.dropFirst(11).prefix(8)) }
    artist = clean(tiff["Artist"])
    copyright = clean(tiff["Copyright"])
    if let i = demo {
      make = ["FUJIFILM", "Nikon", "SONY"][i]
      camera = ["X100VI", "Z f", "α7 IV"][i]
      lens = ["FUJINON 23mm F2", "NIKKOR Z 40mm f/2", "FE 35mm F1.8"][i]
      focal = ["23", "40", "35"][i]
      aperture = ["5.6", "2.8", "8"][i]
      shutter = ["1/800s", "1/250s", "1/1250s"][i]
      iso = ["125", "200", "100"][i]
      date = "2025-07-0" + String(i + 1)
      time = "15:26:12"
    }
  }
  var exposure: [String] {
    [
      focal.isEmpty ? "" : focal + "mm", aperture.isEmpty ? "" : "ƒ/" + aperture, shutter,
      iso.isEmpty ? "" : "ISO " + iso,
    ].filter { !$0.isEmpty }
  }
  var brand: String {
    let name = (make.isEmpty ? camera : make).uppercased()
    for item in [
      "FUJIFILM", "CANON", "NIKON", "SONY", "LEICA", "HASSELBLAD", "PENTAX", "RICOH", "PANASONIC",
      "LUMIX", "OLYMPUS", "OM DIGITAL", "DJI", "GOPRO", "INSTA360", "SIGMA", "PHASE ONE", "APPLE",
      "HUAWEI", "HONOR", "XIAOMI", "VIVO", "OPPO", "SAMSUNG", "GOOGLE", "ONEPLUS", "KODAK",
      "CONTAX", "MAMIYA", "MINOLTA",
    ] where name.contains(item) { return item }
    return make
  }
  func resolve(_ source: String, _ photo: Photo, _ s: Style, _ signature: String = "") -> String {
    if !source.contains("{{") { return source }
    let fmt = DateFormatter()
    fmt.locale = Locale(identifier: "en_US_POSIX")
    fmt.dateFormat = "yyyy-MM-dd"
    let dateValue = fmt.date(
      from: date.replacingOccurrences(of: ".", with: "-").replacingOccurrences(of: "/", with: "-"))
    var template = source
    if dateValue == nil {
      for key in ["year", "year2", "month", "mon", "day"] {
        template = template.replacingOccurrences(of: "{{" + key + "}}", with: "")
      }
      template = template.replacingOccurrences(of: "{{date}}", with: date)
    }
    let exif = ExifData(
      dateTime: dateValue, camera: camera, lens: lens, iso: iso.isEmpty ? nil : iso,
      aperture: aperture.isEmpty ? nil : aperture, shutterSpeed: shutter,
      focalLength: focal.isEmpty ? nil : focal)
    var out = exif.resolve(template: template)
    let pairs = [
      "make": brand, "file": photo.name, "time": time, "ev": ev, "equiv": equiv, "artist": artist,
      "copyright": copyright, "author": signature,
      "film": Stock.find(s.roll?.stock ?? s.stock ?? s.roll?.gauge.suggested)?.name ?? "",
      "index": String(format: "%02d", photo.batchIndex + 1),
      "params": exposure.joined(separator: "   "),
    ]
    for (key, value) in pairs { out = out.replacingOccurrences(of: "{{" + key + "}}", with: value) }
    return out.trimmingCharacters(in: .whitespacesAndNewlines)
  }
}
enum BadgeKind: String, CaseIterable, Codable {
  case classic = "经典白底"
  case night = "曜石黑"
  case red = "红标旁轴"
  case yellow = "黄标单反"
  case blue = "蓝标光学"
  case digital = "无反简约"
  case split = "左右分栏"
  case museum = "美术馆"
  case magazine = "杂志刊头"
  case mono = "打字机"
  case center = "居中双行"
  case minimal = "极简参数"
  case film = "胶卷档案"
  case folio = "作品编号"
  case location = "旅行手札"
  case author = "署名落款"
  case top = "顶栏"
  case glass = "磨砂浮签"
  case overlay = "画内双行"
  case outline = "描边标签"
  case stamp = "数码日期"
  case signature = "手写签名"
  case logo = "纯 Logo"
  case repeatMark = "平铺版权"
  case leftBar = "左侧竖栏"
  case rightBar = "右侧竖栏"
  case gold = "鎏金细线"
  case palette = "照片取色"
  case brandCenter = "居中标志"
  case corner = "四角信息"
  case headline = "顶部标志"
  case captionInner = "参数角标"
  var vertical: Bool { self == .leftBar || self == .rightBar }
  var automatic: Bool {
    [
      .classic, .night, .digital, .split, .logo, .gold, .brandCenter, .leftBar, .rightBar,
      .headline, .palette,
    ].contains(self)
  }
  var movable: Bool { inside && self != .repeatMark && self != .corner }
  var inside: Bool {
    [
      .corner, .headline, .captionInner, .glass, .overlay, .outline, .stamp, .signature, .logo,
      .repeatMark,
    ].contains(self)
  }
  var group: String {
    inside
      ? "画面内"
      : [.classic, .night, .red, .yellow, .blue, .digital, .split, .gold, .brandCenter, .palette]
        .contains(self) ? "相机铭牌" : "摄影排版"
  }
}
struct Badge: Codable, Equatable {
  var kind = BadgeKind.classic, brand = "", model = "", lens = "", author = "", place = "",
    film = "", focal = "", aperture = "", shutter = "", iso = "", date = "", time = ""
  var markFile: String?, logo: String?, font = "", color = "17181A", background = "FFFFFF",
    accent = "D72730"
  var line1 = "", line2 = "", line3 = "", line4 = ""
  var x = 97.0, y = 96.0, scale = 100.0, opacity = 100.0, height = 12.0, padding = 4.0, angle = 0.0,
    logoScale = 100.0
  var showBrand = true, showCamera = true, showLens = true, showShot = true, showDate = false,
    showTime = false, showAuthor = true, shadow = false, perCell = false
  var outsideHeight: Double { kind.inside ? 0 : height / 100 }
  init(_ type: BadgeKind) {
    kind = type
    if type.inside {
      color = "FFFFFF"
      background = "101012"
      shadow = true
    }
    switch type {
    case .leftBar, .rightBar: height = 10
    case .palette: height = 14
    case .gold:
      accent = "CCA364"
      background = "1C1B19"
      color = "EBD5A6"
    case .brandCenter: height = 18
    case .corner: showDate = true
    case .headline:
      x = 50
      y = 3
    case .captionInner:
      x = 94
      y = 96
    case .night:
      color = "F6F6F4"
      background = "131415"
    case .yellow: accent = "FFE525"
    case .blue: accent = "1E4D9B"
    case .minimal:
      height = 7
      showLens = false
    case .folio, .location, .museum, .magazine:
      showDate = true
      height = 15
      background = "F6F4EF"
    case .film:
      background = "1B1A18"
      color = "F8B96D"
      showDate = true
    case .top: height = 9
    case .mono:
      showDate = true
      height = 9
    case .center, .author:
      height = 13
      showDate = true
    case .stamp:
      color = "FFA246"
      showDate = true
    case .repeatMark:
      opacity = 24
      angle = -26
    case .signature: scale = 125
    case .glass, .overlay, .outline: x = 3
    default: break
    }
  }
  mutating func switchTo(_ type: BadgeKind) {
    var next = Badge(type)
    next.brand = brand
    next.model = model
    next.lens = lens
    next.author = author
    next.place = place
    next.film = film
    next.markFile = markFile
    next.logo = logo
    next.focal = focal
    next.aperture = aperture
    next.shutter = shutter
    next.iso = iso
    next.date = date
    next.time = time
    self = next
  }
  func valid() -> Bool {
    [x, y, opacity].allSatisfy { (0...100).contains($0) } && (40...220).contains(scale)
      && (6...26).contains(height) && (0...20).contains(padding) && (-180...180).contains(angle)
      && (20...200).contains(logoScale)
  }
  func values(_ p: Photo) -> Metadata {
    var e = p.metadata
    if !brand.isEmpty { e.make = brand }
    if !model.isEmpty { e.camera = model }
    if !lens.isEmpty { e.lens = lens }
    if !focal.isEmpty { e.focal = focal.replacingOccurrences(of: "mm", with: "") }
    if !aperture.isEmpty {
      e.aperture = aperture.replacingOccurrences(of: "f/", with: "").replacingOccurrences(
        of: "ƒ/", with: "")
    }
    if !shutter.isEmpty { e.shutter = shutter }
    if !iso.isEmpty {
      e.iso = iso.uppercased().replacingOccurrences(of: "ISO", with: "").trimmingCharacters(
        in: .whitespaces)
    }
    if !date.isEmpty { e.date = date }
    if !time.isEmpty { e.time = time }
    return e
  }
}
struct BadgeText {
  var make: String, left: String, sub: String, right: String, foot: String, author: String,
    date: String, film: String
  init(_ b: Badge, _ p: Photo, _ s: Style) {
    let e = b.values(p)
    func joined(_ parts: [String]) -> String {
      parts.filter { !$0.isEmpty }.joined(separator: "   ·   ")
    }
    let model = b.showCamera ? e.camera : ""
    let lens = b.showLens ? e.lens : ""
    let who = b.showAuthor ? (b.author.isEmpty ? e.artist : b.author) : ""
    let stamp = joined([b.showDate ? e.date : "", b.showTime ? e.time : ""])
    let exposure = b.showShot ? e.exposure.joined(separator: "   ") : ""
    var body = model
    make = b.showBrand ? (b.brand.isEmpty ? e.brand : b.brand) : ""
    if !make.isEmpty, body.uppercased().hasPrefix(make.uppercased() + " ") {
      body = String(body.dropFirst(make.count + 1))
    }
    let filmName = b.film.isEmpty ? e.resolve("{{film}}", p, s) : b.film
    author = who
    date = stamp
    film = filmName
    left = body
    sub = lens
    right = exposure
    foot = joined([who, b.place, stamp])
    if foot.isEmpty && !sub.isEmpty && !right.isEmpty {
      foot = sub
      sub = ""
    }
    switch b.kind {
    case .museum, .magazine, .location, .folio:
      left = b.place.isEmpty ? (s.title.isEmpty ? p.name : s.title) : b.place
      sub = joined([who, stamp])
      right = joined([make, body])
      foot = exposure
    case .author, .signature, .repeatMark:
      left =
        who.isEmpty
        ? (e.copyright.isEmpty ? (s.watermark.isEmpty ? p.name : s.watermark) : e.copyright) : who
      sub = stamp
      right = joined([make, body])
      foot = exposure
    case .film:
      left = filmName.isEmpty ? joined([make, body]) : filmName
      sub = joined([who, stamp])
      right = exposure
      foot = joined([model, lens])
    case .minimal, .mono, .top:
      left = joined([make, body])
      right = joined([exposure, stamp, who])
    case .corner:
      left = joined([make, body])
      sub = joined([who, b.place, stamp])
      right = exposure
      foot = lens
    case .captionInner: left = exposure.isEmpty ? joined([make, body]) : exposure
    case .headline, .brandCenter:
      left = body
      sub = joined([exposure, who, stamp])
    case .center, .overlay, .glass, .outline:
      left = joined([make, body, who])
      sub = joined([exposure, stamp, b.place])
      if sub.isEmpty { sub = lens }
    case .stamp: left = stamp.replacingOccurrences(of: "-", with: "  ")
    default: break
    }
    if !b.line1.isEmpty { left = e.resolve(b.line1, p, s, who) }
    if !b.line2.isEmpty { sub = e.resolve(b.line2, p, s, who) }
    if !b.line3.isEmpty { right = e.resolve(b.line3, p, s, who) }
    if !b.line4.isEmpty { foot = e.resolve(b.line4, p, s, who) }
    if left.isEmpty && make.isEmpty && right.isEmpty && b.kind != .stamp && b.kind != .logo {
      left = p.name
    }
  }
}
extension Badge {
  func box(_ rect: CGRect) -> CGRect {
    let pt = min(rect.width, rect.height) * scale / 100
    let wide = kind == .stamp || kind == .signature || kind == .logo ? 0.30 : 0.50
    let w = min(rect.width * 0.97, pt * wide)
    let h = min(
      rect.height * 0.42, pt * ([BadgeKind.logo, .headline].contains(kind) ? 0.14 : 0.097))
    return CGRect(
      x: rect.minX + (rect.width - w) * x / 100, y: rect.minY + (rect.height - h) * y / 100,
      width: w, height: h)
  }
  func draw(_ ctx: CGContext, _ board: Board, _ photos: [Photo], _ s: Style) throws {
    let pen = Ink(ctx: ctx)
    let size = board.size
    var image: CGImage?
    var tint = false
    if let logo {
      guard let source = CGImageSourceCreateWithURL(URL(fileURLWithPath: logo) as CFURL, nil),
        let cg = Photo.decode(source, min(4096, Int(max(size.width, size.height))))
      else { throw StudioError.problem("未找到水印 Logo。请在水印面板重新导入或移除。") }
      image = cg
    } else {
      image = nil
    }
    func selectMark(_ p: Photo) {
      guard logo == nil else { return }
      let db = BrandMarks.library
      let v = db.resolve(self, p)
      image = v.flatMap { db.image($0) }
      tint = v?.colorLocked != true
    }
    func logoIn(_ box: CGRect) {
      if let image {
        let k = min(box.width / Double(image.width), box.height / Double(image.height))
        let w = Double(image.width) * k
        let h = Double(image.height) * k
        let dest = CGRect(x: box.midX - w / 2, y: box.midY - h / 2, width: w, height: h)
        if tint {
          ctx.saveGState()
          ctx.clip(to: dest, mask: image)
          pen.fill(dest, color)
          ctx.restoreGState()
        } else {
          ctx.draw(image, in: dest)
        }
      }
    }
    if kind.inside {
      let frames = perCell ? board.cells : [board.photoArea]
      for (i, frame) in frames.enumerated() where i < photos.count {
        selectMark(photos[i])
        let text = BadgeText(self, photos[i], s)
        let rect = CGRect(
          x: frame.minX, y: size.height - frame.maxY, width: frame.width, height: frame.height)
        let u = min(rect.width, rect.height)
        let pt = u * scale / 100
        let target = box(frame)
        let r = CGRect(
          x: target.minX, y: size.height - target.maxY, width: target.width, height: target.height)
        let w = r.width
        let h = r.height
        ctx.saveGState()
        ctx.clip(to: rect)
        ctx.setAlpha(opacity / 100)
        if shadow {
          ctx.setShadow(
            offset: CGSize(width: 0, height: -u * 0.001), blur: u * 0.004,
            color: pen.color("000000", 0.57))
        }
        let face = font.isEmpty ? "HelveticaNeue-Medium" : font
        if kind == .corner {
          let pad = u * padding / 100
          let tw = (rect.width - 2 * pad) * 0.47
          for (index, value) in [text.left, text.sub, text.right, text.foot].enumerated() {
            let right = index % 2 == 1
            let region = CGRect(
              x: right ? rect.maxX - pad - tw : rect.minX + pad,
              y: index > 1 ? rect.minY + pad : rect.maxY - pad - h * 0.45, width: tw,
              height: h * 0.45)
            pen.write(value, region, face, pt * 0.023, color, align: right ? 1 : 0)
          }
        } else if kind == .repeatMark {
          ctx.translateBy(x: rect.midX, y: rect.midY)
          ctx.rotate(by: -angle * Double.pi / 180)
          let d = hypot(rect.width, rect.height) / 2
          let step = max(d / 28, w * 0.82)
          let dy = max(d / 60, h * 1.65)
          for row in -Int(ceil(d / dy))...Int(ceil(d / dy)) {
            for col in -Int(ceil(d / step)) - 1...Int(ceil(d / step)) {
              let box = CGRect(
                x: (Double(col) + (row % 2 == 0 ? 0 : 0.5)) * step, y: Double(row) * dy,
                width: step * 0.79, height: h)
              if image != nil {
                logoIn(box)
              } else {
                pen.write(text.left, box, face, pt * 0.033, color, align: 0.5)
              }
            }
          }
        } else {
          ctx.translateBy(x: r.midX, y: r.midY)
          ctx.rotate(by: -angle * Double.pi / 180)
          ctx.translateBy(x: -r.midX, y: -r.midY)
          if kind == .headline {
            if image != nil {
              logoIn(CGRect(x: r.minX, y: r.minY + h * 0.55, width: w, height: h * 0.45))
            } else {
              pen.write(
                text.make, CGRect(x: r.minX, y: r.minY + h * 0.55, width: w, height: h * 0.45),
                face, h * 0.3, color, align: 0.5)
            }
            pen.write(
              text.left, CGRect(x: r.minX, y: r.minY + h * 0.22, width: w, height: h * 0.27), face,
              h * 0.18, color, align: 0.5)
            pen.write(
              text.sub, CGRect(x: r.minX, y: r.minY, width: w, height: h * 0.2), "Menlo", h * 0.13,
              color, align: 0.5)
          } else if kind == .captionInner {
            pen.write(
              text.left, r, font.isEmpty ? "Menlo-Bold" : face, h * 0.225, color, align: x / 100)
          } else if kind == .logo {
            if image != nil {
              logoIn(r)
            } else {
              pen.write(
                text.make.isEmpty ? text.left : text.make, r, face, h * 0.45, color, align: 0.5)
            }
          } else if kind == .stamp || kind == .signature {
            let f = font.isEmpty ? (kind == .stamp ? "Menlo-Bold" : "SnellRoundhand-Bold") : font
            pen.write(
              text.left, r, f, kind == .stamp ? h * 0.36 : h * 0.51, color, align: x / 100,
              tracking: kind == .stamp ? h * 0.025 : 0)
          } else {
            if kind == .glass { pen.fill(r, background, h * 0.16, 0.64) }
            if kind == .outline {
              ctx.setStrokeColor(pen.color(color))
              ctx.setLineWidth(h * 0.012)
              ctx.stroke(r)
            }
            let pad = h * 0.21
            let icon = image == nil ? 0 : min(h * logoScale / 100, w * 0.28)
            if icon > 0 {
              logoIn(CGRect(x: r.minX + pad, y: r.minY + h * 0.14, width: icon, height: h * 0.72))
            }
            let a = r.minX + pad + icon + (icon > 0 ? pad : 0)
            let tw = r.maxX - pad - a
            let align = kind == .overlay && x > 50 ? 1.0 : 0.0
            pen.write(
              text.left, CGRect(x: a, y: r.midY, width: tw, height: h * 0.39), face, h * 0.29,
              color, align: align)
            pen.write(
              text.sub, CGRect(x: a, y: r.minY + h * 0.12, width: tw, height: h * 0.38), "Menlo",
              h * 0.187, color, align: align)
          }
        }
        ctx.restoreGState()
      }
      return
    }
    selectMark(photos[0])
    let t = BadgeText(self, photos[0], s)
    let h = board.badgeHeight
    let w = kind.vertical ? size.height : size.width
    let origin = kind == .top ? size.height - h : 0
    let unit = min(w, board.unit)
    let pad = unit * padding / 100
    let available = w - 2 * pad
    let a = CGRect(x: 0, y: origin, width: w, height: h)
    ctx.saveGState()
    defer { ctx.restoreGState() }
    if kind == .leftBar {
      ctx.translateBy(x: 0, y: size.height)
      ctx.rotate(by: -Double.pi / 2)
    }
    if kind == .rightBar {
      ctx.translateBy(x: size.width, y: 0)
      ctx.rotate(by: Double.pi / 2)
    }
    var bg = background
    if kind == .palette {
      let c = ColorExtractor.extractDominantColor(from: photos[0].thumb).rgbComponents
      bg =
        NSColor(
          srgbRed: 0.64 + c.r * 0.36, green: 0.64 + c.g * 0.36, blue: 0.64 + c.b * 0.36, alpha: 1
        ).rgbHex
    }
    ctx.setShouldAntialias(false)
    pen.fill(a, bg)
    ctx.setShouldAntialias(true)
    ctx.clip(to: a)
    ctx.setAlpha(opacity / 100)
    if kind == .gold {
      pen.fill(CGRect(x: pad, y: h * 0.95, width: available, height: unit * 0.002), accent)
    }
    let top = font.isEmpty ? "HelveticaNeue-Bold" : font
    let bottom = "HelveticaNeue"
    let z = min(h * 0.42, unit * 0.032 * scale / 100)
    func text(
      _ value: String, _ x: Double, _ y: Double, _ width: Double, _ pts: Double, _ face: String,
      _ align: Double = 0, _ alpha: Double = 1
    ) {
      pen.write(
        value, CGRect(x: x, y: origin + h * y - h * 0.21, width: width, height: h * 0.42), face,
        pts, color, align: align, alpha: alpha)
    }
    if kind == .brandCenter {
      let hh = min(h * 0.4, h * 0.33 * logoScale / 100)
      if image != nil {
        logoIn(CGRect(x: pad, y: h * 0.73 - hh / 2, width: available, height: hh))
      } else {
        text(t.make, pad, 0.73, available, z * 1.25, top, 0.5)
      }
      text(t.left, pad, 0.39, available, z * 0.8, top, 0.5)
      text(t.sub, pad, 0.17, available, z * 0.62, bottom, 0.5)
      return
    }
    let noIcon = [
      BadgeKind.mono, .minimal, .top, .center, .museum, .magazine, .location, .folio, .film,
      .author,
    ].contains(kind)
    var start = pad
    if image != nil || (!noIcon && showBrand && !t.make.isEmpty) {
      let round = kind == .red
      let lh = min(h * 0.8, unit * 0.071 * logoScale / 100)
      let factor =
        image.map { min(3.65, Double($0.width) / Double($0.height)) }
        ?? (round ? 1 : min(3.3, max(1.3, Double(t.make.count) * 0.325)))
      let lw = min(available * 0.23, lh * factor)
      let box = CGRect(x: pad, y: origin + (h - lh) / 2, width: lw, height: lh)
      if image != nil {
        logoIn(box)
      } else {
        let boxed = [BadgeKind.red, .blue, .yellow].contains(kind)
        if boxed { pen.fill(box, accent, round ? lh / 2 : lh * 0.04) }
        let family =
          round
          ? "Baskerville-BoldItalic"
          : kind == .yellow
            ? "HelveticaNeue-BoldItalic" : kind == .digital ? "Futura-Medium" : "HelveticaNeue-Bold"
        pen.write(
          t.make, box.insetBy(dx: boxed ? lw * 0.085 : 0, dy: lh * 0.12), family,
          lh * (round ? 0.29 : 0.54), boxed ? (kind == .yellow ? "121212" : "FFFFFF") : color,
          align: 0.5)
      }
      start = box.maxX + unit * 0.022
      if kind != .digital {
        pen.fill(
          CGRect(x: start, y: origin + h * 0.27, width: max(1, unit * 0.001), height: h * 0.46),
          color, 0, 0.28)
        start += unit * 0.022
      }
    }
    let total = w - pad - start
    switch kind {
    case .minimal, .mono, .top:
      let joined = [t.left, t.right].filter { !$0.isEmpty }.joined(separator: "     /     ")
      text(joined, start, 0.5, total, z * 0.78, font.isEmpty ? "Menlo" : font, 0.5)
    case .center:
      text(t.left, start, t.sub.isEmpty ? 0.5 : 0.66, total, z, top, 0.5)
      text(t.sub, start, 0.32, total, z * 0.65, "Menlo", 0.5)
    default:
      let display = [BadgeKind.museum, .magazine, .location, .author, .folio].contains(kind)
      if kind == .folio {
        pen.fill(
          CGRect(x: start, y: origin + h * 0.21, width: unit * 0.004, height: h * 0.58), accent)
        start += unit * 0.022
      }
      let leftW = (t.right.isEmpty && t.foot.isEmpty) ? total : total * 0.425
      let rightW = (t.left.isEmpty && t.sub.isEmpty) ? total : total * 0.535
      let face =
        font.isEmpty
        ? (kind == .author
          ? "SnellRoundhand-Bold" : display ? "Baskerville" : kind == .film ? "Menlo-Bold" : top)
        : font
      let title =
        kind == .folio ? String(format: "%02d   ", photos[0].batchIndex + 1) + t.left : t.left
      text(title, start, t.sub.isEmpty ? 0.5 : 0.66, leftW, display ? z * 1.28 : z, face)
      text(t.sub, start, t.left.isEmpty ? 0.5 : 0.31, leftW, z * 0.67, bottom, 0, 0.76)
      let rx = w - pad - rightW
      text(
        t.right, rx, t.foot.isEmpty ? 0.5 : 0.66, rightW, z * 0.82,
        kind == .film ? "Menlo-Bold" : "HelveticaNeue-Medium", 1)
      text(t.foot, rx, t.right.isEmpty ? 0.5 : 0.31, rightW, z * 0.64, bottom, 1, 0.76)
    }
  }
}
