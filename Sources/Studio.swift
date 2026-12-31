import MosaikkCore
import SwiftUI
import UniformTypeIdentifiers

enum Panel: String, CaseIterable {
  case layout = "布局"
  case movie = "电影"
  case frames = "相框"
  case film = "胶卷"
  case badge = "水印"
  case looks = "调色"
  case presets = "预设"
  var icon: String {
    switch self {
    case .layout: return "rectangle.3.group"
    case .movie: return "movieclapper"
    case .frames: return "photo.artframe"
    case .film: return "film"
    case .badge: return "camera.aperture"
    case .looks: return "camera.filters"
    case .presets: return "bookmark"
    }
  }
}
struct Output {
  var format = ExportFormat.jpeg, edge = 0, quality = 94.0, batch = false, split = false,
    byCamera = false, keepCamera = false
  func length(_ photos: [Photo], _ s: Style) -> Int {
    if edge > 0 { return edge }
    if photos.count > 1 { return 4096 }
    guard let p = photos.first else { return 2048 }
    let r = Board.make(photos, s, 10000).photoArea
    return min(9000, Int(round(Double(max(p.width, p.height)) * 10000 / max(r.width, r.height))))
  }
  func save(_ photos: [Photo], _ s: Style, _ folder: URL) throws -> [URL] {
    let image = try Render.paint(photos, s, length(photos, s))
    let name = photos.count > 1 ? "拼图" : String(photos[0].name.prefix(80))
    var results = [URL]()
    let n = split ? 3 : 1
    for i in 0..<(n * n) {
      let x = i % n
      let y = i / n
      let box = CGRect(
        x: x * image.width / n, y: y * image.height / n,
        width: (x + 1) * image.width / n - x * image.width / n,
        height: (y + 1) * image.height / n - y * image.height / n)
      guard let crop = n == 1 ? image : image.cropping(to: box),
        let data = encode(crop, photos: photos)
      else { throw StudioError.problem("编码失败，请更换格式或减小尺寸。") }
      let base = name + "_Stillarc" + (split ? "_0\(i+1)" : "")
      var index = 1
      while true {
        let dest = folder.appendingPathComponent(base + (index == 1 ? "" : "_\(index)"))
          .appendingPathExtension(format == .jpeg ? "jpg" : format.rawValue)
        do {
          try data.write(to: dest, options: .withoutOverwriting)
          results.append(dest)
          break
        } catch let err as NSError
          where err.domain == NSCocoaErrorDomain && err.code == NSFileWriteFileExistsError
        { index += 1 }
      }
    }
    return results
  }
}

final class Studio: ObservableObject {
  @Published var state = Session()
  @Published var panel = Panel.frames
  private struct PreviewFrame {
    let image: CGImage
    let board: Board
    let style: Style
  }
  @Published private var frame: PreviewFrame?
  var preview: CGImage? { frame?.image }
  var previewBoard: Board { frame?.board ?? Board.make(photos, style, 1600) }

  // Derived from the delivered frame so the transition never starts on a stale image.
  // Exclude continuous settings such as crop, zoom, grain and exposure.
  var previewIdentity: [String?] {
    guard let s = frame?.style else { return [] }
    return [s.cinema?.kind.rawValue, s.roll?.gauge.rawValue, s.roll?.stock,
            s.badge?.kind.rawValue, s.frame.rawValue, s.stock, s.look.rawValue,
            s.template, s.lut, s.overlay, s.layout.rawValue]
  }

  // Only retain finished previews for the same ordered, positioned photos.
  private var recentFrames = [PreviewFrame]()
  private var framePhotos = [Photo]()
  private var measuredSize: (edge: Int, size: CGSize)?
  var previewExportSize: CGSize {
    if let measuredSize, measuredSize.edge == output.edge { return measuredSize.size }
    let list = photos
    let size = Board.make(list, style, output.length(list, style)).size
    measuredSize = (output.edge, size)
    return size
  }

  private func remember(_ result: PreviewFrame) {
    recentFrames.removeAll { $0.style == result.style }
    recentFrames.insert(result, at: 0)
    var bytes = recentFrames.reduce(0) { $0 + $1.image.bytesPerRow * $1.image.height }
    while bytes > 48 * 1024 * 1024 || recentFrames.count > 6 {
      let image = recentFrames.removeLast().image
      bytes -= image.bytesPerRow * image.height
    }
  }
  @Published var busy = ""
  @Published var error = ""
  @Published var toast = ""
  @Published var output = Output()
  @Published var showFind = false
  @Published var focusMode = false
  private var sliding = false
  func slide(_ active: Bool) {
    guard active != sliding else { return }
    sliding = active
    if !active { render() }
  }
  @Published var showExport = false
  @Published var showPreset = false
  @Published var showAbout = false
  @Published var presets = [Preset]()
  // Only workspace replacements change the save destination on undo.
  struct HistoryEntry {
    let session: Session
    let destination: (url: URL?, name: String)?
  }
  @Published var history = [HistoryEntry]()
  @Published var redoList = [HistoryEntry]()
  @Published var zoom = 1.0
  @Published var compare = false
  @Published var projectURL: URL?
  @Published var suggestedProjectName = "Stillarc.stillarc"
  @Published var showLibrary = true
  @Published var showInspector = true
  let preferences: EditorPreferences
  @Published var stars = Set<String>()
  private let defaults: UserDefaults
  func favorite(_ key: String) {
    if stars.contains(key) { stars.remove(key) } else { stars.insert(key) }
    defaults.set(Array(stars), forKey: "stars")
  }
  @Published var selectedTab = 0
  private let queue = DispatchQueue(label: "studio.draw", qos: .userInitiated)
  private struct RenderJob {
    let gen: UInt64
    let photos: [Photo]
    let style: Style
    let edge: Int
    let cacheable: Bool
  }
  private let renderLock = NSLock()
  private var renderGen: UInt64 = 0, displayedGen: UInt64 = 0
  private var isRendering = false
  private var queuedRender: RenderJob?
  private var ticket = UUID(), messageID = UUID(),
    lastChange = Date.distantPast, key = ""
  var style: Style { state.style }
  var photos: [Photo] { state.visible }
  var current: Photo? { state.current }
  var activeIndex: Int { state.collage ? state.active : 0 }
  var isFree: Bool {
    state.collage && style.cinema?.stacked != true && style.layout == .free && photos.count > 1
      && (style.roll?.strip ?? .one) == .one
  }
  @discardableResult
  static func migratePreferences(to prefs: UserDefaults, from oldDomain: [String: Any]?) -> Bool {
    guard !prefs.bool(forKey: "didMigrateV1") else { return false }
    if let old = oldDomain {
      if prefs.object(forKey: "stars") == nil, let list = old["stars"] as? [String] {
        prefs.set(list, forKey: "stars")
      }
      if prefs.object(forKey: "savedStyles") == nil,
        let data = old["savedStyles"] as? Data,
        (try? JSONDecoder().decode([Preset].self, from: data)) != nil
      {
        prefs.set(data, forKey: "savedStyles")
      }
    }
    prefs.set(true, forKey: "didMigrateV1")
    return true
  }
  init(defaults: UserDefaults = .standard, migrateFromLegacy: Bool = true) {
    self.defaults = defaults
    preferences = EditorPreferences(defaults: defaults)
    output = Output(format: preferences.format, edge: preferences.edge, quality: preferences.quality)
    if migrateFromLegacy && !CommandLine.arguments.contains("--verify")
      && !CommandLine.arguments.contains("--verify-ui")
      && !CommandLine.arguments.contains("--render-samples")
    {
      Self.migratePreferences(
        to: defaults, from: defaults.persistentDomain(forName: "studio.framebloom.editor"))
    }
    stars = Set(defaults.stringArray(forKey: "stars") ?? [])
    if let data = defaults.data(forKey: "savedStyles"),
      let p = try? JSONDecoder().decode([Preset].self, from: data)
    {
      presets = p
    }
    if preferences.showSamples { samples() }
  }
  func samples() {
    let items = demos.indices.compactMap { i in sampleURL(i).flatMap { Photo.read($0, demo: i) } }
    var opening = Style()
    opening.movie(.dialogue)
    change(replacingProject: true) { $0 = Session(items: items, style: opening) }
    panel = .movie
    selectedTab = 5
    zoom = 1
    compare = false
    if history.first?.session.items.isEmpty == true && history.count == 1 { history = [] }
  }
  func notify(_ s: String) {
    let id = UUID()
    messageID = id
    toast = s
    DispatchQueue.main.asyncAfter(deadline: .now() + 2.6) {
      if self.messageID == id { self.toast = "" }
    }
  }
  private func startSelectionChanged(_ other: Session) -> Bool {
    return other.style != state.style || other.current != state.current
  }
  private func snapshot(_ replacingProject: Bool) -> HistoryEntry {
    HistoryEntry(
      session: state, destination: replacingProject ? (projectURL, suggestedProjectName) : nil)
  }
  func change(
    _ label: String = "", replacingProject: Bool = false, interactive: Bool = false,
    _ update: (inout Session) -> Void
  ) {
    var next = state
    update(&next)
    if next == state { return }
    if !replacingProject && next.items.count != state.items.count
      && next.style.template == state.style.template
    {
      next.style.template = nil
    }
    if startSelectionChanged(next) { compare = false }
    if label.isEmpty || key != label || Date().timeIntervalSince(lastChange) > 0.5 {
      history.append(snapshot(replacingProject || next.items.isEmpty))
      if history.count > 35 { history.removeFirst() }
    }
    if replacingProject || next.items.isEmpty {
      projectURL = nil
      suggestedProjectName = "Stillarc.stillarc"
    }
    redoList = []
    key = label
    lastChange = Date()
    ticket = UUID()
    state = next
    render(interactive: interactive || sliding)
  }
  func set<T>(_ k: WritableKeyPath<Style, T>, _ value: T) {
    change(String(describing: k)) { $0.style[keyPath: k] = value }
  }
  func bind<T>(_ k: WritableKeyPath<Style, T>) -> Binding<T> {
    Binding(get: { self.style[keyPath: k] }, set: { self.set(k, $0) })
  }
  func pos<T>(_ k: WritableKeyPath<Placement, T>, _ fallback: T) -> Binding<T> {
    Binding(
      get: { self.current?.pos[keyPath: k] ?? fallback },
      set: { v in self.place { $0[keyPath: k] = v } })
  }
  func place(interactive: Bool = false, _ update: (inout Placement) -> Void) {
    guard current != nil else { return }
    change("pos\(state.active)", interactive: interactive) { update(&$0.items[$0.active].pos) }
  }
  func undo(_ back: Bool = true) {
    guard let entry = back ? history.popLast() : redoList.popLast() else { return }
    let reverse = snapshot(entry.destination != nil)
    if back { redoList.append(reverse) } else { history.append(reverse) }
    ticket = UUID()
    state = entry.session
    if let destination = entry.destination {
      projectURL = destination.url
      suggestedProjectName = destination.name
    }
    key = ""
    compare = false
    if !state.collage && panel == .layout { panel = .frames }
    render()
  }
  // Capture the session on the main thread. Only the mailbox and counters cross queues.
  func render(interactive: Bool = false) {
    let list = photos
    let settings = style
    measuredSize = nil
    if list != framePhotos || !zip(list, framePhotos).allSatisfy({
      $0.batchIndex == $1.batchIndex && $0.metadata == $1.metadata && $0.demo == $1.demo
    }) {
      recentFrames.removeAll()
      framePhotos = list
    }
    let cacheable = !interactive && settings.lut == nil && settings.overlay == nil
      && settings.badge?.logo == nil
    let hit = cacheable ? recentFrames.first { $0.style == settings } : nil
    let launch = renderLock.withLock {
      renderGen += 1
      // A new template invalidates older work. During dragging allow intermediate frames.
      if !interactive { displayedGen = renderGen }
      if list.isEmpty || hit != nil {
        queuedRender = nil
        displayedGen = renderGen
        return false
      }
      queuedRender = RenderJob(
        gen: renderGen, photos: list, style: settings,
        edge: interactive ? preferences.previewEdge : 1600, cacheable: cacheable)
      guard !isRendering else { return false }
      isRendering = true
      return true
    }
    if list.isEmpty { frame = nil }
    if let hit {
      remember(hit)
      frame = hit
    }
    if launch { queue.async { self.drainRenders() } }
  }

  private func nextRender() -> RenderJob? {
    renderLock.withLock {
      guard let job = queuedRender else {
        isRendering = false
        return nil
      }
      queuedRender = nil
      return job
    }
  }

  private func drainRenders() {
    while let job = nextRender() {
      let result = Result {
        try autoreleasepool {
          let board = Board.make(job.photos, job.style, job.edge)
          let image = try Render.paint(job.photos, job.style, job.edge, preview: true, board: board)
          return PreviewFrame(image: image, board: board, style: job.style)
        }
      }
      DispatchQueue.main.async {
        let deliver = self.renderLock.withLock {
          guard job.gen >= self.displayedGen else { return false }
          if case .failure = result, job.gen != self.renderGen { return false }
          self.displayedGen = job.gen
          return true
        }
        guard deliver else { return }
        switch result {
        case .success(let result):
          if job.cacheable && self.renderLock.withLock({ job.gen == self.renderGen }) {
            self.remember(result)
          }
          self.frame = result
        case .failure(let error):
          self.frame = nil
          self.error = error.localizedDescription
        }
      }
    }
  }

  func mode(_ collage: Bool) {
    if collage && state.items.count > 30 {
      error = "拼图最多支持 30 张照片。请移除部分照片后再试。"
      return
    }
    change { $0.collage = collage }
    selectedTab = 0
    panel = collage ? .layout : .frames
    zoom = 1
    compare = false
  }
  func select(_ i: Int) {
    guard state.items.indices.contains(i), i != state.active else { return }
    ticket = UUID()
    state.active = i
    key = ""
    if !state.collage { render() }
  }
  func remove() {
    guard current != nil else { return }
    change { v in
      v.items.remove(at: v.active)
      v.active = max(0, min(v.items.count - 1, v.active))
    }
  }
  @discardableResult
  func reorder(_ source: UUID, onto destination: UUID) -> Bool {
    guard source != destination,
      let from = state.items.firstIndex(where: { $0.id == source }),
      let to = state.items.firstIndex(where: { $0.id == destination })
    else { return false }
    change { session in
      let photo = session.items.remove(at: from)
      session.items.insert(photo, at: to)
      session.active = to
    }
    return true
  }
  func move(_ offset: Int) {
    let i = state.active
    let j = i + offset
    if state.items.indices.contains(j) {
      change {
        $0.items.swapAt(i, j)
        $0.active = j
      }
    }
  }
  func pick() {
    let panel = NSOpenPanel()
    panel.allowedContentTypes = [.image]
    panel.canChooseDirectories = true
    panel.allowsMultipleSelection = true
    panel.prompt = "导入"
    if panel.runModal() == .OK { add(panel.urls) }
  }
  func add(_ urls: [URL]) {
    if let projectURL = urls.first(where: Project.isProjectURL) {
      openProject(at: projectURL)
      return
    }
    guard busy.isEmpty else { return }
    busy = "正在读取照片…"
    DispatchQueue.global(qos: .userInitiated).async {
      let files = urls.flatMap { url -> [URL] in
        if (try? url.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) == true {
          return
            ((try? FileManager.default.contentsOfDirectory(
              at: url, includingPropertiesForKeys: nil, options: .skipsHiddenFiles)) ?? []).filter {
              UTType(filenameExtension: $0.pathExtension)?.conforms(to: .image) == true
            }.sorted {
              $0.lastPathComponent.localizedStandardCompare($1.lastPathComponent)
                == .orderedAscending
            }
        }
        return [url]
      }
      let items = files.compactMap { url in
        autoreleasepool { Photo.read(url, thumbnailEdge: files.count > 30 ? 360 : 480) }
      }
      DispatchQueue.main.async {
        self.busy = ""
        guard !items.isEmpty else {
          self.error = "未读到支持的照片。请选择 JPEG、HEIC、PNG 或 TIFF 等图片。"
          return
        }
        self.change { st in
          st.items.removeAll { $0.demo != nil }
          st.active = st.items.count
          st.items += items
          if st.items.count > 30 { st.collage = false }
        }
        if !self.state.collage && self.panel == .layout { self.panel = .frames }
        self.zoom = 1
        self.compare = false
        self.notify(
          "已导入 \(items.count) 张"
            + (files.count > items.count ? "，跳过 \(files.count-items.count) 个文件" : ""))
      }
    }
  }
  func fitSubject() {
    guard let p = current else { return }
    let request = ticket
    DispatchQueue.global().async {
      let point = ImageFiles.focus(of: p.thumb)
      DispatchQueue.main.async {
        guard self.ticket == request, self.current == p else { return }
        guard var pt = point else {
          self.notify("未识别到清晰主体")
          return
        }
        for _ in 0..<p.pos.rotation { pt = CGPoint(x: 1 - pt.y, y: pt.x) }
        if p.pos.flip { pt.x = 1 - pt.x }
        let cells = Board.make(self.photos, self.style, 1600).cells
        guard cells.indices.contains(self.activeIndex) else { return }
        let r = cells[self.activeIndex]
        let w = max(r.width, r.height * p.ratio) * p.pos.zoom
        let h = w / p.ratio
        self.place {
          $0.x = ((1 - 2 * pt.x) * w / max(0.01, w - r.width)).bound(-1, 1)
          $0.y = ((1 - 2 * pt.y) * h / max(0.01, h - r.height)).bound(-1, 1)
        }
        self.notify("已按主体位置构图")
      }
    }
  }
  func bindCamera(_ preset: Preset) {
    guard let camera = current?.camera, !camera.isEmpty else {
      notify("这张照片没有相机型号，请导入带 EXIF 的原片")
      return
    }
    let remove = preset.camera == camera
    for i in presets.indices {
      if presets[i].camera == camera { presets[i].camera = nil }
      if presets[i].id == preset.id { presets[i].camera = remove ? nil : camera }
    }
    savePresets()
    notify(remove ? "已取消绑定" : "已绑定 " + camera)
  }
  func importOverlay() {
    let panel = NSOpenPanel()
    panel.allowedContentTypes = [.png]
    panel.prompt = "载入透明相框"
    guard panel.runModal() == .OK, let url = panel.url else { return }
    guard let p = Photo.read(url),
      [CGImageAlphaInfo.first, .last, .premultipliedFirst, .premultipliedLast].contains(
        p.thumb.alphaInfo)
    else {
      error = "请选择中间留有透明区域的 PNG 边框。"
      return
    }
    change { $0.style.overlay = url.path }
  }
  func importLUT() {
    guard busy.isEmpty else { return }
    let p = NSOpenPanel()
    p.allowedContentTypes = [UTType(filenameExtension: "cube") ?? .data]
    guard p.runModal() == .OK, let url = p.url else { return }
    busy = "正在解析 LUT…"
    DispatchQueue.global().async {
      do {
        _ = try Cube.load(url.path)
        DispatchQueue.main.async {
          self.busy = ""
          self.change {
            $0.style.look = .natural
            $0.style.stock = nil
            $0.style.lut = url.path
          }
        }
      } catch {
        DispatchQueue.main.async {
          self.busy = ""
          self.error = error.localizedDescription
        }
      }
    }
  }
  func savePresets() {
    defaults.set(try? JSONEncoder().encode(presets), forKey: "savedStyles")
  }
  func apply(_ p: Preset) {
    if let path = p.style.badge?.logo, !FileManager.default.fileExists(atPath: path) {
      error = "水印图片已移动，请恢复文件后重试。"
      return
    }
    if let path = p.style.overlay, !FileManager.default.fileExists(atPath: path) {
      error = "预设引用的 PNG 边框已移动。"
      return
    }
    if let path = p.style.lut, !FileManager.default.fileExists(atPath: path) {
      error = "找不到预设引用的 LUT，请恢复文件后再试。"
      return
    }
    change { $0.style = p.style }
    if p.style.cinema != nil {
      panel = .movie
      selectedTab = 5
    }
  }
  func export() {
    guard busy.isEmpty else { return }
    let p = NSOpenPanel()
    p.canChooseFiles = false
    p.canChooseDirectories = true
    p.canCreateDirectories = true
    p.prompt = "导出到此处"
    guard p.runModal() == .OK, let folder = p.url else { return }
    showExport = false
    var options = output
    if state.collage { options.keepCamera = false }
    let settings = options
    let groups =
      settings.batch && !state.collage
      ? state.items.enumerated().map { i, p -> [Photo] in
        var v = p
        v.batchIndex = i
        return [v]
      } : [photos]
    let s = style
    let rules = presets.filter { $0.camera != nil }
    let applyCamera = settings.batch && settings.byCamera && !state.collage
    busy = "正在导出…"
    DispatchQueue.global(qos: .userInitiated).async {
      var files = [URL]()
      var errors = [String]()
      for (i, group) in groups.enumerated() {
        DispatchQueue.main.async { self.busy = "正在导出  \(i+1) / \(groups.count)" }
        do {
          files += try autoreleasepool {
            let picked =
              applyCamera ? rules.first(where: { $0.camera == group.first?.camera })?.style : nil
            return try settings.save(group, picked ?? s, folder)
          }
        } catch {
          errors.append(error.localizedDescription)
        }
      }
      let done = files
      let failed = errors
      DispatchQueue.main.async {
        self.busy = ""
        if !done.isEmpty {
          NSWorkspace.shared.activateFileViewerSelecting(done)
          self.notify("已导出 \(done.count) 张图片")
        }
        if let reason = failed.first { self.error = "\(failed.count) 项导出失败。\(reason)" }
      }
    }
  }
}
