import SwiftUI

struct EdgeLibrary: View {
  @ObservedObject var m: Studio
  @State private var keyword = ""
  @State private var sync = false
  @State private var gauge = Gauge.thirtyFive
  static let groups: [Gauge] = [.thirtyFive, .roll, .super35, .super16]
  var list: [Stock] {
    Stock.all.filter { stock in
      EdgeRecord.get(stock.id, gauge) != nil
        && (keyword.isEmpty
          || (stock.name + " " + stock.brand + " " + stock.family).localizedCaseInsensitiveContains(
            keyword))
    }
  }
  var body: some View {
    Picker("片边规格", selection: $gauge) {
      Text("135").tag(Gauge.thirtyFive)
      Text("120").tag(Gauge.roll)
      Text("S35").tag(Gauge.super35)
      Text("16").tag(Gauge.super16)
    }.pickerStyle(.segmented).labelsHidden()
      .onAppear {
        gauge = Self.groups.first { $0.printing == m.style.roll?.gauge.printing } ?? .thirtyFive
      }
      .onChange(of: m.style.roll?.gauge) { _, newGauge in
        if let matched = Self.groups.first(where: { $0.printing == newGauge?.printing }) {
          gauge = matched
        }
      }
    SearchBar(placeholder: "搜索品牌或胶卷", text: $keyword)
    Toggle("同步套用胶片色调", isOn: $sync).toggleStyle(.switch).controlSize(.small)
    Text("\(list.count) 款 · 点选会替换自定义片名").font(.caption).foregroundStyle(muted)
    LazyVStack(alignment: .leading, spacing: 14) {
      ForEach(list) { stock in
        let selected =
          m.style.roll?.stockID(m.style) == stock.id
          && m.style.roll?.gauge.printing == gauge.printing && m.style.roll?.name == ""
        Button {
          m.chooseEdge(stock, gauge: gauge, sync: sync)
        } label: {
          VStack(alignment: .leading, spacing: 5) {
            EdgePreview(stock: stock, gauge: gauge).frame(height: 55)
              .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
              .overlay(
                RoundedRectangle(cornerRadius: 7, style: .continuous).strokeBorder(
                  selected ? accent : rule.opacity(0.65), lineWidth: selected ? 2 : 0.75))
            HStack {
              Text(stock.name).font(.system(size: 12, weight: .medium)).foregroundStyle(
                selected ? accent : Color.primary
              ).lineLimit(1)
              Spacer()
              Text(stock.family).foregroundStyle(muted).font(.caption)
            }
          }.contentShape(Rectangle())
        }.buttonStyle(.plain)
      }
    }
  }
}

struct EdgePreview: View {
  let stock: Stock
  let gauge: Gauge
  @State private var strip: CGImage?
  var body: some View {
    ZStack {
      Color("191817")
      if let strip { picture(strip).resizable().scaledToFit() }
    }.task(id: stock.id + gauge.rawValue) {
      let cacheKey = "edge:" + stock.id + gauge.rawValue
      let result = await TileCache.load(cacheKey) { () -> CGImage? in
        var roll = Roll(gauge)
        roll.orientation = gauge == .thirtyFive ? .normal : .turned
        roll.stock = stock.id
        let cut = FilmCut(roll, 1.5)
        let w = 600.0
        let h = (w * cut.height / cut.width).rounded()
        guard
          let ctx = CGContext(
            data: nil, width: Int(w), height: Int(h), bitsPerComponent: 8, bytesPerRow: 0,
            space: Render.space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
        else { return nil }
        let item = FilmTile(cut: cut, rect: CGRect(x: 0, y: 0, width: w, height: h), number: 12)
        for pass in [false, true] { item.draw(ctx, h, Style(), roll, front: pass) }
        guard let img = ctx.makeImage() else { return nil }
        let depth = min(
          95.0, (gauge == .thirtyFive ? 5.1 : gauge == .roll ? 3.0 : 3.5) * w / cut.width
        ).rounded()
        guard
          let out = CGContext(
            data: nil, width: Int(w), height: Int(depth) * 2 + 4, bitsPerComponent: 8,
            bytesPerRow: 0, space: Render.space,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
        else { return nil }
        out.draw(img, in: CGRect(x: 0, y: 0, width: w, height: h))
        out.clear(CGRect(x: 0, y: depth, width: w, height: 4))
        out.clip(to: CGRect(x: 0, y: depth + 4, width: w, height: depth))
        out.draw(img, in: CGRect(x: 0, y: depth * 2 + 4 - h, width: w, height: h))
        return out.makeImage()
      }
      if !Task.isCancelled { strip = result }
    }
  }
}

extension Studio {
  func chooseEdge(_ stock: Stock, gauge: Gauge, sync: Bool) {
    change { v in
      let previous = v.style.roll
      var roll = previous ?? Roll(gauge)
      if previous == nil || roll.gauge.printing != gauge.printing || roll.gauge == .half {
        roll = Roll(gauge)
        roll.strip = previous?.strip ?? .one
        roll.number = previous?.number ?? 1
        v.style.use(.plain)
        v.style.paper = "19181A"
        v.style.ratio = .auto
      }
      roll.name = ""
      roll.text = true
      roll.stock = stock.id
      v.style.roll = roll
      if sync {
        v.style.look = .natural
        v.style.lut = nil
        v.style.stock = stock.id
        v.style.grain = stock.grain
      }
    }
    selectedTab = 3
  }
}
