import AppKit
import MosaikkCore
import SwiftUI
import UniformTypeIdentifiers

struct ExportSheet: View {
  @ObservedObject var m: Studio
  @Environment(\.dismiss) var dismiss
  var body: some View {
    VStack(spacing: 0) {
      HStack {
        Label("导出照片", systemImage: "square.and.arrow.up")
          .font(.title3.weight(.semibold))
        Spacer()
      }
      .padding(.horizontal, 20)
      .padding(.top, 18)
      .padding(.bottom, 6)

      Form {
        if !m.state.collage && m.state.items.count > 1 {
          Section("导出范围") {
            Picker("范围", selection: $m.output.batch) {
              Text("当前照片").tag(false)
              Text("全部 \(m.state.items.count) 张").tag(true)
            }
            .pickerStyle(.segmented)
            if m.output.batch && m.presets.contains(where: { $0.camera != nil }) {
              Toggle("按机型套用绑定预设，其他沿用当前样式", isOn: $m.output.byCamera)
            }
          }
        }

        Section("格式与尺寸") {
          Picker("格式", selection: $m.output.format) {
            Text("JPEG").tag(ExportFormat.jpeg)
            Text("PNG").tag(ExportFormat.png)
            Text("HEIC").tag(ExportFormat.heic)
          }
          .pickerStyle(.segmented)
          Picker("长边尺寸", selection: $m.output.edge) {
            Text(m.state.collage ? "自动 · 4096 px" : "按原片计算 · 最长 9000 px").tag(0)
            ForEach(EditorPreferences.sizes, id: \.self) { v in
              Text("\(String(v)) px").tag(v)
            }
          }
          if m.output.format != .png {
            Adjust("压缩质量", $m.output.quality, 10...100, "%", defaultValue: 94)
          }
        }

        Section("元数据与切图") {
          if m.output.format != .png && !m.state.collage {
            Toggle("保留原片器材、曝光参数和拍摄时间", isOn: $m.output.keepCamera)
          }
          Toggle("切成九宫格，每幅导出 9 张", isOn: $m.output.split)
          let b = Board.make(m.photos, m.style, m.output.length(m.photos, m.style))
          Text(
            "当前画布 \(Int(b.size.width)) × \(Int(b.size.height)) px。导出为 8 位 sRGB 图片，默认移除元数据，不附带原片定位与序列号；同名文件自动编号。"
          )
          .font(.callout)
          .foregroundStyle(.secondary)
          .lineSpacing(3)
        }
      }
      .formStyle(.grouped)

      rule.frame(height: 1)
      HStack {
        Spacer()
        Button("取消") { dismiss() }
          .keyboardShortcut(.cancelAction)
        Button("选择文件夹并导出…") { m.export() }
          .keyboardShortcut(.defaultAction)
          .buttonStyle(.borderedProminent)
      }
      .padding(.horizontal, 20)
      .padding(.vertical, 14)
    }
    .frame(width: 430, height: 470)
  }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
  static weak var shared: AppDelegate?
  weak var studio: Studio?
  var pendingURLs = [URL]()
  override init() {
    super.init()
    Self.shared = self
  }
  func application(_ sender: NSApplication, open urls: [URL]) {
    guard !urls.isEmpty else { return }
    if let studio {
      studio.add(urls)
    } else {
      pendingURLs.append(contentsOf: urls)
    }
  }
}

struct RootView: View {
  @ObservedObject var m: Studio
  @State var target = false
  @State var name = ""
  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  @Environment(\.openSettings) private var openSettings
  var body: some View {
    HStack(spacing: 0) {
      if m.current == nil {
        EmptyWorkspace(m: m)
      } else {
        if m.showLibrary && !m.focusMode {
          Library(m: m)
          Divider()
        }
        Workspace(m: m)
        if m.showInspector && !m.focusMode {
          Divider()
          Inspector(m: m).environment(\.sliderActivity, { m.slide($0) })
        }
      }
    }
    .animation(reduceMotion ? nil : .snappy(duration: 0.22, extraBounce: 0), value: m.focusMode)
    .animation(reduceMotion ? nil : .smooth(duration: 0.20), value: m.showLibrary)
    .animation(reduceMotion ? nil : .smooth(duration: 0.20), value: m.showInspector)
    .background(side.ignoresSafeArea())
    .frame(minWidth: 1080, minHeight: 640)
    .toolbar {
      ToolbarItemGroup(placement: .navigation) {
        Button {
          m.focusMode = false
          m.showLibrary.toggle()
        } label: {
          Label("素材库", systemImage: "sidebar.left")
        }
        .help("显示或隐藏素材库  ⌃⌘S").disabled(m.current == nil)

        Button { m.pick() } label: {
          Label("导入", systemImage: "plus")
        }
        .help("导入照片或文件夹  ⌘O")

        SettingsLink { Label("设置", systemImage: "gearshape") }
          .help("设置  ⌘,")
      }

      ToolbarItem(placement: .principal) {
        Picker("编辑模式", selection: Binding(
          get: { m.state.collage },
          set: { if m.state.collage != $0 { m.mode($0) } }
        )) {
          Image(systemName: "photo").accessibilityLabel("单张").help("单张  ⌘1").tag(false)
          Image(systemName: "square.grid.2x2").accessibilityLabel("拼图").help("拼图  ⌘2").tag(true)
        }
        .pickerStyle(.segmented)
        .labelsHidden()
        .fixedSize()
        .help("单张 ⌘1，拼图 ⌘2")
      }

      ToolbarItemGroup(placement: .primaryAction) {
        Button {
          m.openProject()
        } label: {
          Label("打开", systemImage: "folder")
        }
        .help("打开工程  ⇧⌘O")

        Button {
          m.saveProject()
        } label: {
          Label("保存", systemImage: "square.and.arrow.down")
        }
        .disabled(m.current == nil)
        .help("保存工程  ⌘S")
      }
      if #available(macOS 26.0, *) {
        ToolbarSpacer(.fixed, placement: .primaryAction)
      }
      ToolbarItemGroup(placement: .primaryAction) {
        Button {
          m.undo()
        } label: {
          Label("撤销", systemImage: "arrow.uturn.backward")
        }
        .disabled(m.history.isEmpty)
        .help("撤销  ⌘Z")

        Button {
          m.undo(false)
        } label: {
          Label("重做", systemImage: "arrow.uturn.forward")
        }
        .disabled(m.redoList.isEmpty)
        .help("重做  ⇧⌘Z")
      }
      if #available(macOS 26.0, *) {
        ToolbarSpacer(.fixed, placement: .primaryAction)
      }
      ToolbarItemGroup(placement: .primaryAction) {
        Button {
          m.showExport = true
        } label: {
          Label("导出", systemImage: "square.and.arrow.up")
        }
        .disabled(m.current == nil)
        .help("导出照片  ⌘E")
      }
      if #available(macOS 26.0, *) {
        ToolbarSpacer(.fixed, placement: .primaryAction)
      }
      ToolbarItemGroup(placement: .primaryAction) {
        Button {
          m.focusMode = false
          m.showInspector.toggle()
        } label: {
          Label("检查器", systemImage: "sidebar.right")
        }
        .help("显示或隐藏检查器  ⌥⌘I").disabled(m.current == nil)
      }
    }
    .overlay {
      if !m.busy.isEmpty {
        ZStack {
          Color.black.opacity(0.35)
          HStack(spacing: 10) {
            ProgressView().controlSize(.small)
            Text(m.busy).font(.system(size: 13))
          }
          .padding(.horizontal, 20)
          .padding(.vertical, 16)
          .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        }
      }
      if target {
        RoundedRectangle(cornerRadius: 12, style: .continuous)
          .strokeBorder(accent, lineWidth: 3)
          .background(accent.opacity(0.06))
          .padding(6)
      }
    }
    .overlay(alignment: .bottom) {
      if !m.toast.isEmpty {
        Text(m.toast)
          .font(.system(size: 12.5, weight: .medium))
          .padding(.horizontal, 16)
          .padding(.vertical, 8)
          .background(.regularMaterial, in: Capsule())
          .shadow(color: .black.opacity(0.18), radius: 8, y: 3)
          .padding(.bottom, 108)
          .allowsHitTesting(false)
      }
    }
    .dropDestination(for: URL.self) { urls, _ in
      m.add(urls)
      return !urls.isEmpty
    } isTargeted: {
      target = $0
    }
    .onOpenURL { url in
      m.add([url])
    }
    .sheet(isPresented: $m.showFind) { QuickFind(m: m) }
    .sheet(isPresented: $m.showExport) { ExportSheet(m: m) }
    .alert("保存预设", isPresented: $m.showPreset) {
      TextField("预设名称", text: $name)
      Button("取消", role: .cancel) {}
      Button("保存") {
        m.presets.append(Preset(name: name, style: m.style))
        m.savePresets()
        name = ""
        m.panel = .presets
      }.disabled(name.trimmingCharacters(in: .whitespaces).isEmpty)
    }
    .alert(
      "Stillarc", isPresented: Binding(get: { !m.error.isEmpty }, set: { _ in m.error = "" })
    ) {
      Button("好") { m.error = "" }
    } message: {
      Text(m.error)
    }
    .onAppear {
      m.preferences.applyAppearance()
      AppDelegate.shared?.studio = m
      if let delegate = AppDelegate.shared, !delegate.pendingURLs.isEmpty {
        let queued = delegate.pendingURLs
        delegate.pendingURLs.removeAll()
        m.add(queued)
      }
      if !CommandLine.arguments.contains("--verify-ui") {
        NSApp.setActivationPolicy(.regular)
        NSApp.activate(ignoringOtherApps: true)
      }
    }
    .task {
      if let idx = CommandLine.arguments.firstIndex(of: "--verify-ui"),
        CommandLine.arguments.indices.contains(idx + 1)
      {
        let dir = URL(fileURLWithPath: CommandLine.arguments[idx + 1])
        await runUIVerification(m: m, dir: dir) { openSettings() }
      }
    }
  }
}

var resources: URL? {
  #if SWIFT_PACKAGE
    return Bundle.module.resourceURL?.appendingPathComponent("Resources")
  #else
    return Bundle.main.resourceURL
  #endif
}

private var verifyUISuiteName: String?

@main
struct StillarcApp: App {
  @NSApplicationDelegateAdaptor(AppDelegate.self) var appDelegate
  @StateObject var m: Studio
  init() {
    if CommandLine.arguments.contains("--verify") {
      verifyStudio()
      exit(0)
    }
    if CommandLine.arguments.contains("--render-samples") {
      renderCinemaSamples()
      exit(0)
    }
    if CommandLine.arguments.contains("--verify-ui") {
      let suite = "studio.stillarc.verify-ui." + UUID().uuidString
      verifyUISuiteName = suite
      let prefs = UserDefaults(suiteName: suite)!
      _m = StateObject(wrappedValue: Studio(defaults: prefs, migrateFromLegacy: false))
    } else {
      _m = StateObject(wrappedValue: Studio())
    }
  }
  var body: some Scene {
    Window("Stillarc", id: "main") { RootView(m: m) }
      .windowToolbarStyle(.unified(showsTitle: false))
      .defaultSize(width: 1340, height: 810)
      .commands {
        CommandGroup(replacing: .newItem) {
          Button("导入照片…") { m.pick() }.keyboardShortcut("o")
          Button("打开工程…") { m.openProject() }.keyboardShortcut("o", modifiers: [.shift, .command])
          Button("保存工程…") { m.saveProject() }.keyboardShortcut("s").disabled(m.current == nil)
          Divider()
          Button("载入示例照片") { m.samples() }
          Button("清空工作区") {
            m.change {
              $0.items = []
              $0.active = 0
            }
          }.disabled(m.current == nil)
          Divider()
          Button("导出照片…") { m.showExport = true }.keyboardShortcut("e").disabled(m.current == nil)
        }
        CommandGroup(replacing: .undoRedo) {
          Button("撤销") { m.undo() }.keyboardShortcut("z").disabled(m.history.isEmpty)
          Button("重做") { m.undo(false) }.keyboardShortcut("z", modifiers: [.command, .shift])
            .disabled(m.redoList.isEmpty)
        }
        CommandGroup(after: .toolbar) {
          Button("快速查找样式…") { m.showFind = true }.keyboardShortcut("k").disabled(
            m.current == nil || !m.busy.isEmpty)
          Button(m.focusMode ? "退出专注预览" : "专注预览") { m.focusMode.toggle() }.keyboardShortcut(
            "f", modifiers: [.command, .shift]).disabled(m.current == nil)
          Button("单张模式") { m.mode(false) }.keyboardShortcut("1", modifiers: [.command])
          Button("拼图模式") { m.mode(true) }.keyboardShortcut("2", modifiers: [.command])
          Divider()
          Button(m.showLibrary ? "隐藏素材库" : "显示素材库") {
            m.focusMode = false
            m.showLibrary.toggle()
          }
          .keyboardShortcut("s", modifiers: [.control, .command]).disabled(m.current == nil)
          Button(m.showInspector ? "隐藏检查器" : "显示检查器") {
            m.focusMode = false
            m.showInspector.toggle()
          }
          .keyboardShortcut("i", modifiers: [.option, .command]).disabled(m.current == nil)
          Divider()
          Button("对比原图") { m.compare.toggle() }
            .keyboardShortcut("c", modifiers: [.option, .command])
            .disabled(m.current == nil)
          Button("放大预览") { m.zoom = min(3, m.zoom + 0.25) }
            .keyboardShortcut("=", modifiers: [.command])
          Button("缩小预览") { m.zoom = max(0.5, m.zoom - 0.25) }
            .keyboardShortcut("-", modifiers: [.command])
          Button("适应窗口") { m.zoom = 1 }
            .keyboardShortcut("0", modifiers: [.command])
          Divider()
          Menu("外观") {
            AppearancePicker(prefs: m.preferences)
          }
        }
        CommandMenu("照片") {
          Button("上一张") { m.select(m.state.active - 1) }.keyboardShortcut(
            .leftArrow, modifiers: [.command]
          )
          .disabled(m.state.active <= 0)
          Button("下一张") { m.select(m.state.active + 1) }.keyboardShortcut(
            .rightArrow, modifiers: [.command]
          )
          .disabled(m.state.active + 1 >= m.state.items.count)
          Button("前移照片") { m.move(-1) }
            .keyboardShortcut(.leftArrow, modifiers: [.option, .command])
            .disabled(m.state.active <= 0 || !m.busy.isEmpty)
          Button("后移照片") { m.move(1) }
            .keyboardShortcut(.rightArrow, modifiers: [.option, .command])
            .disabled(m.state.active + 1 >= m.state.items.count || !m.busy.isEmpty)
          Button("顺时针旋转") { m.place { $0.rotation = ($0.rotation + 1) % 4 } }
            .keyboardShortcut("r", modifiers: [.command])
            .disabled(m.current == nil)
          Button("主体识别居中") { m.fitSubject() }.disabled(m.current == nil)
          Button("移出工作区") { m.remove() }.keyboardShortcut(.delete, modifiers: [.command])
            .disabled(m.current == nil)
          Divider()
          Button("保存为预设…") { m.showPreset = true }.keyboardShortcut(
            "s", modifiers: [.shift, .command])
          Button("导入 LUT…") { m.importLUT() }
        }
        CommandGroup(replacing: .help) {
          Button("Stillarc 使用说明") {
            if let url = resources?.appendingPathComponent("使用说明.txt") {
              NSWorkspace.shared.open(url)
            }
          }
          Button("第三方开源许可") {
            if let u = resources { NSWorkspace.shared.open(u.appendingPathComponent("Licenses")) }
          }
        }
      }
    Settings { PreferencesView(m: m, prefs: m.preferences) }
  }
}

@MainActor
private func runUIVerification(m: Studio, dir: URL, openPreferences: () -> Void) async {
  defer {
    if let suite = verifyUISuiteName {
      UserDefaults.standard.removePersistentDomain(forName: suite)
    }
  }
  do {
    try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    func waitRender(_ ms: UInt64 = 450) async {
      try? await Task.sleep(nanoseconds: ms * 1_000_000)
      for _ in 0..<20 {
        if m.preview != nil && m.busy.isEmpty { break }
        try? await Task.sleep(nanoseconds: 100_000_000)
      }
      try? await Task.sleep(nanoseconds: 120_000_000)
    }
    func snap(_ file: String, sheet: Bool = false, custom: NSWindow? = nil, compact: Bool = false) throws {
      guard let window = custom ?? NSApp.windows.first(where: { $0.contentView != nil }),
        let content = sheet ? window.attachedSheet?.contentView : window.contentView,
        let target = content.superview ?? Optional(content)
      else { throw StudioError.problem("无法获取主窗口进行截图") }
      if custom == nil {
        window.setContentSize(compact ? NSSize(width: 1080, height: 640) : NSSize(width: 1340, height: 810))
      }
      window.layoutIfNeeded()
      RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.15))
      guard let rep = target.bitmapImageRepForCachingDisplay(in: target.bounds) else {
        throw StudioError.problem("无法创建窗口位图缓存")
      }
      target.cacheDisplay(in: target.bounds, to: rep)
      guard let png = rep.representation(using: .png, properties: [:]) else {
        throw StudioError.problem("PNG 编码失败")
      }
      try png.write(to: dir.appendingPathComponent(file))
      print("UI snapshot:", file, rep.pixelsWide, "x", rep.pixelsHigh)
    }

    await waitRender(700)
    precondition(m.panel == .movie && m.style.cinema?.kind == .dialogue && m.selectedTab == 5)
    try snap("UI-01-Movie-Dialogue.png")
    m.change { $0.items = []; $0.active = 0 }
    await Task.yield()
    try await Task.sleep(nanoseconds: 250_000_000)
    precondition(m.current == nil && m.preview == nil)
    try snap("UI-12-Empty.png")
    m.undo()
    await waitRender()
    let firstImage = m.preview!
    let firstStyle = m.style
    let firstBoard = m.previewBoard
    let firstIdentity = m.previewIdentity
    m.useMovie(.festival)
    precondition(m.preview === firstImage && m.previewBoard.size == firstBoard.size)
    await waitRender()
    guard let festivalImage = m.preview, festivalImage !== firstImage else {
      throw StudioError.problem("未收到新的电影画幅")
    }
    precondition(Int(m.previewBoard.size.width) == festivalImage.width && m.previewIdentity != firstIdentity)
    m.change { $0.style = firstStyle }
    precondition(m.preview === firstImage && m.previewIdentity == firstIdentity)
    for _ in 0..<8 {
      m.useMovie(.scope)
      m.change { $0.style = firstStyle }
    }
    await waitRender(300)
    precondition(m.preview === firstImage && m.previewBoard.size == firstBoard.size)
    print("Verified synchronous preview reuse, paired geometry and superseded templates")
    m.mode(true)
    await waitRender()
    precondition(m.state.collage && m.panel == .layout)
    try snap("UI-11-Compact.png", compact: true)
    m.mode(false)
    m.panel = .movie
    m.selectedTab = 5
    await waitRender()

    let original = m.state.items.map(\.id)
    precondition(
      m.reorder(original[0], onto: original[2])
        && m.state.items.map(\.id) == [original[1], original[2], original[0]])
    m.undo()
    precondition(m.state.items.map(\.id) == original)
    precondition(LibraryChoice.matches("片边 portra 400", []).count == 2)
    precondition(LibraryChoice.matches("港片", []).first?.title == "港片黄字")
    precondition(LibraryChoice.matches("portra 400", []).contains { $0.group == .looks })
    precondition(Set(LibraryChoice.entries.map(\.id)).count == LibraryChoice.entries.count)
    m.focusMode = true
    await waitRender(200)
    try snap("UI-08-Focus.png")
    m.focusMode = false
    m.showFind = true
    await waitRender(600)
    try snap("UI-09-Search.png", sheet: true)
    m.showFind = false
    await waitRender(300)
    m.useMovie(.festival)
    m.change { $0.style.cinema?.bars = 32 }
    await waitRender(550)
    precondition(m.style.cinema?.kind == .festival && m.selectedTab == 5)
    try snap("UI-02-Movie-Festival.png")

    m.useMovie(.monitor)
    await waitRender(550)
    precondition(m.style.cinema?.kind == .monitor)
    try snap("UI-03-Movie-Monitor.png")

    m.useMovie(.dialogue)
    m.change {
      $0.collage = true
      $0.style.cinema?.stacked = true
    }
    m.select(1)
    let line1 = "午后海风轻轻吹过。"
    let line2 = "The afternoon breeze passed by."
    let secondID = m.state.items[1].id
    m.place {
      $0.firstLine = line1
      $0.secondLine = line2
    }
    m.move(-1)
    precondition(m.state.items[0].id == secondID && m.state.items[0].pos.firstLine == line1)
    m.undo()
    precondition(m.state.items[1].id == secondID)
    m.undo(false)
    precondition(m.state.items[0].id == secondID && m.state.items[0].pos.firstLine == line1)
    let projURL = dir.appendingPathComponent("ui-stacked.stillarc")
    try Project.write(m.state, to: projURL)
    let reloaded = try Project.loadSession(from: projURL)
    precondition(
      reloaded.items[0].pos.firstLine == line1 && reloaded.items[0].pos.secondLine == line2)
    let exported = try Output().save(reloaded.visible, reloaded.style, dir)
    precondition(!exported.isEmpty)
    m.openProject(at: projURL)
    await waitRender(600)
    precondition(m.projectURL == projURL && m.selectedTab == 5)
    try snap("UI-04-Movie-Stacked.png")

    m.mode(false)
    m.useFilm(.thirtyFive)
    await waitRender(550)
    try snap("UI-05-Film-Edges.png")

    m.useMark(.classic)
    await waitRender(550)
    try snap("UI-06-Watermark.png")

    m.preferences.theme = .light
    m.useMovie(.dialogue)
    await waitRender(600)
    try snap("UI-07-Light-Appearance.png")

    // Exercise the actual mailbox, including a burst of superseded requests.
    func waitForEdge(_ edge: Int) async throws {
      for _ in 0..<250 {
        if let image = m.preview, max(image.width, image.height) == edge { return }
        try await Task.sleep(nanoseconds: 20_000_000)
      }
      throw StudioError.problem("未收到预期尺寸的预览帧")
    }
    for i in 1...30 {
      m.place(interactive: true) { $0.x = Double(i) / 30 }
    }
    try await waitForEdge(1120)
    m.render(interactive: false)
    try await waitForEdge(1600)
    m.slide(true)
    m.set(\.brightness, 12)
    try await waitForEdge(1120)
    m.slide(false)
    try await waitForEdge(1600)
    print("Verified interactive and final preview delivery")
    m.samples()
    precondition(m.projectURL == nil && m.suggestedProjectName == "Stillarc.stillarc")
    m.undo()
    precondition(m.projectURL == projURL)
    m.undo(false)
    precondition(m.projectURL == nil)
    await waitRender()
    let existing = Set(NSApp.windows.filter { $0.isVisible })
    openPreferences()
    try await Task.sleep(nanoseconds: 600_000_000)
    guard let settings = NSApp.windows.first(where: { $0.isVisible && !existing.contains($0) && $0.canBecomeKey })
    else { throw StudioError.problem("未打开设置窗口") }
    let previous = m.preview
    for theme in [EditorTheme.system, .light, .dark] {
      m.preferences.theme = theme
      try await Task.sleep(nanoseconds: 120_000_000)
      precondition(NSApp.appearance?.name == theme.appearance?.name && m.preview === previous)
      if let target = theme.appearance {
        precondition(settings.effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]) == target.name)
      }
    }
    for _ in 0..<6 {
      m.preferences.theme = .light
      m.preferences.theme = .dark
    }
    try await Task.sleep(nanoseconds: 120_000_000)
    precondition(NSApp.appearance?.name == .darkAqua && m.preview === previous)
    try snap("UI-10-Settings.png", custom: settings)
    m.preferences.theme = .light
    m.preferences.format = .heic
    m.preferences.previewEdge = 800
    m.preferences.showSamples = false
    try await Task.sleep(nanoseconds: 180_000_000)
    precondition(m.output.format == .heic)
    let fresh = Studio(defaults: UserDefaults(suiteName: verifyUISuiteName!)!, migrateFromLegacy: false)
    precondition(fresh.preferences.theme == .light && fresh.photos.isEmpty && fresh.output.format == .heic && fresh.preferences.previewEdge == 800)
    m.render(interactive: true)
    try await waitForEdge(800)
    print("Verified live UI interactions, settings and snapshots")
    exit(0)
  } catch {
    fputs("UI verify failed: \(error)\n", stderr)
    exit(1)
  }
}
