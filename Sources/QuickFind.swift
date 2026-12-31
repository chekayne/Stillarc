import SwiftUI

// These previews depend only on the unedited thumbnail and a library entry.
enum TileCache {
  static let images: NSCache<NSString, CGImage> = {
    let cache = NSCache<NSString, CGImage>()
    cache.totalCostLimit = 32_000_000
    cache.countLimit = 180
    return cache
  }()
  static func load(_ id: String, draw: @escaping @Sendable () -> CGImage?) async -> CGImage? {
    if let image = images.object(forKey: id as NSString) { return image }
    guard !Task.isCancelled else { return nil }
    let task = Task.detached(priority: .utility) { () -> CGImage? in
      guard !Task.isCancelled, let image = autoreleasepool(invoking: draw) else { return nil }
      images.setObject(image, forKey: id as NSString, cost: image.bytesPerRow * image.height)
      return image
    }
    return await withTaskCancellationHandler(
      operation: { await task.value }, onCancel: { task.cancel() })
  }
}

struct LibraryChoice: Identifiable {
  enum Source {
    case edge(Stock, Gauge)
    case recipe(Recipe)
    case movie(MovieKind)
    case roll(Gauge)
    case mark(BadgeKind)
    case frame(Frame)
    case stock(Stock)
    case look(Look)
    case preset(Preset)
  }
  let title: String, group: Panel, source: Source
  var aliases = ""
  var id: String {
    if case .preset(let p) = source { return p.id.uuidString }
    if case .edge(let stock, let gauge) = source { return "edge" + stock.id + gauge.rawValue }
    if case .recipe(let v) = source { return "recipe" + v.id }
    return group.rawValue + title
  }
  static let entries: [Self] = {
    var a = [Self]()
    for v in MovieKind.allCases {
      a.append(
        Self(
          title: v.rawValue, group: .movie, source: .movie(v),
          aliases: v.group + " " + v.defaults.rawValue + " 电影相框"))
    }
    for v in Gauge.allCases {
      a.append(Self(title: v.rawValue, group: .film, source: .roll(v), aliases: v.group + " 胶片 边框"))
    }
    for v in BadgeKind.allCases {
      a.append(
        Self(title: v.rawValue, group: .badge, source: .mark(v), aliases: v.group + " 摄影 EXIF"))
    }
    for v in Frame.allCases { a.append(Self(title: v.rawValue, group: .frames, source: .frame(v))) }
    for v in Stock.all {
      a.append(
        Self(
          title: v.name, group: .looks, source: .stock(v),
          aliases: v.brand + " " + v.family + " " + v.id))
    }
    for v in Look.allCases {
      a.append(Self(title: v.rawValue, group: .looks, source: .look(v), aliases: "滤镜"))
    }
    for v in Recipe.all {
      a.append(Self(title: v.id, group: .frames, source: .recipe(v), aliases: v.group + " 套装"))
    }
    for g in EdgeLibrary.groups {
      for v in Stock.all where EdgeRecord.get(v.id, g) != nil {
        a.append(
          Self(
            title: v.name + " · " + g.rawValue, group: .film, source: .edge(v, g),
            aliases: "片边 边码 " + v.brand))
      }
    }
    return a
  }()
  static func matches(_ text: String, _ presets: [Preset]) -> [Self] {
    let terms = text.lowercased().split(whereSeparator: { $0.isWhitespace })
    let all = presets.map { Self(title: $0.name, group: .presets, source: .preset($0)) } + entries
    if terms.isEmpty { return all }
    return all.filter { item in
      let words = (item.title + " " + item.group.rawValue + " " + item.aliases).lowercased()
      return terms.allSatisfy { words.contains($0) }
    }
  }
  @ViewBuilder func preview(_ p: Photo) -> some View {
    switch source {
    case .recipe(let v): Mini(p: p, recipe: v)
    case .edge(let v, let g): EdgePreview(stock: v, gauge: g)
    case .movie(let v): MoviePreview(photo: p, kind: v)
    case .roll(let v): ContactPreview(photo: p, gauge: v)
    case .mark(let v): ContactPreview(photo: p, kind: v)
    case .frame(let v): Mini(p: p, frame: v)
    case .stock(let v): Mini(p: p, stock: v)
    case .look(let v): Mini(p: p, look: v)
    case .preset: Image(systemName: "bookmark.fill").foregroundStyle(accent)
    }
  }
  func apply(_ m: Studio) {
    m.showFind = false
    m.compare = false
    switch source {
    case .recipe(let v):
      m.applyRecipe(v)
      m.selectedTab = 0
    case .edge(let v, let g): m.chooseEdge(v, gauge: g, sync: false)
    case .movie(let v): m.useMovie(v)
    case .roll(let v): m.useFilm(v)
    case .mark(let v): m.useMark(v)
    case .frame(let v):
      m.change { $0.style.use(v) }
      m.selectedTab = 0
    case .stock(let v):
      m.change {
        $0.style.stock = v.id
        $0.style.lut = nil
        $0.style.look = .natural
        $0.style.grain = v.grain
      }
      m.selectedTab = 1
    case .look(let v):
      m.change {
        $0.style.stock = nil
        $0.style.lut = nil
        $0.style.look = v
        $0.style.grain = 0
      }
      m.selectedTab = 1
    case .preset(let p): m.apply(p)
    }
    if group != .presets { m.panel = group }
  }
}

struct QuickFind: View {
  @ObservedObject var m: Studio
  @State private var query = ""
  @State private var selection = 0
  @FocusState private var focused: Bool
  var body: some View {
    let hits = LibraryChoice.matches(query, m.presets)
    VStack(spacing: 0) {
      HStack(spacing: 10) {
        Image(systemName: "magnifyingglass").foregroundStyle(muted)
        TextField("搜索电影、相框、胶卷、水印、调色和我的预设", text: $query)
          .textFieldStyle(.plain).font(.system(size: 15)).focused($focused)
          .onSubmit { if hits.indices.contains(selection) { hits[selection].apply(m) } }
          .onKeyPress(.downArrow) {
            selection = min(max(0, hits.count - 1), selection + 1)
            return .handled
          }
          .onKeyPress(.upArrow) {
            selection = max(0, selection - 1)
            return .handled
          }
          .onChange(of: query) { _, _ in selection = 0 }
        Button("取消") { m.showFind = false }.keyboardShortcut(.cancelAction).buttonStyle(.plain)
          .foregroundStyle(muted)
      }.padding(18)
      Divider()
      ScrollViewReader { proxy in
        ScrollView {
          LazyVStack(spacing: 3) {
            if hits.isEmpty { ContentUnavailableView.search(text: query).padding(.top, 64) }
            if let p = m.current {
              ForEach(Array(hits.enumerated()), id: \.element.id) { i, item in
                Button {
                  item.apply(m)
                } label: {
                  HStack(spacing: 12) {
                    item.preview(p).frame(width: 74, height: 42).background(
                      Color.black.opacity(0.12), in: RoundedRectangle(cornerRadius: 5)
                    ).clipped()
                    Text(item.title).fontWeight(.medium)
                    Spacer()
                    Text(item.group.rawValue).foregroundStyle(muted).font(.caption)
                    Image(systemName: "return").opacity(i == selection ? 1 : 0).foregroundStyle(
                      accent)
                  }.padding(.horizontal, 10).padding(.vertical, 5).background(
                    i == selection ? accent.opacity(0.16) : .clear,
                    in: RoundedRectangle(cornerRadius: 8)
                  ).contentShape(Rectangle())
                }.buttonStyle(.plain).id(i)
              }
            }
          }.padding(8)
        }.onChange(of: selection) { _, i in proxy.scrollTo(i) }
          .onChange(of: query) { _, _ in proxy.scrollTo(0, anchor: .top) }
      }
      Divider()
      HStack {
        Text("\(hits.count) 项")
        Spacer()
        Text("↑ ↓ 选择     ↩ 应用     esc 取消")
      }.font(.caption).foregroundStyle(muted).padding(12)
    }.frame(width: 510, height: 470).onAppear { focused = true }
  }
}
