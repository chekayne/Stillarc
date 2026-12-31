import AppKit

enum ScreenShape: String, Codable, CaseIterable {
  case scope = "2.39:1"
  case pan = "2.76:1"
  case classic = "2.35:1"
  case flat = "1.85:1"
  case tv = "16:9"
  case academy = "1.37:1"
  case box = "4:3"
  case vertical = "9:16"
  case paper = "4:5"
  case source = "原图"
  func ratio(_ source: Double) -> Double {
    switch self {
    case .scope: return 2.39
    case .pan: return 2.76
    case .classic: return 2.35
    case .flat: return 1.85
    case .tv: return 16 / 9
    case .academy: return 1.37
    case .box: return 4 / 3
    case .vertical: return 9 / 16
    case .paper: return 0.8
    case .source: return source.bound(0.24, 5)
    }
  }
}
enum MovieKind: String, CaseIterable, Codable {
  case dialogue = "双语字幕"
  case gold = "港片黄字"
  case scope = "影院黑边"
  case epic = "超宽银幕"
  case classic = "经典宽银幕"
  case flat = "欧洲宽银幕"
  case academy = "学院画幅"
  case tv = "高清剧照"
  case chapter = "章节片头"
  case end = "片尾落款"
  case poster = "电影海报"
  case festival = "影展画册"
  case monitor = "导演监视器"
  case dv = "复古 DV"
  case archive = "场记板"
  var group: String {
    switch self {
    case .dialogue, .gold, .scope, .epic, .classic, .flat, .academy, .tv: return "银幕与字幕"
    case .chapter, .end, .poster, .festival: return "片头与海报"
    default: return "取景与场记"
    }
  }
  var defaults: ScreenShape {
    switch self {
    case .gold, .classic: return .classic
    case .epic: return .pan
    case .flat: return .flat
    case .academy: return .academy
    case .monitor, .tv, .archive: return .tv
    case .dv: return .box
    case .poster: return .paper
    case .festival: return .flat
    default: return .scope
    }
  }
}
struct Cinema: Codable, Equatable {
  var stacked = false
  var kind: MovieKind
  var shape: ScreenShape
  var bars = 17.0, fit = false, showText = false, shadow = true, inside = false
  var line1 = "", line2 = "", credit = "", font = "", ink = "FFFFFF", scale = 100.0, lift = 10.0
  var counter = "01:24:08:12", guides = true
  init(_ kind: MovieKind) {
    self.kind = kind
    shape = kind.defaults
    switch kind {
    case .dialogue:
      showText = true
      inside = false
    case .gold:
      showText = true
      inside = true
      ink = "FFDB38"
      bars = 13
    case .epic: bars = 27.6
    case .classic: bars = 16
    case .flat: bars = 9
    case .academy: bars = 5
    case .tv: bars = 0
    case .chapter:
      showText = true
      bars = 12
    case .end:
      showText = true
      bars = 23
    case .poster:
      showText = true
      bars = 36
      ink = "F8EBCD"
    case .festival:
      showText = true
      bars = 37
      ink = "1A1A19"
    case .monitor:
      showText = true
      bars = 8
    case .dv:
      showText = true
      bars = 0
    case .archive:
      showText = true
      bars = 12
    default: break
    }
  }
  var valid: Bool {
    (0...60).contains(bars) && (50...180).contains(scale) && (0...85).contains(lift)
      && ink.count == 6 && Int(ink, radix: 16) != nil
  }
  var footerStyle: Bool { [.poster, .festival, .end].contains(kind) }
  var subtitle: Bool { kind.group == "银幕与字幕" }
  func content(_ p: Photo, _ s: Style, allowIndividual: Bool = true) -> [String] {
    let demo = p.demo != nil
    let name = demo ? ["海岸来信", "午后时光", "潮汐之间"][p.demo!] : p.name
    let sub =
      demo
      ? ["LETTERS FROM THE COAST", "THE GOLDEN HOUR", "BETWEEN TIDES"][p.demo!] : p.metadata.date
    var defaults = [name, sub, ""]
    if subtitle {
      defaults =
        demo
        ? [
          ["那年夏天，我们沿着海岸一直开。", "That summer, we followed the coast."],
          ["阳光落在桌上，时间慢了下来。", "The afternoon slowed in the sun."],
          ["海浪带走了最后一串脚印。", "The tide took our last footprints."],
        ][p.demo!] + [""] : ["", "", ""]
      if kind == .gold { defaults[1] = "" }
    }
    if kind == .archive { defaults = [name, sub, p.metadata.camera] }
    if kind == .monitor || kind == .dv { defaults = [p.metadata.date, p.metadata.camera, ""] }
    if kind == .end { defaults = ["THE END", name, p.metadata.artist] }
    if kind == .poster || kind == .festival {
      defaults[2] = demo ? "A STILLARC PICTURE     /     SUMMER EDITION" : p.metadata.artist
    }
    let custom = allowIndividual && subtitle && p.pos.firstLine != nil
    let lines =
      custom ? [p.pos.firstLine ?? "", p.pos.secondLine ?? "", credit] : [line1, line2, credit]
    return lines.enumerated().map { i, t in
      t.isEmpty && !custom && !(subtitle && (!line1.isEmpty || !line2.isEmpty))
        ? defaults[i] : p.metadata.resolve(t, p, s)
    }
  }
  func board(_ photos: [Photo], _ style: Style, _ edge: Int) -> Board {
    let r = shape.ratio(photos.first?.ratio ?? 1.5)
    let iw = max(1, r)
    let ih = max(1, 1 / r)
    let m = style.margin / 100
    let bar = bars / 100
    let top = (footerStyle ? 0 : bar) + m
    let n = stacked ? max(1, photos.count) : 1
    let step = ih + top + bar - m
    let block = Double(n) * step + 2 * m
    var w = iw + 2 * m
    var h = block
    if let target = style.ratio.value {
      w = max(w, h * target)
      h = max(h, w / target)
    }
    let scale = Double(edge) / max(w, h)
    let size = CGSize(width: max(1, (w * scale).rounded()), height: max(1, (h * scale).rounded()))
    let rect = CGRect(
      x: (size.width - iw * scale) / 2, y: (size.height - block * scale) / 2 + top * scale,
      width: iw * scale, height: ih * scale)
    if n > 1 {
      let cells = (0..<n).map { rect.offsetBy(dx: 0, dy: Double($0) * step * scale) }
      return Board(
        size: size, photoArea: cells.reduce(CGRect.null) { $0.union($1) }, cells: cells,
        unit: scale, footer: bar * scale)
    }
    let gap = min(
      scale * style.gap / 100,
      min(rect.width, rect.height) * 0.35 / Double(max(1, photos.count - 1)))
    return Board.interior(photos, style, rect, gap, size, scale, bar * scale)
  }
}
extension Style {
  mutating func movie(_ kind: MovieKind) {
    let previous = cinema
    var c = Cinema(kind)
    if let previous {
      if c.subtitle == previous.subtitle {
        c.line1 = previous.line1
        c.line2 = previous.line2
        c.credit = previous.credit
      }
      c.counter = previous.counter
      c.fit = previous.fit
      c.stacked = previous.stacked
    }
    use(.plain)
    cinema = c
    ratio = .auto
    radius = 0
    paper = kind == .festival ? "F3EFE5" : "050505"
    if kind == .festival { margin = 6 }
    if kind == .academy {
      margin = 4
      radius = 3
    }
    if kind == .poster { margin = 3 }
  }
}
extension Cinema {
  func draw(_ ctx: CGContext, _ board: Board, _ photo: Photo, _ style: Style) {
    let pen = Ink(ctx: ctx)
    let u = board.unit
    let area = board.photoArea
    let r = CGRect(
      x: area.minX, y: board.size.height - area.maxY, width: area.width, height: area.height)
    let x = r.minX
    let w = r.width
    let h = r.height
    let z = u * scale / 100
    let allowIndividual = stacked || board.cells.count <= 1
    let info = content(photo, style, allowIndividual: allowIndividual)
    let primary = info[0]
    let secondary = info[1]
    let author = info[2]
    let bar = min(board.footer, r.minY)
    let mono = "Menlo-Bold"
    let sans = "HelveticaNeue-Medium"
    let serif = "Baskerville"
    let id = String(format: "%02d", photo.batchIndex + 1)
    let fx = font.isEmpty ? "PingFangSC-Semibold" : font
    ctx.saveGState()
    defer { ctx.restoreGState() }
    ctx.clip(to: CGRect(x: x, y: r.minY - bar, width: w, height: h + bar + board.footer))
    func line(
      _ text: String, _ cx: Double, _ y: Double, _ width: Double, _ pt: Double, _ face: String,
      _ align: Double = 0.5, _ track: Double = 0, _ color: String? = nil
    ) {
      let height = pt * 1.3
      pen.write(
        text, CGRect(x: cx - width * align, y: y - height / 2, width: width, height: height), face,
        pt, color ?? ink, align: align, tracking: track)
    }
    func shaded() {
      if shadow {
        ctx.setShadow(
          offset: CGSize(width: 0, height: -0.0025 * u), blur: 0.006 * u,
          color: pen.color("000000", 0.94))
      }
    }
    if subtitle {
      guard showText else { return }
      let internalLine = inside || bar < 0.09 * u
      let y = internalLine ? r.minY + h * lift / 100 : r.minY - bar * 0.50
      let f = min(z * 0.045, internalLine ? h * 0.09 : bar * 0.36)
      let two = !primary.isEmpty && !secondary.isEmpty
      if internalLine { shaded() }
      let baseline = internalLine ? min(r.maxY - f * 1.25, max(r.minY + f * 1.25, y + f * 0.42)) : y
      line(primary, r.midX, baseline + (two ? f * 0.57 : 0), w * 0.92, f, fx, 0.5, 0.025 * f)
      line(
        secondary, r.midX, baseline - (two ? f * 0.61 : 0), w * 0.92, f * 0.83,
        font.isEmpty ? sans : font)
      return
    }
    if kind == .chapter && showText {
      shaded()
      line("CHAPTER    " + id, r.midX, r.midY + h * 0.14, w * 0.8, z * 0.028, mono, 0.5, z * 0.006)
      line(
        primary, r.midX, r.midY, w * 0.88, z * 0.123, font.isEmpty ? "Songti SC" : font, 0.5,
        z * 0.024)
      line(secondary, r.midX, r.midY - h * 0.145, w * 0.8, z * 0.035, serif, 0.5, z * 0.007)
    }
    if footerStyle && showText {
      let inPhoto = bar < 0.12 * u
      let d = inPhoto ? min(0.32 * u, h * 0.45) : bar
      let b = inPhoto ? r.minY : r.minY - d
      if inPhoto { shaded() }
      let size = min(z * 0.11, d * 0.38)
      if kind == .festival {
        let left = x + 0.013 * u
        line(
          primary, left, b + d * 0.68, w * 0.73, size, font.isEmpty ? "Songti SC" : font, 0,
          0.013 * u)
        line(secondary, left, b + d * 0.30, w * 0.55, size * 0.33, serif, 0, 0.004 * u)
        line(author, r.maxX - 0.01 * u, b + d * 0.30, w * 0.39, size * 0.2, mono, 1)
        line("Nº " + id, r.maxX - 0.01 * u, b + d * 0.68, w * 0.18, size * 0.45, serif, 1)
        pen.fill(CGRect(x: left, y: b + 0.46 * d, width: w - 0.023 * u, height: 0.0013 * u), ink)
      } else {
        line(
          primary, r.midX, b + d * (author.isEmpty ? 0.65 : 0.70), w * 0.94, size,
          font.isEmpty ? (kind == .end ? serif : "Songti SC") : font, 0.5, size * 0.18)
        line(
          secondary, r.midX, b + d * (author.isEmpty ? 0.24 : 0.33), w * 0.92, size * 0.35, sans,
          0.5, size * 0.06)
        line(author, r.midX, b + d * 0.10, w * 0.92, size * 0.18, mono, 0.5, size * 0.025)
      }
    }
    if kind == .monitor || kind == .dv {
      shaded()
      let inset = 0.05 * u
      let safe = r.insetBy(dx: inset, dy: inset)
      if guides {
        ctx.setStrokeColor(pen.color(ink, 0.95))
        ctx.setLineWidth(u * 0.0025)
        for a in [safe.minX, safe.maxX] {
          for b in [safe.minY, safe.maxY] {
            ctx.move(to: CGPoint(x: a + (a == safe.minX ? 1 : -1) * 0.072 * u, y: b))
            ctx.addLine(to: CGPoint(x: a, y: b))
            ctx.addLine(to: CGPoint(x: a, y: b + (b == safe.minY ? 1 : -1) * 0.072 * u))
          }
        }
        if kind == .monitor {
          ctx.move(to: CGPoint(x: r.midX - 0.022 * u, y: r.midY))
          ctx.addLine(to: CGPoint(x: r.midX + 0.022 * u, y: r.midY))
          ctx.move(to: CGPoint(x: r.midX, y: r.midY - 0.022 * u))
          ctx.addLine(to: CGPoint(x: r.midX, y: r.midY + 0.022 * u))
        }
        ctx.strokePath()
      }
      guard showText else { return }
      let a = safe.minX + 0.035 * u
      let b = safe.maxY - 0.05 * u
      let sz = z * 0.032
      ctx.setFillColor(pen.color("FF3B28"))
      ctx.fillEllipse(in: CGRect(x: a, y: b - sz * 0.39, width: sz * 0.78, height: sz * 0.78))
      line("REC", a + sz * 1.15, b, w * 0.2, sz, mono, 0)
      line(counter, safe.maxX - 0.035 * u, b, w * 0.52, sz, mono, 1)
      line(primary, a, safe.minY + 0.055 * u, w * 0.39, sz, mono, 0)
      line(secondary, safe.maxX - 0.035 * u, safe.minY + 0.055 * u, w * 0.39, sz, mono, 1)
    }
    if kind == .archive && showText {
      let onImage = bar < 0.07 * u
      if onImage { shaded() }
      let y = onImage ? r.maxY - u * 0.065 : r.maxY + bar / 2
      let low = onImage ? r.minY + u * 0.065 : r.minY - bar / 2
      let f = z * 0.032
      let pad = u * 0.04
      line("SCENE   " + id, x + pad, y, w * 0.4, f, mono, 0)
      line(counter, r.maxX - pad, y, w * 0.4, f, mono, 1)
      line(primary, x + pad, low, w * 0.4, f, fx, 0)
      line(
        [author, secondary].filter { !$0.isEmpty }.joined(separator: "    /    "), r.maxX - pad,
        low, w * 0.53, f * 0.8, mono, 1)
    }
  }
}
