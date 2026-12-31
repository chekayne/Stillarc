import MosaikkCore
import SwiftUI

extension Color {
  init(_ hex: String) { self.init(nsColor: NSColor(hex: hex)) }
}

private func adaptiveColor(dark: NSColor, light: NSColor) -> Color {
  Color(
    nsColor: NSColor(name: nil) { appearance in
      appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua ? dark : light
    })
}

let accent = Color(nsColor: .controlAccentColor)
let side = Color(nsColor: .windowBackgroundColor)
let base = adaptiveColor(
  dark: NSColor(srgbRed: 0.09, green: 0.092, blue: 0.10, alpha: 1),
  light: NSColor(srgbRed: 0.91, green: 0.915, blue: 0.93, alpha: 1))
let stripSurface = adaptiveColor(
  dark: NSColor(srgbRed: 0.125, green: 0.128, blue: 0.14, alpha: 1),
  light: NSColor(srgbRed: 0.945, green: 0.948, blue: 0.96, alpha: 1))
let cardSurface = Color.primary.opacity(0.055)
let field = Color.primary.opacity(0.075)
let muted = Color.secondary
let rule = Color(nsColor: .separatorColor)

func picture(_ image: CGImage) -> Image { Image(decorative: image, scale: 1, orientation: .up) }

struct Icon: View {
  var name: String, help: String, action: () -> Void
  @Environment(\.isEnabled) private var isEnabled
  @State private var hover = false
  init(_ icon: String, _ hint: String, _ fn: @escaping () -> Void) {
    name = icon
    help = hint
    action = fn
  }
  var body: some View {
    Button(action: action) {
      Image(systemName: name)
        .font(.system(size: 13, weight: .medium))
        .frame(width: 28, height: 26)
        .background(
          (hover && isEnabled) ? field : Color.clear,
          in: RoundedRectangle(cornerRadius: 6, style: .continuous)
        )
        .opacity(isEnabled ? 1 : 0.35)
        .contentShape(Rectangle())
    }
    .buttonStyle(.plain)
    .onHover { hover = $0 }
    .help(help)
    .accessibilityLabel(help)
  }
}

struct PanelButton: View {
  let title: String
  let symbol: String
  let selected: Bool
  let action: () -> Void
  @Environment(\.colorSchemeContrast) private var contrast
  @Environment(\.accessibilityReduceTransparency) private var opaque
  @State private var hovering = false

  var body: some View {
    Button(action: action) {
      VStack(spacing: 4) {
        Image(systemName: symbol).font(.body.weight(selected ? .semibold : .regular))
        Text(title).font(.caption.weight(selected ? .semibold : .regular)).lineLimit(1)
      }
      .frame(maxWidth: .infinity).frame(height: 46)
      .foregroundStyle(selected || hovering ? Color.primary : Color.secondary)
      .background {
        let shape = RoundedRectangle(cornerRadius: 12, style: .continuous)
        if #available(macOS 26.0, *), selected, !opaque, contrast != .increased {
          Color.clear.glassEffect(.regular.tint(accent.opacity(0.25)), in: shape)
        } else {
          shape.fill(selected ? accent.opacity(0.16) : hovering ? field : .clear)
          if selected {
            shape.strokeBorder(contrast == .increased ? Color.primary : accent.opacity(0.65),
              lineWidth: contrast == .increased ? 2 : 1)
          }
        }
      }
      .contentShape(Rectangle())
    }
    .buttonStyle(.plain)
    .onHover { hovering = $0 }
    .help(title)
    .accessibilityLabel(title)
    .accessibilityAddTraits(selected ? .isSelected : [])
  }
}

struct SearchBar: View {
  let placeholder: String
  @Binding var text: String
  var body: some View {
    HStack(spacing: 6) {
      Image(systemName: "magnifyingglass")
        .font(.system(size: 11.5, weight: .medium))
        .foregroundStyle(muted)
      TextField(placeholder, text: $text)
        .textFieldStyle(.plain)
        .font(.system(size: 12))
      if !text.isEmpty {
        Button {
          text = ""
        } label: {
          Image(systemName: "xmark.circle.fill")
            .font(.system(size: 12))
            .foregroundStyle(muted)
        }
        .buttonStyle(.plain)
        .help("清空搜索")
        .accessibilityLabel("清空搜索")
      }
    }
    .padding(.horizontal, 8)
    .frame(height: 26)
    .background(field, in: RoundedRectangle(cornerRadius: 7, style: .continuous))
    .overlay(
      RoundedRectangle(cornerRadius: 7, style: .continuous)
        .strokeBorder(rule.opacity(0.65), lineWidth: 0.75))
  }
}

struct Tile<Content: View>: View {
  var name: String, chosen: Bool
  var action: () -> Void
  @ViewBuilder var content: () -> Content
  @State private var hover = false
  var body: some View {
    Button(action: action) {
      VStack(spacing: 6) {
        content()
          .frame(maxWidth: .infinity)
          .frame(height: 70)
          .background(hover ? Color.primary.opacity(0.09) : cardSurface)
          .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
          .overlay(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
              .strokeBorder(
                chosen ? accent : rule.opacity(0.55),
                lineWidth: chosen ? 2 : 0.75))
        Text(name)
          .font(.system(size: 11.5, weight: chosen ? .semibold : .regular))
          .foregroundStyle(chosen ? Color.primary : Color.primary.opacity(0.88))
          .lineLimit(2)
          .minimumScaleFactor(0.82)
      }
      .contentShape(Rectangle())
    }
    .buttonStyle(.plain)
    .onHover { hover = $0 }
    .accessibilityLabel(name)
    .accessibilityAddTraits(chosen ? .isSelected : [])
  }
}

struct Mini: View {
  let p: Photo
  var frame: Frame?
  var look: Look?
  var stock: Stock?
  var recipe: Recipe?
  @State var img: CGImage?
  var body: some View {
    Group {
      if let img {
        if frame != nil || recipe != nil {
          picture(img).resizable().scaledToFit().padding(8).shadow(
            color: .black.opacity(0.32), radius: 3, y: 2)
        } else {
          GeometryReader { g in
            picture(img).resizable().scaledToFill().frame(
              width: g.size.width, height: g.size.height
            ).clipped()
          }
        }
      } else {
        Color.clear
      }
    }
    .task(
      id: p.id.uuidString
        + ([frame?.rawValue, look?.rawValue, stock?.id, recipe?.id].compactMap { $0 }.first ?? "")
    ) {
      let cacheKey =
        p.id.uuidString + "mini:" + String(describing: frame) + String(describing: look)
        + (stock?.id ?? "") + (recipe?.id ?? "")
      let value = await TileCache.load(cacheKey) { () -> CGImage? in
        var style = Style()
        var photo = p
        photo.pos = Placement()
        if let recipe { return try? Render.paint([photo], recipe.style, 220, preview: true) }
        if let stock {
          style.stock = stock.id
          style.grain = stock.grain
        }
        if let frame {
          style.use(frame)
          return try? Render.paint([photo], style, 220, preview: true)
        }
        style.look = look ?? .natural
        return try? Render.adjust(p.thumb, style)
      }
      if !Task.isCancelled { img = value }
    }
  }
}

struct SchemeTile: View {
  let rects: [CGRect]
  var body: some View {
    Canvas { c, _ in
      for (i, r) in rects.enumerated() {
        c.fill(
          Path(roundedRect: r, cornerRadius: 1.5),
          with: .color(Color.primary.opacity(i == 0 ? 0.78 : 0.42)))
      }
    }.frame(width: 70, height: 49)
  }
}

struct StarButton: View {
  let isStarred: Bool
  let action: () -> Void
  @State private var hover = false
  var body: some View {
    Button(action: action) {
      Image(systemName: isStarred ? "star.fill" : "star")
        .font(.system(size: 10, weight: .semibold))
        .foregroundStyle(isStarred ? Color.yellow : Color.white.opacity(hover ? 0.95 : 0.72))
        .frame(width: 21, height: 21)
        .background(
          Color.black.opacity(isStarred ? 0.62 : (hover ? 0.56 : 0.34)),
          in: Circle())
    }
    .buttonStyle(.plain)
    .padding(5)
    .onHover { hover = $0 }
    .help(isStarred ? "取消收藏" : "收藏到预设")
    .accessibilityLabel(isStarred ? "取消收藏" : "收藏到预设")
  }
}

struct Library: View {
  @ObservedObject var m: Studio
  let grid = Array(repeating: GridItem(.flexible(), spacing: 10), count: 2)
  @State var stockFamily = "全部"
  @State var query = ""
  @State var movieGroup = "银幕与字幕"
  @State var showEdges = false
  @State var recipesOnly = false
  var tabs: [Panel] {
    m.state.collage ? Panel.allCases : [.movie, .frames, .film, .badge, .looks, .presets]
  }
  var templates: [Template] {
    Templates.all.filter {
      $0.count == m.photos.count && $0.spec != nil
    }
  }
  var body: some View {
    VStack(spacing: 0) {
      HStack(spacing: 2) {
        ForEach(tabs, id: \.self) { tab in
          PanelButton(title: tab.rawValue, symbol: tab.icon, selected: m.panel == tab) {
            m.panel = tab
            if tab == .movie {
              m.selectedTab = 5
            } else if tab == .film {
              m.selectedTab = 3
            } else if tab == .badge {
              m.selectedTab = 4
            } else if tab == .looks {
              m.selectedTab = 1
            } else if tab != .presets {
              m.selectedTab = 0
            }
          }
        }
      }
      .padding(.horizontal, 8)
      .padding(.vertical, 7)
      Divider()
      Button {
        m.showFind = true
      } label: {
        HStack(spacing: 7) {
          Image(systemName: "magnifyingglass")
          Text("快速查找样式")
          Spacer()
          Text("⌘ K").font(.caption.monospaced()).padding(.horizontal, 5).padding(.vertical, 2)
            .background(side, in: RoundedRectangle(cornerRadius: 4))
        }.font(.system(size: 12)).foregroundStyle(muted).padding(.horizontal, 10).frame(height: 31)
          .background(field, in: RoundedRectangle(cornerRadius: 8)).contentShape(Rectangle())
      }.buttonStyle(.plain).padding(.horizontal, 12).padding(.top, 11).disabled(m.current == nil)
      ScrollView {
        VStack(alignment: .leading, spacing: 14) {
          switch m.panel {
          case .movie: movieList
          case .frames: frameList
          case .film: films
          case .badge: badges
          case .looks: lookList
          case .layout: layouts
          case .presets: presets
          }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 14)
      }
      .id(m.panel)
      Divider()
      Button {
        m.showPreset = true
      } label: {
        Label("保存为预设…", systemImage: "bookmark")
          .frame(maxWidth: .infinity)
      }
      .buttonStyle(.bordered)
      .controlSize(.regular)
      .padding(.horizontal, 12)
      .padding(.vertical, 10)
    }
    .frame(width: 268)
    .background(side)
  }

  @ViewBuilder var frameList: some View {
    if let url = m.style.overlay {
      HStack(spacing: 8) {
        Image(systemName: "photo.on.rectangle").foregroundStyle(accent)
        Text(URL(fileURLWithPath: url).lastPathComponent)
          .font(.system(size: 12))
          .lineLimit(1)
          .truncationMode(.middle)
        Spacer()
        Icon("xmark", "移除 PNG 边框") { m.set(\.overlay, nil) }
      }
      .padding(.horizontal, 10)
      .padding(.vertical, 6)
      .background(cardSurface, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
      Adjust("不透明度", m.bind(\.overlayOpacity), 0...100, "%", defaultValue: 100)
    } else {
      Button {
        m.importOverlay()
      } label: {
        Label("导入透明 PNG 相框…", systemImage: "plus.rectangle.on.rectangle")
          .font(.system(size: 12))
          .frame(maxWidth: .infinity)
      }
      .buttonStyle(.bordered)
      .controlSize(.small)
    }
    Picker("", selection: $recipesOnly) {
      Text("基础相框").tag(false)
      Text("精选套装").tag(true)
    }
    .labelsHidden()
    .pickerStyle(.segmented)
    if recipesOnly {
      ForEach(["Framer", "胶片手记", "展览与旅行"], id: \.self) { group in
        Text(group)
          .font(.system(size: 12, weight: .semibold))
          .foregroundStyle(muted)
        recipeList(Recipe.all.filter { $0.group == group })
      }
    } else {
      Text("相框样式").font(.system(size: 13, weight: .semibold))
      if let p = m.current {
        LazyVGrid(columns: grid, spacing: 12) {
          ForEach(Frame.allCases, id: \.self) { f in
            Tile(
              name: f.rawValue,
              chosen: f == m.style.frame && m.style.roll == nil && m.style.cinema == nil,
              action: {
                m.change { $0.style.use(f) }
                m.selectedTab = 0
              }
            ) {
              Mini(p: p, frame: f)
            }
          }
        }
      } else {
        Text("导入照片后预览相框").font(.callout).foregroundStyle(muted)
      }
    }
  }

  @ViewBuilder func recipeList(_ recipes: [Recipe]) -> some View {
    if let p = m.current {
      LazyVGrid(columns: grid, spacing: 12) {
        ForEach(recipes) { r in
          Tile(
            name: r.id,
            chosen: m.style.frame == r.style.frame && m.style.stock == r.style.stock
              && m.style.margin == r.style.margin && m.style.paper == r.style.paper,
            action: {
              m.applyRecipe(r)
            }
          ) { Mini(p: p, recipe: r) }.overlay(alignment: .topTrailing) { star("r:" + r.id) }
        }
      }
    }
  }

  func star(_ key: String) -> some View {
    StarButton(isStarred: m.stars.contains(key)) { m.favorite(key) }
  }

  @ViewBuilder func filmList(_ stocks: [Stock]) -> some View {
    if let p = m.current {
      LazyVGrid(columns: grid, spacing: 12) {
        ForEach(stocks) { stock in
          Tile(
            name: stock.name, chosen: m.style.stock == stock.id,
            action: {
              m.change { v in
                v.style.stock = stock.id
                v.style.look = .natural
                v.style.lut = nil
                v.style.grain = stock.grain
              }
              m.selectedTab = 1
            }
          ) { Mini(p: p, stock: stock) }.overlay(alignment: .topTrailing) { star("s:" + stock.id) }
            .help(stock.brand + " · " + stock.name)
        }
      }
    }
  }

  var filtered: [Stock] {
    Stock.all.filter { stock in
      (stockFamily == "全部" || stock.family == stockFamily)
        && (query.isEmpty
          || (stock.brand + " " + stock.name + " " + stock.family).localizedCaseInsensitiveContains(
            query))
    }
  }

  @ViewBuilder var lookList: some View {
    Button {
      m.importLUT()
    } label: {
      Label("导入 .cube LUT…", systemImage: "plus")
        .frame(maxWidth: .infinity)
    }
    .buttonStyle(.bordered)
    .controlSize(.small)
    if let url = m.style.lut {
      HStack(spacing: 8) {
        Image(systemName: "cube").foregroundStyle(accent)
        Text(URL(fileURLWithPath: url).lastPathComponent)
          .font(.system(size: 12))
          .lineLimit(1)
          .truncationMode(.middle)
        Spacer()
        Icon("xmark", "移除 LUT") { m.set(\.lut, nil) }
      }
      .padding(.horizontal, 10)
      .padding(.vertical, 6)
      .background(accent.opacity(0.12), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
    }
    SearchBar(placeholder: "搜索胶卷或品牌", text: $query)
    Picker("", selection: $stockFamily) {
      ForEach(["全部", "负片", "正片", "电影", "黑白", "特殊", "基础滤镜"], id: \.self) { Text($0).tag($0) }
    }
    .labelsHidden()
    .frame(maxWidth: .infinity)
    if stockFamily != "基础滤镜" {
      HStack {
        Text("胶片滤镜 · \(filtered.count)").font(.system(size: 13, weight: .semibold))
        Spacer()
        Button("还原原片") {
          m.change {
            $0.style.resetColor()
            $0.style.lut = nil
          }
        }
        .buttonStyle(.plain)
        .font(.system(size: 11.5, weight: .medium))
        .foregroundStyle(accent)
      }
      if filtered.isEmpty { Text("没有匹配的胶卷").font(.callout).foregroundStyle(muted) }
      filmList(filtered)
    }
    if (stockFamily == "基础滤镜" || stockFamily == "全部") && query.isEmpty, let p = m.current {
      Text("基础滤镜").font(.system(size: 13, weight: .semibold))
      LazyVGrid(columns: grid, spacing: 12) {
        ForEach(Look.allCases, id: \.self) { look in
          Tile(
            name: look.rawValue,
            chosen: look == m.style.look && m.style.lut == nil && m.style.stock == nil,
            action: {
              m.change {
                $0.style.stock = nil
                $0.style.grain = 0
                $0.style.look = look
                $0.style.lut = nil
              }
            }
          ) { Mini(p: p, look: look) }
        }
      }
    }
  }

  var sampleBox: CGRect { CGRect(x: 0, y: 0, width: 70, height: 49) }
  func templateRects(_ t: Template) -> [CGRect] {
    var c = Collage()
    c.apply(t)
    let g = LayoutGeometry(c.layout, in: sampleBox, spacing: 2.3)
    return g.order.compactMap { g.cells[$0] }
  }

  @ViewBuilder var layouts: some View {
    if m.photos.count < 2 {
      if m.photos.count == 1 {
        Text("单张造型").font(.system(size: 13, weight: .semibold))
        Button("还原矩形") { m.set(\.template, nil) }
          .buttonStyle(.bordered)
          .controlSize(.small)
        templateList
      }
      Text("再导入一张照片开始拼图").font(.callout).foregroundStyle(muted)
      Button("添加照片…") { m.pick() }
        .buttonStyle(.borderedProminent)
        .controlSize(.small)
    } else {
      Button {
        m.useFilm(m.style.roll?.gauge ?? .thirtyFive, strip: .row)
      } label: {
        Label("连续胶片条", systemImage: "film")
          .frame(maxWidth: .infinity)
      }
      .buttonStyle(.bordered)
      .controlSize(.small)
      Text("拼图布局").font(.system(size: 13, weight: .semibold))
      LazyVGrid(columns: grid, spacing: 12) {
        ForEach(Layout.allCases, id: \.self) { l in
          Tile(
            name: l.rawValue, chosen: m.style.layout == l && m.style.template == nil,
            action: {
              m.change {
                $0.style.roll?.strip = .one
                $0.style.cinema?.stacked = false
                $0.style.layout = l
                $0.style.template = nil
                if l == .smart { $0.style.seed &+= 1 }
              }
            }
          ) {
            if l == .smart || l == .free {
              Image(systemName: l == .smart ? "wand.and.stars" : "square.stack.3d.up")
                .font(.system(size: 24))
                .foregroundStyle(Color.primary.opacity(0.82))
            } else {
              SchemeTile(rects: Board.layout(min(m.photos.count, 6), l, sampleBox, 2.4, 0.6))
            }
          }
        }
      }
      templateList
    }
  }

  @ViewBuilder var templateList: some View {
    if !templates.isEmpty {
      Text("更多模板 · \(m.photos.count) 张").font(.system(size: 13, weight: .semibold))
      LazyVGrid(columns: grid, spacing: 12) {
        ForEach(templates) { t in
          Tile(
            name: "样式 \((templates.firstIndex(of:t) ?? 0)+1)", chosen: m.style.template == t.id,
            action: {
              m.change {
                $0.style.roll?.strip = .one
                $0.style.cinema?.stacked = false
                $0.style.layout = .auto
                $0.style.template = t.id
              }
            }
          ) { TemplatePreview(template: t) }
        }
      }
    }
  }

  @ViewBuilder var presets: some View {
    if !m.stars.isEmpty {
      Text("我的收藏").font(.system(size: 13, weight: .semibold))
      movieTiles(MovieKind.allCases.filter { m.stars.contains("movie:" + $0.rawValue) })
      filmTiles(Gauge.allCases.filter { m.stars.contains("film:" + $0.rawValue) })
      badgeTiles(BadgeKind.allCases.filter { m.stars.contains("badge:" + $0.rawValue) })
      recipeList(Recipe.all.filter { m.stars.contains("r:" + $0.id) })
      filmList(Stock.all.filter { m.stars.contains("s:" + $0.id) })
    }
    Text(m.presets.isEmpty ? "暂无预设" : "我的预设")
      .font(.headline)
    ForEach(m.presets) { p in
      HStack(spacing: 6) {
        Button {
          m.apply(p)
        } label: {
          VStack(alignment: .leading, spacing: 4) {
            Text(p.name)
              .font(.system(size: 12.5, weight: .semibold))
              .foregroundStyle(Color.primary)
            if let cam = p.camera {
              Text(cam)
                .font(.caption2)
                .foregroundStyle(accent)
            }
            Text(
              (p.style.cinema?.kind.rawValue ?? p.style.roll?.gauge.rawValue
                ?? p.style.frame.rawValue) + " · "
                + (Stock.find(p.style.stock)?.name ?? p.style.look.rawValue)
            )
            .font(.caption)
            .foregroundStyle(muted)
          }
          .frame(maxWidth: .infinity, alignment: .leading)
          .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        Icon(p.camera == nil ? "camera" : "camera.fill", "绑定或取消当前相机，供批量导出使用") { m.bindCamera(p) }
        Icon("trash", "删除预设") {
          m.presets.removeAll { $0.id == p.id }
          m.savePresets()
        }
      }
      .padding(10)
      .background(cardSurface, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
      .overlay(
        RoundedRectangle(cornerRadius: 10, style: .continuous)
          .strokeBorder(rule.opacity(0.5), lineWidth: 0.75))
    }
  }
}

extension Studio {
  func applyRecipe(_ r: Recipe) {
    change { v in
      var style = r.style
      style.layout = v.style.layout
      style.template = v.style.template
      style.gap = v.style.gap
      style.split = v.style.split
      style.seed = v.style.seed
      style.badge = v.style.badge
      style.watermark = v.style.watermark
      style.title = v.style.title
      style.detail = v.style.detail
      style.stamp = v.style.stamp
      v.style = style
    }
  }
}
