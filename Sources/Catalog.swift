import AppKit
import MosaikkCore
import SwiftUI

struct Stock: Decodable, Identifiable {
  let id: String, name: String, brand: String, family: String, grain: Double
  static let all: [Stock] = {
    guard let file = resources?.appendingPathComponent("Stocks/catalog.json"),
      let data = try? Data(contentsOf: file),
      let list = try? JSONDecoder().decode([Stock].self, from: data)
    else { return [] }
    let priority = ["portra400", "gold200", "pro400h", "cinestill800t", "velvia50", "trix400"]
    return list.sorted {
      (priority.firstIndex(of: $0.id) ?? 50) < (priority.firstIndex(of: $1.id) ?? 50)
    }
  }()
  static func find(_ id: String?) -> Stock? {
    guard let id else { return nil }
    return all.first { $0.id == id }
  }
  // Immutable bundled color cubes are shared by thumbnails, previews and export.
  private static let cubes = NSCache<NSString, NSData>()
  func data() throws -> Data {
    if let cached = Self.cubes.object(forKey: id as NSString) { return cached as Data }
    guard let file = resources?.appendingPathComponent("Stocks/" + id + ".rgba"),
      let v = try? Data(contentsOf: file), v.count == 78608
    else { throw StudioError.problem("无法载入胶片配置 " + name) }
    Self.cubes.setObject(v as NSData, forKey: id as NSString)
    return v
  }
}
struct Recipe: Identifiable {
  var id: String, group: String, style: Style
  // First five designs adapt Framer PresetStore.defaultDefinitions (MIT).
  static let all: [Recipe] = {
    var result = [Recipe]()
    func add(
      _ name: String, _ f: Frame, _ stock: String? = nil, _ update: (inout Style) -> Void = { _ in }
    ) {
      var s = Style()
      s.use(f)
      if let stock {
        s.stock = stock
        s.grain = Stock.find(stock)?.grain ?? 0
      }
      let group = result.count < 5 ? "Framer" : result.count < 13 ? "胶片手记" : "展览与旅行"
      update(&s)
      result.append(Recipe(id: name, group: group, style: s))
    }
    add("参数白框", .editorial) {
      $0.centered = true
      $0.margin = 6
      $0.face = .mono
      $0.typeSize = 79
    }
    add("主色竖幅", .editorial) {
      $0.centered = true
      $0.autoPaper = true
      $0.ratio = .portrait
      $0.face = .mono
      $0.margin = 5
    }
    add("极简白线", .white) { $0.margin = 0.7 }
    add("冲印日期", .white) {
      $0.ratio = .land
      $0.caption = .date
      $0.centered = true
      $0.face = .mono
      $0.margin = 2
    }
    add("暗调渐变", .editorial) {
      $0.gradient = true
      $0.autoPaper = true
      $0.centered = true
      $0.face = .mono
      $0.margin = 7
    }
    add("暖调负片", .negative, "gold200") { $0.leak = 32 }
    add("夜行电影", .cinema, "cinestill800t") { $0.vignette = 28 }
    add("日系拍立得", .polaroid, "instaxmini") { $0.brightness = 8 }
    add("经典人像", .medium, "portra400") { $0.ratio = .portrait }
    add("反转片", .mount, "velvia50") { $0.radius = 2 }
    add("黑白暗房", .negative, "trix400") { $0.contrast = 12 }
    add("海盐日记", .polaroid, "pro400h") {
      $0.paper = "F3F1E8"
      $0.face = .script
    }
    add("银幕回忆", .cinema, "vision250d") {
      $0.leak = 20
      $0.vignette = 30
    }
    add("艺术画廊", .mat) {
      $0.margin = 13
      $0.paper = "ECE7DD"
    }
    add("现代展签", .editorial) {
      $0.margin = 9
      $0.face = .book
      $0.paper = "F2EEE6"
    }
    add("深夜展厅", .float) {
      $0.paper = "1D1D20"
      $0.margin = 13
      $0.radius = 1
    }
    add("雾色旅行", .glass) {
      $0.radius = 3
      $0.margin = 9
    }
    add("旅行明信片", .line, "ektar100") {
      $0.caption = .auto
      $0.face = .book
      $0.paper = "FFF9EC"
    }
    add("轻盈悬浮", .float) {
      $0.autoPaper = true
      $0.radius = 3
    }
    add("复古装裱", .mat, "kodachrome64") {
      $0.margin = 10
      $0.caption = .auto
      $0.centered = true
    }
    return result
  }()
}
struct TemplateGrid {
  var rects = [CGRect](), shapes = [FrameShape](), borders = [Double]()
  init(_ t: Template, box: CGRect, gap: Double) {
    var c = Collage()
    c.apply(t)
    let g = LayoutGeometry(c.layout, in: box, spacing: gap)
    for id in g.order {
      guard let r = g.cells[id] else { continue }
      let shape = c.cells.first { $0.id == id }?.shape ?? .rectangle
      rects.append(ShapePath.fitted(shape, in: r))
      shapes.append(shape)
      borders.append(0)
    }
    for overlay in t.overlays {
      let d = min(box.width, box.height) * overlay.size
      rects.append(
        CGRect(
          x: box.minX + box.width * overlay.x - d / 2, y: box.minY + box.height * overlay.y - d / 2,
          width: d, height: d))
      shapes.append(overlay.shape)
      borders.append(overlay.border * d)
    }
  }
}
struct TemplatePreview: View {
  var template: Template
  var body: some View {
    Canvas { ctx, size in
      let t = TemplateGrid(template, box: CGRect(origin: .zero, size: size), gap: 2.3)
      for (i, r) in t.rects.enumerated() {
        let path = Path(ShapePath.frame(t.shapes[i], in: r, cornerRadius: 1.3))
        if t.borders[i] > 0 { ctx.stroke(path, with: .color(side), lineWidth: 3) }
        ctx.fill(
          path, with: .color(t.borders[i] > 0 ? accent : Color.white.opacity(i == 0 ? 0.85 : 0.5)))
      }
    }.frame(width: 70, height: 49)
  }
}
struct Stamp: Codable, Equatable {
  var id: String, x = 85.0, y = 15.0, size = 13.0, color = "FFFFFF"
}
struct StickersView: View {
  @ObservedObject var m: Studio
  func scalar(_ key: WritableKeyPath<Stamp, Double>) -> Binding<Double> {
    Binding(
      get: { m.style.stamp?[keyPath: key] ?? 1 },
      set: { v in m.change("stamp") { $0.style.stamp?[keyPath: key] = v } })
  }
  var body: some View {
    if let stamp = m.style.stamp {
      Adjust("水平", scalar(\.x), 0...100, "%", defaultValue: 85)
      Adjust("垂直", scalar(\.y), 0...100, "%", defaultValue: 15)
      Adjust("大小", scalar(\.size), 2...70, "%", defaultValue: 13)
      ColorPicker(
        "贴纸颜色",
        selection: Binding(
          get: { Color(stamp.color) },
          set: { color in m.change { $0.style.stamp?.color = NSColor(color).rgbHex } }),
        supportsOpacity: false)
    }
    LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 5), spacing: 6) {
      ForEach(Stickers.all) { item in
        Button {
          var stamp = m.style.stamp ?? Stamp(id: item.id)
          stamp.id = item.id
          m.set(\.stamp, stamp)
        } label: {
          Canvas { c, size in
            let w = min(size.width, size.height * item.aspect)
            let h = w / item.aspect
            c.fill(
              Path(
                item.path(
                  in: CGRect(x: (size.width - w) / 2, y: (size.height - h) / 2, width: w, height: h)
                )), with: .color(m.style.stamp?.id == item.id ? accent : Color.primary.opacity(0.85)))
          }.frame(width: 22, height: 22).padding(6).background(
            field, in: RoundedRectangle(cornerRadius: 6, style: .continuous))
        }.buttonStyle(.plain).help(item.id)
      }
    }
  }
}
