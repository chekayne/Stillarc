import SwiftUI

extension Studio {
  func movieValue<T>(_ key: WritableKeyPath<Cinema, T>) -> Binding<T> {
    Binding(
      get: { (self.style.cinema ?? Cinema(.scope))[keyPath: key] },
      set: { newValue in
        self.change(String(describing: key)) { $0.style.cinema?[keyPath: key] = newValue }
      })
  }
  func useMovie(_ kind: MovieKind) {
    change { $0.style.movie(kind) }
    selectedTab = 5
    panel = .movie
  }
}

struct MoviePreview: View {
  let photo: Photo, kind: MovieKind
  @State private var frame: CGImage?
  var body: some View {
    ZStack {
      if let frame {
        picture(frame).resizable().scaledToFit()
      } else {
        ProgressView().controlSize(.small)
      }
    }.task(id: photo.id.uuidString + kind.rawValue) {
      let cacheKey = photo.id.uuidString + "movie:" + kind.rawValue
      let output = await TileCache.load(cacheKey) { () -> CGImage? in
        var s = Style()
        var p = photo
        s.movie(kind)
        p.pos = Placement()
        if p.demo == nil && s.cinema?.subtitle == true {
          s.cinema?.line1 = "写下你的台词"
          if kind == .dialogue { s.cinema?.line2 = "Your story begins here." }
        }
        return try? Render.paint([p], s, 360, preview: true)
      }
      if !Task.isCancelled { frame = output }
    }
  }
}

extension Library {
  @ViewBuilder var movieList: some View {
    HStack {
      Text("电影相框").font(.system(size: 13, weight: .semibold))
      Spacer()
      if m.style.cinema != nil {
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
      Picker("电影分类", selection: $movieGroup) {
        Text("银幕").tag("银幕与字幕")
        Text("海报").tag("片头与海报")
        Text("取景").tag("取景与场记")
      }
      .labelsHidden()
      .pickerStyle(.segmented)
      .onAppear {
        if let movie = m.style.cinema { movieGroup = movie.kind.group }
      }
      .onChange(of: m.style.cinema?.kind) { _, kind in
        if let kind { movieGroup = kind.group }
      }
      movieTiles(MovieKind.allCases.filter { $0.group == movieGroup })
      Button {
        m.showFilmSelection()
      } label: {
        Label("浏览电影胶片与齿孔边框", systemImage: "film")
          .font(.system(size: 11.5))
          .frame(maxWidth: .infinity)
      }
      .buttonStyle(.bordered)
      .controlSize(.small)
    }
  }

  @ViewBuilder func movieTiles(_ kinds: [MovieKind]) -> some View {
    if let p = m.current, !kinds.isEmpty {
      LazyVStack(spacing: 14) {
        ForEach(kinds, id: \.self) { kind in
          let selected = m.style.cinema?.kind == kind
          Button {
            m.useMovie(kind)
          } label: {
            VStack(spacing: 6) {
              MoviePreview(photo: p, kind: kind)
                .frame(maxWidth: .infinity)
                .frame(height: 112)
                .background(Color("161719"))
                .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
                .overlay(
                  RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .strokeBorder(
                      selected ? accent : rule.opacity(0.65), lineWidth: selected ? 2 : 0.75))
              HStack {
                Text(kind.rawValue)
                  .foregroundStyle(.primary)
                Spacer()
                Text(kind.defaults.rawValue)
                  .font(.caption.monospacedDigit())
                  .foregroundStyle(muted)
              }
              .font(.system(size: 12, weight: selected ? .semibold : .medium))
            }
            .contentShape(Rectangle())
          }
          .buttonStyle(.plain)
          .accessibilityAddTraits(selected ? .isSelected : [])
          .overlay(alignment: .topTrailing) { star("movie:" + kind.rawValue) }
        }
      }
    }
  }
}

extension Studio {
  func showFilmSelection() {
    panel = .film
    selectedTab = 3
  }
}

struct MovieControls: View {
  @ObservedObject var m: Studio
  let c: Cinema
  var canEditIndividual: Bool {
    c.subtitle && (m.photos.count <= 1 || c.stacked)
  }
  var individual: Bool {
    canEditIndividual && m.current?.pos.firstLine != nil
  }
  func text(_ first: Bool) -> Binding<String> {
    if !individual { return m.movieValue(first ? \.line1 : \.line2) }
    let key: WritableKeyPath<Placement, String?> = first ? \.firstLine : \.secondLine
    return Binding(
      get: { m.current?.pos[keyPath: key] ?? "" }, set: { v in m.place { $0[keyPath: key] = v } })
  }
  var body: some View {
    Group {
      InspectorSection(
        "模板与连幕", icon: "movieclapper",
        trailing: {
          Button("移除") { m.change { $0.style.use(.plain) } }
            .buttonStyle(.plain)
            .font(.system(size: 11))
            .foregroundStyle(accent)
        }
      ) {
        HStack {
          Text(c.kind.rawValue).font(.system(size: 13, weight: .semibold))
          Spacer()
          Text(c.shape.rawValue)
            .font(.caption.monospacedDigit())
            .foregroundStyle(muted)
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            .background(field, in: Capsule())
        }
        if m.state.items.count > 1 {
          if m.state.collage {
            Toggle("竖排连幕", isOn: m.movieValue(\.stacked))
          } else if m.state.items.count <= 30 {
            Button {
              m.change {
                $0.collage = true
                $0.style.cinema?.stacked = true
              }
              m.zoom = 1
              m.compare = false
            } label: {
              Label("竖排连幕 · 全部 \(m.state.items.count) 张", systemImage: "rectangle.split.3x1")
                .frame(maxWidth: .infinity)
            }
            .buttonStyle(.bordered)
          }
        }
        HStack(spacing: 6) {
          Button("还原模板") {
            m.change {
              $0.style.cinema = nil
              $0.style.movie(c.kind)
              $0.style.cinema?.stacked = c.stacked
            }
          }
          .buttonStyle(.bordered)
          if m.style.badge != nil {
            Button("移除水印") { m.set(\.badge, nil) }
              .buttonStyle(.bordered)
          }
        }
      }

      InspectorSection("银幕与边框", icon: "aspectratio") {
        Picker("银幕画幅", selection: m.movieValue(\.shape)) {
          ForEach(ScreenShape.allCases, id: \.self) { item in Text(item.rawValue).tag(item) }
        }
        Toggle("完整显示照片", isOn: m.movieValue(\.fit))
        Adjust(
          c.footerStyle ? "下边框" : "上下边", m.movieValue(\.bars), 0...60, "%",
          defaultValue: Cinema(c.kind).bars)
        Adjust("留白", m.bind(\.margin), 0...24, "%", defaultValue: 0)
        ColorPicker("边框颜色", selection: m.bind(\.paper).color, supportsOpacity: false)
        if c.kind == .monitor || c.kind == .dv {
          Toggle("取景辅助线", isOn: m.movieValue(\.guides))
        }
      }

      InspectorSection(c.subtitle ? "字幕与排版" : "文字与排版", icon: "captions.bubble") {
        Toggle(c.subtitle ? "显示字幕" : "显示文字", isOn: m.movieValue(\.showText))
        if c.showText {
          let p = c.stacked ? m.current : m.photos.first
          if canEditIndividual {
            Toggle(
              "单独编辑第 \(m.state.active + 1) 张",
              isOn: Binding(
                get: { individual },
                set: { value in
                  m.place {
                    $0.firstLine = value ? c.line1 : nil
                    $0.secondLine = value ? c.line2 : nil
                  }
                }))
          }
          let v =
            p.map { c.content($0, m.style, allowIndividual: canEditIndividual) } ?? ["", "", ""]
          let counter = [MovieKind.dv, .archive, .monitor].contains(c.kind)
          if counter { TextField("时间码", text: m.movieValue(\.counter)) }
          TextField(v[0].isEmpty ? "第一行" : v[0], text: text(true)).accessibilityLabel("第一行文字")
          TextField(v[1].isEmpty ? "第二行" : v[1], text: text(false)).accessibilityLabel("第二行文字")
          if c.footerStyle || c.kind == .archive {
            TextField(v[2].isEmpty ? "署名" : v[2], text: m.movieValue(\.credit))
          }
          if c.subtitle {
            Toggle("字幕放在画面内", isOn: m.movieValue(\.inside))
            if c.inside || c.bars < 9 {
              if !c.inside {
                Text("下边框低于 9% 时字幕自动移入画面。")
                  .font(.caption)
                  .foregroundStyle(muted)
              }
              Adjust("离底部", m.movieValue(\.lift), 0...85, "%", defaultValue: 10)
            }
          }
          LazyVGrid(
            columns: Array(repeating: GridItem(.flexible(), spacing: 5), count: 4), spacing: 5
          ) {
            ForEach(
              [("片名", "file"), ("日期", "date"), ("机型", "camera"), ("序号", "index")], id: \.1
            ) { v in
              Button("+ " + v.0) { text(true).wrappedValue += "{{" + v.1 + "}}" }
                .buttonStyle(.bordered)
                .help("追加到第一行")
            }
          }
          if c.kind != .monitor && c.kind != .dv {
            Picker("字体", selection: m.movieValue(\.font)) {
              Text("模板默认").tag("")
              ForEach(
                [
                  "PingFang SC", "Songti SC", "Kaiti SC", "Helvetica Neue", "Baskerville", "Menlo",
                  "Futura",
                ], id: \.self
              ) { name in Text(name).tag(name) }
            }
          }
          Adjust("字号", m.movieValue(\.scale), 50...180, "%", defaultValue: 100)
          ColorPicker("文字颜色", selection: m.movieValue(\.ink).color, supportsOpacity: false)
          if !c.footerStyle || c.bars < 12 {
            Toggle("文字阴影", isOn: m.movieValue(\.shadow))
          }
        }
      }
    }
    .controlSize(.small)
    .toggleStyle(.switch)
    .textFieldStyle(.roundedBorder)
  }
}
