import AppKit
import CoreText
import MosaikkCore

enum Gauge: String, CaseIterable, Codable {
  case thirtyFive = "135 经典"
  case cine = "135 电影卷"
  case full = "135 全幅穿孔"
  case pan = "XPan 宽幅"
  case half = "135 半格"
  case roll = "120 · 6×6"
  case small = "120 · 645"
  case portrait = "120 · 6×7"
  case large = "120 · 6×9"
  case sheet = "大画幅 4×5"
  case super35 = "Super 35"
  case academy = "Academy 35"
  case super16 = "Super 16"
  case standard = "双孔 16 mm"
  case imax = "65 mm"
  case eight = "标准 8 mm"
  case super8 = "Super 8"
  case mini = "即影 Mini"
  case square = "即影方形"
  case wide = "即影宽幅"
  case mount = "幻灯片夹"
  case carrier = "放大机片夹"
  case emulsion = "乳剂毛边"
  case print4 = "相纸 4×6"
  case print5 = "相纸 5×7"
  case print8 = "相纸 8×10"
  case printSquare = "相纸 5×5"
  var code: String {
    switch self {
    case .thirtyFive, .cine, .full, .pan, .half: return "35mm"
    case .roll, .small, .portrait, .large: return "120"
    case .sheet: return "4x5"
    case .super35: return "super35"
    case .academy: return "academy35"
    case .super16: return "16mm"
    case .standard: return "standard16"
    case .imax: return "65mm"
    case .eight: return "8mm"
    case .super8: return "super8"
    case .mini: return "instaxmini"
    case .wide: return "instaxwide"
    case .square: return "instaxsquare"
    default: return ""
    }
  }
  var printing: String { self == .standard ? "16mm" : self == .academy ? "super35" : code }
  var paper: Bool {
    [.mini, .wide, .square, .print4, .print5, .print8, .printSquare, .mount].contains(self)
  }
  var isCine: Bool {
    [.super35, .academy, .super16, .standard, .imax, .eight, .super8].contains(self)
  }
  var suggested: String {
    if self == .cine || isCine { return "vision500t" }
    if self == .mount { return "ektachromee100" }
    if self == .mini || self == .square { return "instaxmini" }
    if self == .wide { return "instaxwide" }
    if self == .roll { return "pro400h" }
    return "portra400"
  }
  var group: String { isCine ? "电影胶片" : paper ? "即影与相纸" : code == "35mm" ? "135 胶卷" : "中大画幅与暗房" }
}
enum Transport: String, Codable, CaseIterable {
  case auto = "自动"
  case normal = "原方向"
  case turned = "旋转 90°"
}
enum Strip: String, Codable, CaseIterable {
  case one = "整幅加框"
  case row = "横向连卷"
  case column = "竖向连卷"
  case sheet = "接触印样"
}
struct Roll: Codable, Equatable {
  var gauge = Gauge.thirtyFive, stock: String? = nil, orientation = Transport.auto,
    strip = Strip.one
  var number = 1, advance = true, span = 1, columns = 3, text = true, barcode = true, holes = true,
    invert = false
  var base = "151414", ink = "FFB660", light = "F8F5EA", name = "", dust = 0.0, scratch = 0.0,
    wear = 0.0
  var fit = false
  init(_ kind: Gauge) {
    gauge = kind
    if kind.paper {
      base = "F7F5EE"
      ink = "48443F"
    }
    if kind == .cine || kind.isCine {
      base = "100F10"
      ink = "FF814F"
    }
    if kind == .full { light = "141211" }
    if kind == .emulsion { wear = 75 }
    if kind == .roll { ink = "EF8868" }
  }
  func stockID(_ s: Style) -> String { stock ?? s.stock ?? gauge.suggested }
  static func valid(_ v: Roll) -> Bool {
    (0...38).contains(v.number) && (1...4).contains(v.span) && (1...8).contains(v.columns)
      && [v.dust, v.scratch, v.wear].allSatisfy { (0...100).contains($0) }
  }
}
struct EdgeRecord: Decodable {
  let marks: [FilmEdgePrinting]
  static let all: [String: EdgeRecord] = {
    guard let url = resources?.appendingPathComponent("Edges.json"),
      let data = try? Data(contentsOf: url)
    else { return [:] }
    return (try? JSONDecoder().decode([String: EdgeRecord].self, from: data)) ?? [:]
  }()
  static func get(_ id: String, _ g: Gauge) -> FilmEdgePrinting? {
    all[id]?.marks.first { $0.formatID == g.printing }
  }
}
struct FilmCut {
  var w: Double, h: Double, gate: CGRect, turned: Bool, source: FilmBorderGeometry?
  var width: Double { turned ? h : w }
  var height: Double { turned ? w : h }
  init(_ roll: Roll, _ aspect: Double) {
    let g = roll.gauge
    var dim = FilmBorderGeometry.preset(g.code, motionPictureStock: g == .cine)
    if g == .half { dim = nil }
    if g == .full { dim = dim?.exposingEdges() }
    if [.thirtyFive, .cine, .full, .roll].contains(g) { dim = dim?.spanning(roll.span) }
    source = dim
    if let d = dim {
      w = d.widthMM
      h = d.heightMM
      gate = CGRect(
        x: d.apertureX, y: d.apertureY, width: d.apertureWidth, height: d.apertureHeight)
    } else {
      w = 50
      h = 50
      gate = CGRect(x: 7, y: 13, width: 36, height: 24)
    }
    switch g {
    case .half:
      w = 19
      h = 35
      gate = CGRect(x: 0.5, y: 5.5, width: 18, height: 24)
      source = FilmBorderGeometry.preset("35mm")
    case .pan:
      w = 66.5
      gate = CGRect(x: 0.75, y: 5.5, width: 65, height: 24)
    case .small, .large, .portrait:
      h = g == .small ? 46 : g == .large ? 88 : 74
      gate = CGRect(x: 2.5, y: 2, width: 56, height: h - 4)
    case .carrier, .emulsion:
      let r = aspect.bound(0.4, 2.5)
      let m = g == .carrier ? 2.7 : 1.4
      w = 32 * r + 2 * m
      h = 32 + 2 * m
      gate = CGRect(x: m, y: m, width: w - 2 * m, height: h - 2 * m)
    case .print4, .print5, .print8, .printSquare:
      w = g == .print4 ? 6 : g == .print5 ? 7 : g == .print8 ? 10 : 5
      h = g == .print4 ? 4 : g == .print8 ? 8 : 5
      gate = CGRect(x: 0.22, y: 0.33, width: w - 0.44, height: h - 0.55)
    default: break
    }
    turned =
      roll.orientation == .turned
      || (roll.orientation == .auto
        && ((aspect < 1 && gate.width > gate.height)
          || (aspect > 1 && gate.width < gate.height && !g.paper)))
  }
  // Input gate is in millimetres with bottom-left origin; board is top-left.
  func opening(_ rect: CGRect) -> CGRect {
    let r =
      turned
      ? CGRect(x: gate.minY, y: gate.minX, width: gate.height, height: gate.width)
      : CGRect(x: gate.minX, y: h - gate.maxY, width: gate.width, height: gate.height)
    return CGRect(
      x: rect.minX + r.minX / width * rect.width, y: rect.minY + r.minY / height * rect.height,
      width: r.width / width * rect.width, height: r.height / height * rect.height)
  }
}
struct FilmTile {
  let cut: FilmCut, rect: CGRect, number: Int
}
extension Board {
  static func make(_ photos: [Photo], _ s: Style, _ edge: Int) -> Board {
    let extra = s.badge?.outsideHeight ?? 0
    var b: Board
    if let movie = s.cinema {
      b = movie.board(photos, s, edge)
    } else if let roll = s.roll {
      b = filmBoard(photos, s, edge, roll)
    } else {
      var core = s
      if s.badge != nil { core.caption = .off }
      b = basic(photos, core, edge)
    }
    if extra > 0 {
      let side = s.badge?.kind.vertical == true
      let width = b.size.width + (side ? b.unit * extra : 0)
      let height = b.size.height + (side ? 0 : b.unit * extra)
      let scale = Double(edge) / max(width, height)
      b.size = CGSize(
        width: max(1, (width * scale).rounded()), height: max(1, (height * scale).rounded()))
      b.unit *= scale
      b.badgeHeight = b.unit * extra
      let transform = CGAffineTransform(
        a: scale, b: 0, c: 0, d: scale, tx: s.badge?.kind == .leftBar ? b.badgeHeight : 0,
        ty: s.badge?.kind == .top ? b.badgeHeight : 0)
      b.photoArea = b.photoArea.applying(transform)
      b.footer *= scale
      b.cells = b.cells.map { $0.applying(transform) }
      b.borders = b.borders.map { $0 * scale }
      b.tiles = b.tiles.map {
        FilmTile(cut: $0.cut, rect: $0.rect.applying(transform), number: $0.number)
      }
    }
    return b
  }
  static func filmBoard(_ photos: [Photo], _ s: Style, _ edge: Int, _ roll: Roll) -> Board {
    let count = max(1, photos.count)
    let separate = count > 1 && roll.strip != .one
    let n = separate ? count : 1
    let columns = roll.strip == .sheet ? min(roll.columns, n) : roll.strip == .column ? 1 : n
    let rows = (n + columns - 1) / columns
    let cut = FilmCut(roll, photos.first?.ratio ?? 1.5)
    let short = min(cut.width, cut.height)
    let gap = short * s.gap / 100
    let margin = short * s.margin / 100
    var w = Double(columns) * (cut.width + gap) - gap + margin * 2
    var h = Double(rows) * (cut.height + gap) - gap + margin * 2
    let originalW = w
    let originalH = h
    if let ratio = s.ratio.value { if w / h > ratio { h = w / ratio } else { w = h * ratio } }
    let scale = Double(edge) / max(w, h)
    let unit = short * scale
    let size = CGSize(width: max(1, (w * scale).rounded()), height: max(1, (h * scale).rounded()))
    var tiles = [FilmTile]()
    var cells = [CGRect]()
    let step =
      (roll.gauge.code == "35mm" || roll.gauge == .roll)
        && ![Gauge.half, .pan].contains(roll.gauge) ? roll.span : 1
    for i in 0..<n {
      let x = (w - originalW) / 2 + margin + Double(i % columns) * (cut.width + gap)
      let y = (h - originalH) / 2 + margin + Double(i / columns) * (cut.height + gap)
      let rect = CGRect(
        x: x * scale, y: y * scale, width: cut.width * scale, height: cut.height * scale)
      let start = roll.number + (roll.advance ? (i + (photos.first?.batchIndex ?? 0)) * step : 0)
      let number = start > 38 ? (start - 1) % 38 + 1 : start
      tiles.append(FilmTile(cut: cut, rect: rect, number: number))
      cells.append(cut.opening(rect))
    }
    let area = cells.reduce(CGRect.null) { $0.union($1) }
    if !separate && count > 1 {
      let interiorGap = min(gap, min(area.width, area.height) * 0.35 / Double(count - 1))
      var b = interior(photos, s, area, interiorGap, size, unit, 0)
      b.tiles = tiles
      return b
    }
    return Board(size: size, photoArea: area, cells: cells, unit: unit, footer: 0, tiles: tiles)
  }
}
