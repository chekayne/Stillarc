import SwiftUI
import UniformTypeIdentifiers

extension Studio {
  func roll<T>(_ k: WritableKeyPath<Roll, T>) -> Binding<T> {
    Binding(
      get: { (self.style.roll ?? Roll(.thirtyFive))[keyPath: k] },
      set: { v in
        self.change(String(describing: k)) { $0.style.roll?[keyPath: k] = v }
      })
  }
  func mark<T>(_ k: WritableKeyPath<Badge, T>) -> Binding<T> {
    Binding(
      get: { (self.style.badge ?? Badge(.classic))[keyPath: k] },
      set: { v in
        self.change(String(describing: k)) { $0.style.badge?[keyPath: k] = v }
      })
  }
  func finish<T>(_ k: WritableKeyPath<Finishing, T>) -> Binding<T> {
    Binding(
      get: { (self.style.adjustment ?? Finishing())[keyPath: k] },
      set: { v in
        self.change(String(describing: k)) { st in
          var f = st.style.adjustment ?? Finishing()
          f[keyPath: k] = v
          st.style.adjustment = f
        }
      })
  }
  func useFilm(_ kind: Gauge, strip: Strip? = nil) {
    change { st in
      let old = st.style.roll
      var r = Roll(kind)
      r.stock = old?.stock
      r.strip = strip ?? old?.strip ?? .one
      r.number = old?.number ?? 1
      r.advance = old?.advance ?? true
      r.name = old?.name ?? ""
      r.dust = old?.dust ?? 0
      r.scratch = old?.scratch ?? 0
      r.fit = old?.fit ?? false
      r.orientation = old?.orientation ?? .auto
      st.style.use(.plain)
      st.style.roll = r
      st.style.radius = 0
      st.style.paper = "19181A"
      st.style.ratio = .auto
      if strip != nil { st.style.gap = 0 }
    }
    panel = .film
    selectedTab = 3
  }
  func useMark(_ kind: BadgeKind) {
    change { v in
      if var b = v.style.badge {
        b.switchTo(kind)
        v.style.badge = b
      } else {
        v.style.badge = Badge(kind)
      }
    }
    panel = .badge
    selectedTab = 4
  }
  func importLogo() {
    let picker = NSOpenPanel()
    picker.allowedContentTypes = [.png, .jpeg, .tiff, .heic]
    picker.prompt = "载入水印"
    guard picker.runModal() == .OK, let url = picker.url else { return }
    guard Photo.read(url) != nil else {
      error = "无法读取这张图片。"
      return
    }
    change { $0.style.badge?.logo = url.path }
  }
}
extension Binding where Value == String {
  var color: Binding<Color> {
    Binding<Color>(
      get: { Color(self.wrappedValue) }, set: { self.wrappedValue = NSColor($0).rgbHex })
  }
}
struct ContactPreview: View {
  let photo: Photo
  var gauge: Gauge?
  var kind: BadgeKind?
  @State var cg: CGImage?
  var body: some View {
    ZStack {
      if let cg {
        picture(cg).resizable().scaledToFit().shadow(color: .black.opacity(0.44), radius: 3, y: 2)
          .padding(6)
      } else {
        ProgressView().controlSize(.small)
      }
    }.task(id: photo.id.uuidString + (gauge?.rawValue ?? kind?.rawValue ?? "")) {
      let cacheKey =
        photo.id.uuidString
        + (gauge.map { "film:" + $0.rawValue } ?? "badge:" + (kind?.rawValue ?? ""))
      let image = await TileCache.load(cacheKey) { () -> CGImage? in
        var style = Style()
        var p = photo
        p.pos = Placement()
        style.use(.plain)
        if let gauge { style.roll = Roll(gauge) }
        if let kind {
          style.badge = Badge(kind)
          if p.metadata.camera.isEmpty { p.metadata = Metadata([:], [:], 0) }
          style.badge?.author = "Stillarc"
        }
        guard let image = try? Render.paint([p], style, 340, preview: true) else { return nil }
        if let kind, !kind.vertical && ![BadgeKind.repeatMark, .corner].contains(kind) {
          let h = min(image.height, Int(Double(image.width) * 0.30))
          let top = kind == .top || kind == .headline
          return image.cropping(
            to: CGRect(x: 0, y: top ? 0 : image.height - h, width: image.width, height: h))
        }
        return image
      }
      if !Task.isCancelled { cg = image }
    }
  }
}
extension Library {
  @ViewBuilder func filmTiles(_ list: [Gauge]) -> some View {
    if let p = m.current {
      LazyVGrid(columns: grid, spacing: 14) {
        ForEach(list, id: \.self) { g in
          Tile(name: g.rawValue, chosen: m.style.roll?.gauge == g, action: { m.useFilm(g) }) {
            ContactPreview(photo: p, gauge: g)
          }
          .overlay(alignment: .topTrailing) { star("film:" + g.rawValue) }
        }
      }
    }
  }
  @ViewBuilder func badgeTiles(_ list: [BadgeKind]) -> some View {
    if let p = m.current {
      LazyVGrid(columns: [GridItem(.flexible())], spacing: 14) {
        ForEach(list, id: \.self) { kind in
          Tile(
            name: kind.rawValue, chosen: m.style.badge?.kind == kind, action: { m.useMark(kind) }
          ) { ContactPreview(photo: p, kind: kind) }
          .overlay(alignment: .topTrailing) { star("badge:" + kind.rawValue) }
        }
      }
    }
  }
  @ViewBuilder var films: some View {
    HStack {
      Text("胶片边框").font(.system(size: 13, weight: .semibold))
      Spacer()
      if m.style.roll != nil {
        Button("移除") { m.change { $0.style.use(.plain) } }
          .buttonStyle(.plain)
          .font(.system(size: 11.5, weight: .medium))
          .foregroundStyle(accent)
      }
    }
    if m.current == nil {
      Button("导入照片…") { m.pick() }
        .buttonStyle(.borderedProminent)
        .controlSize(.small)
    } else {
      Picker("浏览", selection: $showEdges) {
        Text("画幅").tag(false)
        Text("片边库").tag(true)
      }.labelsHidden().pickerStyle(.segmented)
      if showEdges {
        EdgeLibrary(m: m)
      } else {
        ForEach(["135 胶卷", "中大画幅与暗房", "电影胶片", "即影与相纸"], id: \.self) { group in
          Text(group).foregroundStyle(muted).font(.system(size: 12, weight: .medium))
          filmTiles(Gauge.allCases.filter { $0.group == group })
        }
      }
    }
  }
  @ViewBuilder var badges: some View {
    HStack {
      Text("摄影水印").font(.system(size: 13, weight: .semibold))
      Spacer()
      if m.style.badge != nil {
        Button("移除") { m.set(\.badge, nil) }
          .buttonStyle(.plain)
          .font(.system(size: 11.5, weight: .medium))
          .foregroundStyle(accent)
      }
    }
    if m.current == nil {
      Button("导入照片…") { m.pick() }
        .buttonStyle(.borderedProminent)
        .controlSize(.small)
    } else {
      ForEach(["相机铭牌", "摄影排版", "画面内"], id: \.self) { group in
        Text(group).foregroundStyle(muted).font(.system(size: 12, weight: .medium))
        badgeTiles(BadgeKind.allCases.filter { $0.group == group })
      }
    }
  }
}
struct RollControls: View {
  @ObservedObject var m: Studio
  let r: Roll
  var body: some View {
    Group {
      InspectorSection(
        "胶片规格", icon: "film",
        trailing: {
          Button("移除") { m.change { $0.style.use(.plain) } }
            .buttonStyle(.plain)
            .font(.system(size: 11))
            .foregroundStyle(accent)
        }
      ) {
        Text(r.gauge.rawValue).font(.system(size: 13, weight: .semibold))
        if m.state.collage && m.photos.count > 1 {
          Picker("拼接", selection: m.roll(\.strip)) {
            ForEach(Strip.allCases, id: \.self) { v in Text(v.rawValue).tag(v) }
          }
          if r.strip == .sheet { Stepper("每行 \(r.columns) 张", value: m.roll(\.columns), in: 1...8) }
          Adjust("间距", m.bind(\.gap), 0...8, "%", defaultValue: 0)
        }
        Picker("片边方向", selection: m.roll(\.orientation)) {
          ForEach(Transport.allCases, id: \.self) { v in Text(v.rawValue).tag(v) }
        }
        Toggle("完整显示照片", isOn: m.roll(\.fit))
        if [Gauge.thirtyFive, .cine, .full, .roll].contains(r.gauge) {
          Stepper("全景跨幅  \(r.span) 格", value: m.roll(\.span), in: 1...4)
        }
      }
      InspectorSection("片边印字", icon: "text.justify.left") {
        if !r.gauge.paper {
          Picker("胶卷", selection: m.roll(\.stock)) {
            Text("跟随调色").tag(nil as String?)
            ForEach(Stock.all) { v in Text(v.name).tag(Optional(v.id)) }
          }
          let id = r.stockID(m.style)
          let entry = EdgeRecord.get(id, r.gauge)
          Text(
            (Stock.find(id)?.name ?? "") + "  ·  "
              + (entry != nil && r.gauge != .half && r.name.isEmpty ? "原始边码" : "通用排字")
          ).font(.caption).foregroundStyle(muted)
          Button("同步这款胶卷的色调") {
            m.change {
              $0.style.stock = id
              $0.style.lut = nil
              $0.style.look = .natural
              $0.style.grain = Stock.find(id)?.grain ?? 0
            }
          }
          .buttonStyle(.bordered)
          Stepper("起始编号  " + String(format: "%02d", r.number), value: m.roll(\.number), in: 0...38)
          Toggle("批量与连卷自动递增", isOn: m.roll(\.advance))
          if entry?.dx != nil && r.gauge.code == "35mm" && r.gauge != .half && r.name.isEmpty {
            Toggle("DX 条码", isOn: m.roll(\.barcode))
          }
          if r.gauge.code == "35mm" || r.gauge.isCine { Toggle("显示齿孔", isOn: m.roll(\.holes)) }
          Toggle("负片反相", isOn: m.roll(\.invert))
        }
        Toggle("显示片边文字", isOn: m.roll(\.text))
        if r.text {
          TextField(r.gauge.paper ? "底部题字" : "自定义片名，留空用胶卷数据", text: m.roll(\.name))
            .textFieldStyle(.roundedBorder)
        }
        HStack {
          ColorPicker("片基", selection: m.roll(\.base).color, supportsOpacity: false)
          Spacer()
          ColorPicker("印字", selection: m.roll(\.ink).color, supportsOpacity: false)
          Spacer()
          ColorPicker("齿孔", selection: m.roll(\.light).color, supportsOpacity: false)
        }.font(.caption)
      }
      InspectorSection("暗房效果", icon: "wand.and.stars") {
        Adjust("毛边", m.roll(\.wear), defaultValue: r.gauge == .emulsion ? 75 : 0)
        Adjust("灰尘", m.roll(\.dust), defaultValue: 0)
        Adjust("划痕", m.roll(\.scratch), defaultValue: 0)
        Adjust("漏光", m.bind(\.leak), defaultValue: 0)
        Adjust("颗粒", m.bind(\.grain), defaultValue: 0)
        Adjust("外留白", m.bind(\.margin), 0...24, "%", defaultValue: 0)
      }
    }.toggleStyle(.switch).controlSize(.small)
  }
}
struct MarkControls: View {
  @ObservedObject var m: Studio
  let b: Badge
  @State var section = 0
  @State var editLine = 0
  private var keys: [WritableKeyPath<Badge, String>] { [\.line1, \.line2, \.line3, \.line4] }
  var body: some View {
    Group {
      HStack {
        Text(b.kind.rawValue).font(.system(size: 13, weight: .semibold))
        Spacer()
        Button("移除水印") { m.set(\.badge, nil) }
          .buttonStyle(.plain)
          .font(.system(size: 11.5, weight: .medium))
          .foregroundStyle(accent)
      }
      Picker("", selection: $section) {
        Text("内容").tag(0)
        Text("样式").tag(1)
        Text("模板").tag(2)
      }.labelsHidden().pickerStyle(.segmented)
      if section == 0 { content }
      if section == 1 { styles }
      if section == 2 { templates }
    }.controlSize(.small).textFieldStyle(.roundedBorder).toggleStyle(.switch)
  }
  @ViewBuilder var content: some View {
    if let p = m.current {
      let ex = p.metadata
      InspectorSection("标识与信息", icon: "camera.aperture") {
        if p.demo != nil { Text("示例参数仅用于预览").font(.caption).foregroundStyle(muted) }
        if ![BadgeKind.signature, .stamp, .captionInner, .corner].contains(b.kind) {
          if b.logo == nil && b.showBrand {
            Picker(
              "内置标志",
              selection: Binding(
                get: { b.markFile ?? "" }, set: { m.mark(\.markFile).wrappedValue = $0 })
            ) {
              let db = BrandMarks.library
              let matched = db.auto(b.values(p))?.name ?? "文字"
              Text(b.kind.automatic ? "自动 · " + matched : "模板默认").tag("")
              Text("仅文字").tag("-")
              Divider()
              ForEach(db.logos) { brand in
                ForEach(brand.variants) { v in
                  Text(brand.name + (brand.variants.count > 1 ? " · " + v.title : "")).tag(v.file)
                }
              }
            }
          }
          HStack {
            Button(b.logo == nil ? "导入 Logo 或签名图片" : "更换 Logo") { m.importLogo() }
              .buttonStyle(.bordered)
            if b.logo != nil {
              Button("移除") { m.mark(\.logo).wrappedValue = nil }
                .buttonStyle(.bordered)
            }
          }
          if let logo = b.logo {
            Text(URL(fileURLWithPath: logo).lastPathComponent)
              .lineLimit(1)
              .truncationMode(.middle)
              .font(.caption)
              .foregroundStyle(muted)
          }
        }
        if b.kind != .logo && b.kind != .stamp {
          fieldRow("摄影师", \.author, ex.artist)
          fieldRow("地点", \.place, "手动填写")
        }
        if b.kind != .stamp {
          fieldRow("品牌", \.brand, ex.brand)
          fieldRow("机型", \.model, ex.camera)
          fieldRow("镜头", \.lens, ex.lens)
          fieldRow("胶卷", \.film, Stock.find(m.style.stock)?.name ?? "")
        }
      }
      if b.kind != .stamp {
        InspectorSection("拍摄参数", icon: "camera.metering.center.weighted") {
          HStack {
            fieldRow("焦距", \.focal, ex.focal)
            fieldRow("光圈", \.aperture, ex.aperture)
          }
          HStack {
            fieldRow("快门", \.shutter, ex.shutter)
            fieldRow("ISO", \.iso, ex.iso)
          }
        }
      }
      InspectorSection("日期与可见项", icon: "calendar") {
        fieldRow("日期", \.date, ex.date)
        fieldRow("时间", \.time, ex.time)
        Text("留空沿用原片信息，手动输入的内容会应用到整批照片。")
          .font(.caption)
          .foregroundStyle(muted)
          .fixedSize(horizontal: false, vertical: true)
        LazyVGrid(
          columns: [GridItem(.flexible()), GridItem(.flexible())], alignment: .leading, spacing: 8
        ) {
          Toggle("品牌", isOn: m.mark(\.showBrand))
          Toggle("机型", isOn: m.mark(\.showCamera))
          Toggle("镜头", isOn: m.mark(\.showLens))
          Toggle("参数", isOn: m.mark(\.showShot))
          Toggle("日期", isOn: m.mark(\.showDate))
          Toggle("时间", isOn: m.mark(\.showTime))
          Toggle("作者", isOn: m.mark(\.showAuthor))
        }
      }
    }
  }
  func fieldRow(_ name: String, _ key: WritableKeyPath<Badge, String>, _ placeholder: String)
    -> some View
  {
    HStack(spacing: 6) {
      Text(name).font(.system(size: 11.5)).foregroundStyle(muted).frame(
        minWidth: 28, alignment: .leading)
      TextField(placeholder.isEmpty ? "—" : placeholder, text: m.mark(key)).accessibilityLabel(name)
    }
  }
  @ViewBuilder var styles: some View {
    InspectorSection("外观与排版", icon: "paintbrush") {
      Picker("字体", selection: m.mark(\.font)) {
        Text("模板默认").tag("")
        ForEach(NSFontManager.shared.availableFontFamilies.sorted(), id: \.self) { face in
          Text(face).tag(face)
        }
      }
      ColorPicker("文字颜色", selection: m.mark(\.color).color, supportsOpacity: false)
      if (!b.kind.inside && b.kind != .palette) || b.kind == .glass {
        ColorPicker("底色", selection: m.mark(\.background).color, supportsOpacity: false)
      }
      if [.red, .blue, .yellow, .folio, .gold].contains(b.kind) {
        ColorPicker("强调色", selection: m.mark(\.accent).color, supportsOpacity: false)
      }
      Adjust("大小", m.mark(\.scale), 40...220, "%", defaultValue: 100)
      Adjust("不透明度", m.mark(\.opacity), 0...100, "%", defaultValue: 100)
      if !b.kind.inside {
        Adjust(b.kind.vertical ? "栏宽" : "栏高", m.mark(\.height), 6...26, "%", defaultValue: 12)
        Adjust("内边距", m.mark(\.padding), 0...20, "%", defaultValue: 4)
        Adjust("标志", m.mark(\.logoScale), 20...200, "%", defaultValue: 100)
      }
    }
    if b.kind.inside {
      InspectorSection("位置与角度", icon: "move.3d") {
        if b.kind.movable {
          Text("也可在预览中直接拖动水印").font(.caption).foregroundStyle(muted)
          LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 3), spacing: 5) {
            ForEach(0..<9, id: \.self) { i in
              Button {
                m.change {
                  $0.style.badge?.x = Double(i % 3) * 47 + 3
                  $0.style.badge?.y = Double(i / 3) * 47 + 3
                }
              } label: {
                Image(systemName: "circle.fill").font(.system(size: 6)).frame(maxWidth: .infinity)
                  .frame(height: 22).foregroundStyle(
                    abs(b.x - Double(i % 3) * 47 - 3) < 1 && abs(b.y - Double(i / 3) * 47 - 3) < 1
                      ? accent : muted
                  ).background(field, in: RoundedRectangle(cornerRadius: 5, style: .continuous))
                  .contentShape(Rectangle())
              }.buttonStyle(.plain)
            }
          }
          Adjust("横向", m.mark(\.x), 0...100, "%", defaultValue: 97)
          Adjust("纵向", m.mark(\.y), 0...100, "%", defaultValue: 96)
        }
        if b.kind == .corner {
          Adjust("内边距", m.mark(\.padding), 0...20, "%", defaultValue: 4)
        } else {
          Adjust("角度", m.mark(\.angle), -180...180, "°", defaultValue: 0)
        }
        Toggle("文字阴影", isOn: m.mark(\.shadow))
        if m.state.collage { Toggle("每张分别加水印", isOn: m.mark(\.perCell)) }
      }
    }
  }
  @ViewBuilder var templates: some View {
    let total =
      b.kind == .logo
      ? 0
      : [BadgeKind.captionInner, .stamp, .signature, .repeatMark].contains(b.kind)
        ? 1
        : [BadgeKind.headline, .brandCenter, .center, .glass, .overlay, .outline].contains(b.kind)
          ? 2 : 4
    InspectorSection("自定义模板行", icon: "chevron.left.forwardslash.chevron.right") {
      if total == 0 {
        Text("纯 Logo 模板使用「内容」中的图片。").font(.callout).foregroundStyle(muted)
      } else {
        Text("选择一行，点击下方字段追加。留空使用默认排版。").font(.caption).foregroundStyle(muted).fixedSize(
          horizontal: false, vertical: true)
        ForEach(0..<total, id: \.self) { i in
          HStack {
            Button {
              editLine = i
            } label: {
              Image(systemName: editLine == i ? "largecircle.fill.circle" : "circle")
                .foregroundStyle(editLine == i ? accent : muted)
            }.buttonStyle(.plain)
            TextField(["主标题", "第二行", "右侧标题", "右侧第二行"][i], text: m.mark(keys[i]), axis: .vertical)
              .lineLimit(1...4).onTapGesture { editLine = i }
          }
        }
        LazyVGrid(
          columns: Array(repeating: GridItem(.flexible(), spacing: 5), count: 3), spacing: 5
        ) {
          ForEach(
            [
              ("机型", "camera"), ("品牌", "make"), ("镜头", "lens"), ("焦距", "focal"), ("光圈", "aperture"),
              ("快门", "shutter"), ("ISO", "iso"), ("曝光补偿", "ev"), ("等效焦距", "equiv"), ("日期", "date"),
              ("时间", "time"), ("参数组", "params"), ("作者", "author"), ("胶卷", "film"), ("文件名", "file"),
              ("序号", "index"), ("版权", "copyright"), ("月份", "mon"),
            ], id: \.1
          ) { item in
            Button(item.0) {
              let value = m.mark(keys[min(editLine, total - 1)])
              value.wrappedValue += (value.wrappedValue.isEmpty ? "" : "  ") + "{{" + item.1 + "}}"
            }
            .buttonStyle(.bordered)
          }
        }
        Button("还原模板文字") {
          m.change {
            $0.style.badge?.line1 = ""
            $0.style.badge?.line2 = ""
            $0.style.badge?.line3 = ""
            $0.style.badge?.line4 = ""
          }
        }
        .buttonStyle(.bordered)
      }
    }
  }
}
