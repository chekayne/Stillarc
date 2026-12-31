import SwiftUI
import UniformTypeIdentifiers

private struct StripReference: Codable, Transferable {
  let id: UUID
  static var transferRepresentation: some TransferRepresentation {
    CodableRepresentation(contentType: UTType(exportedAs: "studio.stillarc.strip-reference"))
      .visibility(.ownProcess)
  }
}

private extension View {
  @ViewBuilder func toolGlass() -> some View {
    if #available(macOS 26.0, *) {
      glassEffect(.regular, in: Capsule())
    } else {
      background(.regularMaterial, in: Capsule())
    }
  }

  @ViewBuilder func glassCluster() -> some View {
    if #available(macOS 26.0, *) {
      GlassEffectContainer(spacing: 5) { self }
    } else {
      self
    }
  }
}

struct EmptyWorkspace: View {
  let m: Studio

  var body: some View {
    VStack(spacing: 20) {
      VStack(spacing: 12) {
        Image(systemName: "photo.stack")
          .font(.system(size: 42, weight: .light))
          .foregroundStyle(.secondary)
          .accessibilityHidden(true)
        Text("拖入照片或工程").font(.title2.weight(.semibold))
      }
      HStack(spacing: 12) {
        Button("导入照片…") { m.pick() }.buttonStyle(.borderedProminent)
        Button("载入示例") { m.samples() }.buttonStyle(.bordered)
      }
      .controlSize(.large)
    }
    .frame(maxWidth: .infinity, maxHeight: .infinity)
    .background(base)
    .contentShape(Rectangle())
  }
}

struct Workspace: View {
  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  @ObservedObject var m: Studio
  @State private var dropTarget: UUID?
  @State private var original: (UUID, CGImage)?
  @State private var dragBoard: Board?
  @State private var dragExportSize: CGSize?
  @State private var dragMark: (Badge, CGRect)?
  @State private var start: Placement?
  @State private var pinched: Double?
  @State private var pan = CGSize.zero
  @State private var panStart = CGSize.zero
  var body: some View {
    VStack(spacing: 0) {
      HStack(spacing: 8) {
        if let p = m.current {
          if p.demo != nil {
            Text("示例")
              .font(.system(size: 10, weight: .semibold))
              .foregroundStyle(muted)
              .padding(.horizontal, 6)
              .padding(.vertical, 2)
              .background(field, in: Capsule())
          }
          Text(m.state.collage ? "拼图 · \(m.photos.count) 张" : p.name)
            .font(.system(size: 12, weight: .medium))
            .foregroundStyle(Color.primary.opacity(0.88))
            .lineLimit(1)
            .truncationMode(.middle)
          if let url = m.projectURL {
            Text(url.lastPathComponent)
              .font(.system(size: 11))
              .foregroundStyle(muted)
              .lineLimit(1)
              .truncationMode(.middle)
              .padding(.horizontal, 7)
              .padding(.vertical, 3)
              .background(field, in: Capsule())
              .help(url.lastPathComponent)
          }
          if !m.state.collage && m.state.items.count > 1 {
            Text("\(m.state.active + 1) / \(m.state.items.count)")
              .font(.system(size: 11).monospacedDigit())
              .foregroundStyle(muted)
          }
        }
        Spacer()
        HStack(spacing: 10) {
          HStack(spacing: 2) {
            Icon(
              m.focusMode
                ? "arrow.down.right.and.arrow.up.left" : "arrow.up.left.and.arrow.down.right",
              m.focusMode ? "退出专注预览  ⇧⌘F" : "专注预览  ⇧⌘F"
            ) { m.focusMode.toggle() }
            .foregroundStyle(m.focusMode ? accent : muted)
            Icon("square.on.square", "对比原图  ⌥⌘C") { m.compare.toggle() }
              .foregroundStyle(m.compare ? accent : muted)
              .background(
                m.compare ? accent.opacity(0.14) : Color.clear,
                in: RoundedRectangle(cornerRadius: 6, style: .continuous))
          }
          .padding(.horizontal, 5).padding(.vertical, 3)
          .toolGlass()

          HStack(spacing: 1) {
            Icon("minus", "缩小画布  ⌘-") {
              m.zoom = max(0.5, m.zoom - 0.25)
              pan = .zero
              panStart = .zero
            }
            Button(m.zoom == 1 ? "适应" : String(Int(m.zoom * 100)) + "%") {
              m.zoom = 1
              pan = .zero
              panStart = .zero
            }
            .buttonStyle(.plain)
            .font(.system(size: 11).monospacedDigit())
            .foregroundStyle(Color.primary.opacity(0.86))
            .frame(width: 44, height: 26)
            .help("适应窗口  ⌘0")
            Icon("plus", "放大画布  ⌘=") { m.zoom = min(3, m.zoom + 0.25) }
          }
          .padding(.horizontal, 5).padding(.vertical, 3)
          .toolGlass()
        }
        .glassCluster()
      }
      .padding(.horizontal, 14)
      .frame(height: 46)

      if !m.focusMode && !m.compare && m.current != nil { activeStyles }
      GeometryReader { g in
        ZStack {
          if let p = m.current {
            if m.compare {
              picture(original?.0 == p.id ? original?.1 ?? p.thumb : p.thumb)
                .resizable()
                .scaledToFit()
                .padding(24)
                .task(id: p.id) {
                  let image = await Task.detached(priority: .userInitiated) {
                    p.image(1600, preview: true)
                  }.value
                  if !Task.isCancelled, let image { original = (p.id, image) }
                }.onDisappear { original = nil }
              Text("原片")
                .font(.system(size: 11.5, weight: .semibold))
                .foregroundStyle(.white)
                .padding(.horizontal, 12)
                .padding(.vertical, 5)
                .background(.black.opacity(0.68), in: Capsule())
                .frame(maxHeight: .infinity, alignment: .bottom)
                .padding(.bottom, 12)
            } else if let img = m.preview {
              artwork(img, g.size)
            } else {
              ProgressView().controlSize(.regular)
            }
          }
        }
        .frame(width: g.size.width, height: g.size.height)
        .clipped()
        .contentShape(Rectangle())
        .simultaneousGesture(
          TapGesture(count: 2).onEnded {
            guard m.zoom > 1 else { return }
            m.zoom = 1
            pan = .zero
            panStart = .zero
          }
        )
        .onChange(of: m.zoom) { _, zoom in
          if zoom <= 1 {
            pan = .zero
            panStart = .zero
          }
        }
      }

      HStack {
        if let p = m.current {
          let meta = [
            "原片 \(p.width) × \(p.height)",
            p.metadata.camera,
          ].filter { !$0.isEmpty }.joined(separator: "  ·  ")
          Text(meta)
            .monospacedDigit()
            .lineLimit(1)
        }
        Spacer()
        if let img = m.preview, !m.photos.isEmpty {
          let size = dragExportSize ?? exportSize
          Text("预计导出 \(Int(size.width)) × \(Int(size.height)) px")
            .monospacedDigit()
            .help("预计导出尺寸，当前预览长边 \(max(img.width, img.height)) px")
        }
      }
      .font(.system(size: 11))
      .foregroundStyle(muted)
      .padding(.horizontal, 16)
      .frame(height: 30)
      rule.frame(height: 1)
      if !m.focusMode { strip }
    }
    .background(base)
  }

  private func styleLink(_ text: String, _ tab: Int, _ icon: String) -> some View {
    Button {
      m.showInspector = true
      m.selectedTab = tab
    } label: {
      HStack(spacing: 5) {
        Image(systemName: icon).foregroundStyle(accent)
        Text(text).foregroundStyle(Color(nsColor: .labelColor)).lineLimit(1).truncationMode(.tail)
        Image(systemName: "chevron.right").font(.system(size: 8, weight: .bold)).foregroundStyle(
          muted)
      }.font(.system(size: 11, weight: .medium)).padding(.horizontal, 9).frame(height: 28)
        .toolGlass()
    }.buttonStyle(.plain).help("调整" + text)
  }
  private var activeStyles: some View {
    HStack(spacing: 6) {
      let s = m.style
      if let c = s.cinema {
        styleLink(c.kind.rawValue, 5, "movieclapper")
      } else if let r = s.roll {
        styleLink(r.gauge.rawValue, 3, "film")
      } else {
        styleLink(s.frame.rawValue, 0, "photo.artframe")
      }
      if let b = s.badge { styleLink(b.kind.rawValue, 4, "camera.aperture") }
      if let stock = Stock.find(s.stock) {
        styleLink(stock.name, 1, "camera.filters")
      } else if let lut = s.lut {
        styleLink(URL(fileURLWithPath: lut).lastPathComponent, 1, "camera.filters")
      } else if s.look != .natural {
        styleLink(s.look.rawValue, 1, "camera.filters")
      }
      Spacer(minLength: 0)
      Button {
        m.showFind = true
      } label: {
        Image(systemName: "magnifyingglass").frame(width: 28, height: 28).toolGlass()
      }.buttonStyle(.plain).foregroundStyle(muted).help("快速查找样式  ⌘K")
    }.glassCluster().padding(.horizontal, 15).padding(.top, 3)
  }
  private var exportSize: CGSize {
    m.previewExportSize
  }

  private func beginGesture(_ board: Board) {
    if dragExportSize == nil { dragExportSize = exportSize }
    if !m.isFree && dragBoard == nil { dragBoard = board }
  }

  private func finishGesture() {
    dragBoard = nil
    dragExportSize = nil
    dragMark = nil
    start = nil
    m.render(interactive: false)
  }

  func artwork(_ img: CGImage, _ size: CGSize) -> some View {
    let b = (m.isFree ? nil : dragBoard) ?? m.previewBoard
    let scale =
      max(0.01, min((size.width - 56) / b.size.width, (size.height - 32) / b.size.height)) * m.zoom
    let w = b.size.width * scale
    let h = b.size.height * scale
    let identity = m.previewIdentity
    return ZStack {
      picture(img)
        .resizable()
        .frame(width: w, height: h)
        .id(identity)
        .transition(.opacity)
    }
      .animation(reduceMotion ? nil : .smooth(duration: 0.16), value: identity)
      .shadow(color: .black.opacity(0.45), radius: 16, y: 7)
      .overlay(alignment: .topLeading) {
        if m.state.collage && b.cells.indices.contains(m.activeIndex) && !m.isFree
          && m.photos.count > 1
        {
          let r = b.cells[m.activeIndex]
          Rectangle()
            .strokeBorder(accent, lineWidth: 1.5)
            .frame(width: r.width * scale, height: r.height * scale)
            .offset(x: r.minX * scale, y: r.minY * scale)
            .allowsHitTesting(false)
        }
      }
      .contentShape(Rectangle())
      .gesture(
        DragGesture(minimumDistance: 0).onChanged { v in
          if m.zoom > 1 {
            let dx = max(0, (w - size.width) / 2 + 30)
            let dy = max(0, (h - size.height) / 2 + 30)
            pan = CGSize(
              width: (panStart.width + v.translation.width).bound(-dx, dx),
              height: (panStart.height + v.translation.height).bound(-dy, dy))
            return
          }
          beginGesture(b)
          if start == nil, dragMark == nil, let badge = m.style.badge, badge.kind.movable {
            let pt = CGPoint(x: v.startLocation.x / scale, y: v.startLocation.y / scale)
            let rects = badge.perCell ? b.cells : [b.photoArea]
            if let frame = rects.last(where: { badge.box($0).contains(pt) }) {
              dragMark = (badge, frame)
            }
          }
          if let (badge, frame) = dragMark {
            let r = badge.box(frame)
            let x = badge.x + v.translation.width * 100 / (scale * max(1, frame.width - r.width))
            let y = badge.y + v.translation.height * 100 / (scale * max(1, frame.height - r.height))
            m.change("moveMark", interactive: true) {
              $0.style.badge?.x = x.bound(0, 100)
              $0.style.badge?.y = y.bound(0, 100)
            }
            return
          }
          if start == nil {
            let point = CGPoint(x: v.startLocation.x / scale, y: v.startLocation.y / scale)
            if m.state.collage, let i = b.cells.lastIndex(where: { $0.contains(point) }) {
              m.select(i)
            }
            start = m.current?.pos
          }
          guard let start, let p = m.current, b.cells.indices.contains(m.activeIndex) else {
            return
          }
          let r = b.cells[m.activeIndex]
          let fw =
            (m.style.roll?.fit == true || m.style.cinema?.fit == true
              ? min(r.width, r.height * p.ratio) : max(r.width, r.height * p.ratio)) * start.zoom
          let fh = fw / p.ratio
          m.place(interactive: true) { pos in
            if m.isFree {
              pos.dx = (start.dx + v.translation.width / scale / b.photoArea.width).bound(
                -0.95, 0.95)
              pos.dy = (start.dy + v.translation.height / scale / b.photoArea.height).bound(
                -0.95, 0.95)
            } else {
              if fw - r.width > 0.01 {
                pos.x = (start.x + v.translation.width * 2 / scale / (fw - r.width)).bound(-1, 1)
              }
              if fh - r.height > 0.01 {
                pos.y = (start.y + v.translation.height * 2 / scale / (fh - r.height)).bound(-1, 1)
              }
            }
          }
        }.onEnded { _ in
          panStart = pan
          finishGesture()
        }
      )
      .simultaneousGesture(
        MagnifyGesture().onChanged { v in
          beginGesture(b)
          if pinched == nil { pinched = m.current?.pos.zoom }
          m.place(interactive: true) { $0.zoom = ((pinched ?? 1) * v.magnification).bound(1, 5) }
        }.onEnded { _ in
          pinched = nil
          finishGesture()
        }
      )
      .offset(m.zoom > 1 ? pan : .zero)
  }

  var strip: some View {
    HStack(spacing: 12) {
      VStack(spacing: 3) {
        Text("胶片条").font(.system(size: 10.5, weight: .medium))
        Text(String(format: "%02d", m.state.items.count))
          .font(.system(size: 15, weight: .semibold, design: .monospaced))
          .foregroundStyle(Color.primary.opacity(0.86))
      }
      .foregroundStyle(muted)
      .frame(width: 40)

      ScrollViewReader { proxy in
        ScrollView(.horizontal, showsIndicators: false) {
          LazyHStack(spacing: 8) {
            ForEach(Array(m.state.items.enumerated()), id: \.element.id) { i, p in
              let active = i == m.state.active
              Button {
                m.select(i)
              } label: {
                ZStack(alignment: .topLeading) {
                  picture(p.thumb)
                    .resizable()
                    .scaledToFill()
                    .frame(width: 74, height: 52)
                    .clipped()
                    .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                  HStack(spacing: 3) {
                    Text("\(i + 1)")
                      .font(.system(size: 9.5, weight: .semibold).monospacedDigit())
                      .foregroundStyle(.white)
                    if p.pos.firstLine != nil {
                      Circle()
                        .fill(accent)
                        .frame(width: 5, height: 5)
                    }
                  }
                  .padding(.horizontal, 5)
                  .padding(.vertical, 1.5)
                  .background(.black.opacity(0.62), in: Capsule())
                  .padding(4)
                }
                .padding(3)
                .overlay(
                  RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .strokeBorder(active ? accent : Color.clear, lineWidth: 2))
              }
              .buttonStyle(.plain)
              .accessibilityLabel("第 \(i + 1) 张，\(p.name)")
              .accessibilityAddTraits(active ? .isSelected : [])
              .id(p.id)
              .draggable(StripReference(id: p.id)) {
                picture(p.thumb).resizable().scaledToFit().frame(width: 98, height: 74)
              }
              .dropDestination(for: StripReference.self) { refs, _ in
                guard let source = refs.first else { return false }
                return m.reorder(source.id, onto: p.id)
              } isTargeted: { over in
                if over { dropTarget = p.id } else if dropTarget == p.id { dropTarget = nil }
              }
              .overlay {
                if dropTarget == p.id {
                  RoundedRectangle(cornerRadius: 9).strokeBorder(
                    accent, style: StrokeStyle(lineWidth: 2, dash: [4, 3])
                  ).background(accent.opacity(0.16)).allowsHitTesting(false)
                }
              }
              .help(p.name + " · 拖到其他照片上换序")
              .contextMenu {
                Button("前移") {
                  m.select(i)
                  m.move(-1)
                }
                .disabled(i <= 0)
                Button("后移") {
                  m.select(i)
                  m.move(1)
                }
                .disabled(i >= m.state.items.count - 1)
                Button("顺时针旋转") {
                  m.select(i)
                  m.place { $0.rotation = ($0.rotation + 1) % 4 }
                }
                if p.demo == nil {
                  Button("在访达中显示") {
                    NSWorkspace.shared.activateFileViewerSelecting([p.url])
                  }
                }
                Divider()
                Button("移出工作区", role: .destructive) {
                  m.select(i)
                  m.remove()
                }
              }
            }
            Button {
              m.pick()
            } label: {
              Image(systemName: "plus")
                .font(.system(size: 14, weight: .medium))
                .frame(width: 56, height: 52)
                .overlay(
                  RoundedRectangle(cornerRadius: 7, style: .continuous)
                    .stroke(muted.opacity(0.5), style: StrokeStyle(lineWidth: 1, dash: [4, 3]))
                )
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .foregroundStyle(muted)
            .help("导入更多照片  ⌘O")
          }
          .padding(.horizontal, 3)
        }
        .onChange(of: m.current?.id) { _, id in if let id { proxy.scrollTo(id) } }
      }

      HStack(spacing: 2) {
        Icon("chevron.left", "前移") { m.move(-1) }.disabled(m.state.active <= 0)
        Icon("chevron.right", "后移") { m.move(1) }.disabled(
          m.state.active >= m.state.items.count - 1)
        Icon("trash", "移出工作区，保留原片") { m.remove() }.disabled(m.current == nil)
      }
      .foregroundStyle(.primary)
      .padding(5)
      .toolGlass()
    }
    .frame(height: 82)
    .padding(.horizontal, 14)
    .background(stripSurface)
  }
}
