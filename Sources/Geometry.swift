import Foundation
import MosaikkCore

// Layout coordinates use a top-left origin, in output pixels.
struct Board {
  var shapes = [FrameShape](), borders = [Double]()
  var size: CGSize, photoArea: CGRect, cells: [CGRect], unit: Double, footer: Double
  var tiles = [FilmTile](), badgeHeight = 0.0
  static func basic(_ photos: [Photo], _ s: Style, _ edge: Int) -> Board {
    let count = max(photos.count, 1)
    let f = s.frame
    var ratio = photos.first?.ratio ?? 1.5
    if count > 1 {
      switch s.layout {
      case .wide: ratio = photos.map(\.ratio).reduce(0, +)
      case .tall: ratio = 1 / photos.map { 1 / $0.ratio }.reduce(0, +)
      case .cover: ratio = 0.8
      case .hero, .reverse: ratio = 1.5
      default: ratio = 1
      }
    }
    if f == .cinema { ratio = 2.35 }
    if f == .polaroid { ratio = 1 }
    ratio = ratio.bound(1 / 18, 18)
    let m = s.margin / 100
    let top =
      m
      + (f == .negative
        ? 0.072 : f == .cinema ? 0.10 : f == .medium ? 0.035 : f == .mount ? 0.05 : 0)
    let extra =
      f == .polaroid
      ? 0.17
      : f == .negative
        ? 0.072
        : f == .cinema
          ? 0.10 : f == .medium ? 0.045 : f == .mount ? 0.06 : s.caption != .off ? 0.078 : 0
    var w = max(1, ratio) + m * 2
    var h = max(1, 1 / ratio) + top + m + extra
    if let r = s.ratio.value {
      w = max(1, r)
      h = max(1, 1 / r)
    }
    let scale = Double(edge) / max(w, h)
    w = max(1, (w * scale).rounded())
    h = max(1, (h * scale).rounded())
    let area = CGRect(
      x: m * scale, y: top * scale, width: w - 2 * m * scale, height: h - (top + m + extra) * scale)
    let gap = min(
      scale * s.gap / 100, min(area.width, area.height) * 0.35 / Double(max(1, count - 1)))
    return interior(photos, s, area, gap, CGSize(width: w, height: h), scale, extra * scale)
  }
  static func interior(
    _ photos: [Photo], _ s: Style, _ area: CGRect, _ gap: Double, _ size: CGSize, _ scale: Double,
    _ footer: Double
  ) -> Board {
    let count = max(photos.count, 1)
    var cells = layout(count, s.layout, area, gap, s.split / 100, photos)
    var shapes = [FrameShape]()
    var borders = [Double]()
    if let key = s.template, let template = Templates.template(key),
      template.count == count
    {
      let t = TemplateGrid(template, box: area, gap: gap)
      if t.rects.count == count {
        cells = t.rects
        shapes = t.shapes
        borders = t.borders
      }
    } else if s.layout == .smart && count > 1,
      let fit = AutoLayout.layout(
        for: photos.map(\.ratio), canvasAspect: area.width / area.height, seed: s.seed, tries: 320)
    {
      let geometry = LayoutGeometry(fit.node, in: area, spacing: gap)
      cells = fit.cells.compactMap { geometry.cells[$0] }
    }
    if s.layout == .free && count > 1 {
      for i in cells.indices {
        let p = photos[i].pos
        let r = cells[i]
        let b = r.insetBy(dx: (1 - p.scale) * r.width / 2, dy: (1 - p.scale) * r.height / 2)
        cells[i] = b.offsetBy(dx: p.dx * area.width, dy: p.dy * area.height)
      }
    }
    return Board(
      shapes: shapes, borders: borders,
      size: size, photoArea: area, cells: cells, unit: scale,
      footer: footer)
  }
  static func layout(
    _ n: Int, _ kind: Layout, _ box: CGRect, _ g: Double, _ t: Double, _ photos: [Photo] = []
  ) -> [CGRect] {
    guard n > 1 else { return [box] }
    func grid(_ num: Int, _ rect: CGRect, _ cols: Int) -> [CGRect] {
      let rows = (num + cols - 1) / cols
      let h = (rect.height + g) / Double(rows) - g
      return (0..<num).map { i in
        let row = i / cols
        let width = (rect.width + g) / Double(min(cols, num - row * cols)) - g
        return CGRect(
          x: rect.minX + Double(i % cols) * (width + g), y: rect.minY + Double(row) * (h + g),
          width: width, height: h)
      }
    }
    switch kind {
    case .hero, .reverse, .cover:
      var (a, b) = box.divided(
        atDistance: ((kind == .cover ? box.height : box.width) - g) * t,
        from: kind == .cover ? .minYEdge : kind == .hero ? .minXEdge : .maxXEdge)
      if kind == .cover {
        b.origin.y += g
        b.size.height -= g
      } else {
        if kind == .hero { b.origin.x += g }
        b.size.width -= g
      }
      let columns = kind == .cover ? min(4, n - 1) : (n - 2) / 4 + 1
      return [a] + grid(n - 1, b, columns)
    case .wide, .tall:
      let horizontal = kind == .wide
      let weights = (0..<n).map { i in
        photos.indices.contains(i) ? photos[i].ratio.bound(0.4, 2.5) : 1
      }.map { horizontal ? $0 : 1 / $0 }
      let len = ((horizontal ? box.width : box.height) - Double(n - 1) * g) / weights.reduce(0, +)
      var offset = 0.0
      return weights.map { weight in
        defer { offset += weight * len + g }
        return horizontal
          ? CGRect(x: box.minX + offset, y: box.minY, width: weight * len, height: box.height)
          : CGRect(x: box.minX, y: box.minY + offset, width: box.width, height: weight * len)
      }
    case .mosaic:
      let rows = (n + 1) / 2
      let rects = grid(rows, box, 1)
      return rects.enumerated().flatMap { i, r -> [CGRect] in
        if n % 2 == 1 && i == rows - 1 { return [r] }
        let (a, b) = r.divided(
          atDistance: (r.width - g) * (i % 2 == 0 ? t : 1 - t), from: .minXEdge)
        return [a, CGRect(x: b.minX + g, y: b.minY, width: b.width - g, height: b.height)]
      }
    case .free:
      let k = Int(ceil(sqrt(Double(n))))
      return grid(n, box, k).map { $0.insetBy(dx: -$0.width * 0.04, dy: $0.height * 0.04) }
    default: return grid(n, box, kind == .two ? 2 : kind == .three ? 3 : Int(ceil(sqrt(Double(n)))))
    }
  }
}
