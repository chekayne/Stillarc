import SwiftUI

private struct SliderActivity: EnvironmentKey {
  static let defaultValue: (Bool) -> Void = { _ in }
}
extension EnvironmentValues {
  var sliderActivity: (Bool) -> Void {
    get { self[SliderActivity.self] }
    set { self[SliderActivity.self] = newValue }
  }
}
struct Adjust: View {
  @Environment(\.sliderActivity) private var activity
  @State private var sliding = false
  let name: String
  @Binding var value: Double
  let range: ClosedRange<Double>, unit: String
  let defaultValue: Double?
  init(
    _ name: String, _ value: Binding<Double>, _ range: ClosedRange<Double> = 0...100,
    _ unit: String = "", defaultValue: Double? = nil
  ) {
    self.name = name
    _value = value
    self.range = range
    self.unit = unit
    self.defaultValue = defaultValue
  }
  private var sliderValue: Binding<Double> {
    Binding(get: { value }, set: { raw in
      let scale = range.upperBound <= 10 ? 10.0 : 1.0
      let step = ((raw - range.lowerBound) * scale).rounded()
      let next = min(range.upperBound, range.lowerBound + step / scale)
      if next != value { value = next }
    })
  }
  private func reset() {
    if let defaultValue { value = defaultValue }
  }
  var body: some View {
    HStack(spacing: 8) {
      Text(name)
        .font(.system(size: 11.5))
        .foregroundStyle(Color.primary.opacity(0.86))
        .lineLimit(1)
        .frame(width: 54, alignment: .leading)
        .onTapGesture(count: 2) { reset() }
        .help(defaultValue == nil ? name : "\(name)（双击恢复默认值）")
      Slider(
        value: sliderValue, in: range,
        onEditingChanged: { active in
          sliding = active
          activity(active)
        }
      )
      .onDisappear { if sliding { activity(false) } }
      .controlSize(.small)
      .accessibilityLabel(name)
      .accessibilityValue((range.upperBound <= 10 ? String(format: "%.1f", value) : String(Int(value.rounded()))) + unit)
      Text(
        (range.upperBound <= 10 ? String(format: "%.1f", value) : String(Int(value.rounded())))
          + unit
      )
      .monospacedDigit()
      .font(.system(size: 11))
      .foregroundStyle(sliding ? accent : Color.primary.opacity(0.88))
      .frame(width: 44, height: 22)
      .background(field, in: RoundedRectangle(cornerRadius: 5, style: .continuous))
      .onTapGesture(count: 2) { reset() }
      .help(defaultValue == nil ? "" : "双击恢复默认值")
    }
  }
}

struct InspectorSection<Content: View, Trailing: View>: View {
  let title: String
  var icon: String? = nil
  @ViewBuilder var trailing: () -> Trailing
  @ViewBuilder var content: () -> Content
  init(
    _ title: String, icon: String? = nil,
    @ViewBuilder trailing: @escaping () -> Trailing = { EmptyView() },
    @ViewBuilder content: @escaping () -> Content
  ) {
    self.title = title
    self.icon = icon
    self.trailing = trailing
    self.content = content
  }
  var body: some View {
    VStack(alignment: .leading, spacing: 11) {
      HStack(spacing: 6) {
        if let icon {
          Image(systemName: icon)
            .font(.system(size: 11.5, weight: .semibold))
            .foregroundStyle(muted)
        }
        Text(title)
          .font(.system(size: 12, weight: .semibold))
          .foregroundStyle(Color.primary.opacity(0.92))
        Spacer()
        trailing()
      }
      content()
    }
    .padding(12)
    .frame(maxWidth: .infinity, alignment: .leading)
    .background(cardSurface, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
    .overlay(
      RoundedRectangle(cornerRadius: 10, style: .continuous)
        .strokeBorder(rule.opacity(0.55), lineWidth: 0.75))
  }
}

struct InspectorEmptyCard: View {
  let icon: String
  let title: String
  let primaryTitle: String
  let primaryAction: () -> Void
  let secondaryTitle: String
  let secondaryAction: () -> Void
  var body: some View {
    VStack(spacing: 12) {
      Image(systemName: icon)
        .font(.system(size: 28, weight: .light))
        .foregroundStyle(muted)
      Text(title)
        .font(.system(size: 13.5, weight: .semibold))
      VStack(spacing: 7) {
        Button(primaryTitle, action: primaryAction)
          .buttonStyle(.borderedProminent)
          .controlSize(.small)
          .frame(maxWidth: .infinity)
        Button(secondaryTitle, action: secondaryAction)
          .buttonStyle(.bordered)
          .controlSize(.small)
          .frame(maxWidth: .infinity)
      }
    }
    .padding(18)
    .frame(maxWidth: .infinity)
    .background(cardSurface, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
    .overlay(
      RoundedRectangle(cornerRadius: 12, style: .continuous)
        .strokeBorder(rule.opacity(0.55), lineWidth: 0.75))
  }
}

private struct InspectorTabItem: Identifiable {
  let id: Int
  let title: String
  let icon: String
}

struct Inspector: View {
  @ObservedObject var m: Studio
  var s: Style { m.style }
  private let tabs: [InspectorTabItem] = [
    InspectorTabItem(id: 5, title: "电影", icon: "movieclapper"),
    InspectorTabItem(id: 0, title: "画布", icon: "crop"),
    InspectorTabItem(id: 1, title: "调色", icon: "slider.horizontal.3"),
    InspectorTabItem(id: 2, title: "文字", icon: "text.alignleft"),
    InspectorTabItem(id: 3, title: "胶卷", icon: "film"),
    InspectorTabItem(id: 4, title: "水印", icon: "camera.aperture"),
  ]
  var body: some View {
    VStack(spacing: 0) {
      HStack(spacing: 2) {
        ForEach(tabs) { tab in
          PanelButton(title: tab.title, symbol: tab.icon, selected: m.selectedTab == tab.id) {
            m.selectedTab = tab.id
          }
        }
      }
      .padding(.horizontal, 8)
      .padding(.vertical, 7)
      Divider()
      HStack {
        Text((tabs.first { $0.id == m.selectedTab }?.title ?? "") + "检查器")
          .font(.system(size: 13, weight: .semibold))
        Spacer()
        Button {
          m.change {
            $0.style = Style()
            for i in $0.items.indices { $0.items[i].pos = Placement() }
          }
        } label: {
          Label("重置", systemImage: "arrow.counterclockwise")
            .font(.system(size: 11.5))
        }
        .buttonStyle(.plain)
        .foregroundStyle(muted)
        .help("重置当前样式与照片构图")
      }
      .padding(.horizontal, 14)
      .frame(height: 36)
      Divider()
      ScrollView {
        VStack(alignment: .leading, spacing: 12) {
          if m.selectedTab == 5 {
            if let c = s.cinema {
              MovieControls(m: m, c: c)
            } else {
              InspectorEmptyCard(
                icon: "movieclapper",
                title: "电影相框",
                primaryTitle: "应用双语字幕",
                primaryAction: { m.useMovie(.dialogue) },
                secondaryTitle: "浏览电影框",
                secondaryAction: { m.panel = .movie })
            }
          }
          if m.selectedTab == 0 { canvas }
          if m.selectedTab == 1 { tone }
          if m.selectedTab == 2 { typePanel }
          if m.selectedTab == 3 {
            if let r = s.roll {
              RollControls(m: m, r: r)
            } else {
              InspectorEmptyCard(
                icon: "film",
                title: "胶片边框",
                primaryTitle: "应用 135 经典",
                primaryAction: { m.useFilm(.thirtyFive) },
                secondaryTitle: "浏览胶卷",
                secondaryAction: { m.panel = .film })
            }
          }
          if m.selectedTab == 4 {
            if let b = s.badge {
              MarkControls(m: m, b: b)
            } else {
              InspectorEmptyCard(
                icon: "camera.aperture",
                title: "摄影水印",
                primaryTitle: "应用经典白底",
                primaryAction: { m.useMark(.classic) },
                secondaryTitle: "浏览水印",
                secondaryAction: { m.panel = .badge })
            }
          }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 12)
      }
      .id(m.selectedTab)
    }
    .frame(width: 296)
    .background(side)
  }

  @ViewBuilder var canvas: some View {
    InspectorSection("画布比例", icon: "aspectratio") {
      LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: 4), spacing: 6)
      {
        ForEach(Ratio.allCases, id: \.self) { r in
          Button {
            m.set(\.ratio, r)
          } label: {
            Text(r.rawValue)
              .font(.system(size: 11.5, weight: .medium))
              .foregroundStyle(r == s.ratio ? accent : Color.primary.opacity(0.86))
              .frame(maxWidth: .infinity)
              .frame(height: 27)
              .background(
                r == s.ratio ? accent.opacity(0.15) : field,
                in: RoundedRectangle(cornerRadius: 6, style: .continuous)
              )
              .overlay(
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                  .strokeBorder(r == s.ratio ? accent.opacity(0.75) : .clear))
          }
          .buttonStyle(.plain)
        }
      }
    }
    InspectorSection("边框设置", icon: "square.dashed.inset.filled") {
      Adjust("留白", m.bind(\.margin), 0...24, "%", defaultValue: s.frame.inset)
      Adjust("圆角", m.bind(\.radius), 0...20, "%", defaultValue: 0)
      if m.state.collage {
        Adjust("间距", m.bind(\.gap), 0...8, "%", defaultValue: 1.5)
        if [.hero, .reverse, .cover, .mosaic].contains(s.layout) {
          Adjust("分割", m.bind(\.split), 25...75, "%", defaultValue: 56)
        }
      }
      if s.frame != .glass {
        HStack(spacing: 8) {
          ForEach(["FFFFFF", "F4EAD6", "849587", "9CB3C7", "64554D", "141415"], id: \.self) { c in
            Button {
              m.change {
                $0.style.paper = c
                $0.style.autoPaper = false
                $0.style.gradient = false
              }
            } label: {
              Circle().fill(Color(c)).frame(width: 20, height: 20).overlay(
                Circle().stroke(s.paper == c ? accent : rule, lineWidth: 1.5).padding(-2.5))
            }
            .buttonStyle(.plain)
            .help("#" + c)
          }
          Spacer()
          ColorPicker(
            "",
            selection: Binding(
              get: { Color(s.paper) },
              set: {
                let c = NSColor($0).rgbHex
                m.change {
                  $0.style.paper = c
                  $0.style.autoPaper = false
                  $0.style.gradient = false
                }
              }),
            supportsOpacity: false
          )
          .labelsHidden()
          .help("自定义颜色与吸管")
        }
        .padding(.horizontal, 2)
        Toggle("每张自动取主色", isOn: m.bind(\.autoPaper)).toggleStyle(.switch).controlSize(.small)
        Toggle("暗色渐变背景", isOn: m.bind(\.gradient)).toggleStyle(.switch).controlSize(.small)
        Button {
          if let p = m.current {
            let c = ColorExtractor.extractDominantColor(from: p.thumb).rgbComponents
            m.set(\.paper, NSColor(srgbRed: c.r, green: c.g, blue: c.b, alpha: 1).rgbHex)
          }
        } label: {
          Label("提取照片主色", systemImage: "eyedropper").font(.system(size: 11.5))
        }
        .buttonStyle(.bordered)
        .controlSize(.small)
      }
    }
    InspectorSection(
      "照片构图", icon: "crop",
      trailing: {
        if m.state.collage {
          Text("第 \(m.state.active + 1) 张").font(.caption).foregroundStyle(muted)
        }
      }
    ) {
      if m.isFree {
        Adjust("尺寸", m.pos(\.scale, 1), 0.3...2.5, "×", defaultValue: 1)
        Adjust("角度", m.pos(\.tilt, 0), -90...90, "°", defaultValue: 0)
      }
      Adjust("缩放", m.pos(\.zoom, 1), 1...5, "×", defaultValue: 1)
      HStack(spacing: 4) {
        Icon("rotate.right", "顺时针旋转  ⌘R") { m.place { $0.rotation = ($0.rotation + 1) % 4 } }
        Icon("arrow.left.and.right.righttriangle.left.righttriangle.right", "水平翻转") {
          m.place { $0.flip.toggle() }
        }
        Icon("viewfinder", "主体识别居中") { m.fitSubject() }
        Icon("arrow.uturn.backward", "还原当前照片构图") { m.place { $0 = Placement() } }
        Spacer()
      }
      Text(m.isFree ? "拖动画布中的照片调整位置。" : "拖动照片调整裁切，双指捏合缩放。")
        .font(.caption)
        .foregroundStyle(muted)
    }
  }

  @ViewBuilder var tone: some View {
    InspectorSection(
      "胶片质感", icon: "film",
      trailing: {
        Button("还原调色") {
          m.change {
            $0.style.resetColor()
            $0.style.lut = nil
          }
        }
        .buttonStyle(.plain)
        .font(.system(size: 11))
        .foregroundStyle(accent)
      }
    ) {
      if let stock = Stock.find(s.stock) {
        VStack(alignment: .leading, spacing: 2) {
          Text(stock.name).font(.system(size: 13, weight: .semibold)).foregroundStyle(accent)
          Text(stock.brand + " · " + stock.family).font(.caption).foregroundStyle(
            muted)
        }
      }
      Adjust("强度", m.bind(\.strength), 0...100, "%", defaultValue: 85).disabled(
        s.look == .natural && s.lut == nil && s.stock == nil)
      Adjust("颗粒", m.bind(\.grain), defaultValue: 0)
      Adjust("漏光", m.bind(\.leak), defaultValue: 0)
      Adjust("暗角", m.bind(\.vignette), defaultValue: 0)
    }
    InspectorSection("光线与色彩", icon: "slider.horizontal.3") {
      Adjust("曝光", m.bind(\.brightness), -100...100, defaultValue: 0)
      Adjust("对比度", m.bind(\.contrast), -100...100, defaultValue: 0)
      Adjust("饱和度", m.bind(\.saturation), -100...100, defaultValue: 0)
      Adjust("色温", m.bind(\.warmth), -100...100, defaultValue: 0)
      Adjust("亮度", m.finish(\.luminosity), -100...100, defaultValue: 0)
      Adjust("高光", m.finish(\.highlights), -100...100, defaultValue: 0)
      Adjust("阴影", m.finish(\.shadows), -100...100, defaultValue: 0)
      Adjust("色调", m.finish(\.tint), -100...100, defaultValue: 0)
      Adjust("色相", m.finish(\.hue), -100...100, defaultValue: 0)
      Adjust("锐化", m.finish(\.sharp), defaultValue: 0)
      Adjust("模糊", m.finish(\.blur), defaultValue: 0)
    }
    InspectorSection("艺术效果", icon: "sparkles") {
      Picker("效果", selection: m.finish(\.effect)) {
        Text("无").tag(nil as ProcessEffect?)
        ForEach(ProcessEffect.allCases, id: \.self) { e in Text(e.rawValue).tag(Optional(e)) }
      }
      .controlSize(.small)
      if s.adjustment?.effect != nil {
        Adjust("混合", m.finish(\.mix), 0...100, "%", defaultValue: 85)
      }
    }
  }

  @ViewBuilder var typePanel: some View {
    InspectorSection("相框题注", icon: "text.alignleft") {
      if s.cinema != nil {
        Button("前往编辑电影字幕") { m.selectedTab = 5 }
          .buttonStyle(.bordered)
          .controlSize(.small)
      } else if s.badge != nil || s.roll != nil {
        Text("胶卷与水印已使用独立题注，普通相框题注暂时隐藏。")
          .font(.caption)
          .foregroundStyle(muted)
          .fixedSize(horizontal: false, vertical: true)
        Button("编辑当前题注") { m.selectedTab = s.badge == nil ? 3 : 4 }
          .buttonStyle(.bordered)
          .controlSize(.small)
      } else {
        Picker("内容", selection: m.bind(\.caption)) {
          ForEach(Caption.allCases, id: \.self) { Text($0.rawValue).tag($0) }
        }
        .controlSize(.small)
        if s.caption != .off {
          TextField("标题", text: m.bind(\.title)).textFieldStyle(.roundedBorder)
          TextField("副标题或拍摄参数", text: m.bind(\.detail)).textFieldStyle(.roundedBorder)
          if s.caption != .custom {
            Text("留空使用照片信息")
              .font(.caption)
              .foregroundStyle(muted)
          }
          Toggle("居中排版", isOn: m.bind(\.centered)).toggleStyle(.switch).controlSize(.small)
          Adjust("字号", m.bind(\.typeSize), 65...150, "%", defaultValue: 100)
        }
      }
      Picker("字体", selection: m.bind(\.face)) {
        ForEach(Face.allCases, id: \.self) { Text($0.rawValue).tag($0) }
      }
      .controlSize(.small)
    }
    InspectorSection("照片签名", icon: "signature") {
      TextField("在照片右下角显示", text: m.bind(\.watermark)).textFieldStyle(.roundedBorder)
      Adjust("不透明度", m.bind(\.opacity), 0...100, "%", defaultValue: 80)
    }
    InspectorSection(
      "装饰贴纸", icon: "seal",
      trailing: {
        if m.style.stamp != nil {
          Button("移除") { m.set(\.stamp, nil) }
            .buttonStyle(.plain)
            .font(.system(size: 11))
            .foregroundStyle(accent)
        }
      }
    ) {
      StickersView(m: m)
    }
  }
}
