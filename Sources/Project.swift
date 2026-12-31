import SwiftUI
import UniformTypeIdentifiers

// Store links to local originals. A project never writes to its source files.
struct Project: Codable {
  struct Entry: Codable { var path: String, pos: Placement, demo: Int? }
  var version = 1, items: [Entry], active: Int, style: Style, collage: Bool
  init(_ session: Session) {
    items = session.items.map { Entry(path: $0.url.path, pos: $0.pos, demo: $0.demo) }
    active = session.active
    style = session.style
    collage = session.collage
  }
  func validate() throws {
    let bad = StudioError.problem("不支持的工程版本或参数。")
    guard version == 1, items.indices.contains(active), !collage || items.count <= 30,
      items.count <= 10000
    else { throw bad }
    if let movie = style.cinema, !movie.valid || style.roll != nil { throw bad }
    if let r = style.roll, !Roll.valid(r) { throw bad }
    if let b = style.badge, !b.valid() { throw bad }
    if let f = style.adjustment, !f.valid { throw bad }
    guard (0...100).contains(style.overlayOpacity) else { throw bad }
    if let st = style.stamp {
      guard (0...100).contains(st.x), (0...100).contains(st.y), (2...70).contains(st.size) else {
        throw bad
      }
    }
    for e in items {
      let p = e.pos
      guard (1...5).contains(p.zoom), abs(p.x) <= 1, abs(p.y) <= 1, (0...3).contains(p.rotation),
        abs(p.dx) <= 1, abs(p.dy) <= 1, (0.29...2.51).contains(p.scale), abs(p.tilt) <= 90,
        e.demo.map({ demos.indices.contains($0) }) ?? e.path.hasPrefix("/")
      else { throw bad }
    }
    guard (0...24).contains(style.margin), (0...20).contains(style.radius),
      (0...8).contains(style.gap),
      (25...75).contains(style.split), (65...150).contains(style.typeSize),
      [style.opacity, style.vignette, style.grain, style.leak, style.strength].allSatisfy({
        (0...100).contains($0)
      }),
      [style.saturation, style.contrast, style.warmth, style.brightness].allSatisfy({
        abs($0) <= 100
      }),
      style.paper.count == 6, Int(style.paper, radix: 16) != nil
    else { throw bad }
  }
  private static func isFile(_ path: String) -> Bool {
    var directory: ObjCBool = false
    return FileManager.default.fileExists(atPath: path, isDirectory: &directory)
      && !directory.boolValue
  }

  func missingPaths() -> [String] {
    let originals = items.compactMap { $0.demo == nil ? $0.path : nil }
    let assets = [style.overlay, style.badge?.logo, style.lut].compactMap { $0 }
    var seen = Set<String>()
    return (originals + assets).filter { seen.insert($0).inserted && !Self.isFile($0) }
  }

  func relocated(searching directories: [URL]) -> Project {
    var seen = Set<URL>()
    let folders = directories.filter {
      $0.isFileURL && seen.insert($0.standardizedFileURL).inserted
    }
    guard !folders.isEmpty else { return self }
    var searched = Set<String>()
    var matches = [String: String]()
    var replacements = [String: String]()
    for path in missingPaths() {
      let name = (path as NSString).lastPathComponent
      guard !name.isEmpty, ![".", "..", "/"].contains(name) else { continue }
      if searched.insert(name).inserted {
        for folder in folders {
          let candidate = folder.appendingPathComponent(name, isDirectory: false).path
          if Self.isFile(candidate), FileManager.default.isReadableFile(atPath: candidate) {
            matches[name] = candidate
            break
          }
        }
      }
      replacements[path] = matches[name]
    }
    guard !replacements.isEmpty else { return self }
    var copy = self
    for i in items.indices where items[i].demo == nil {
      if let replacement = replacements[items[i].path] { copy.items[i].path = replacement }
    }
    if let path = style.overlay { copy.style.overlay = replacements[path] ?? path }
    if let path = style.badge?.logo { copy.style.badge?.logo = replacements[path] ?? path }
    if let path = style.lut { copy.style.lut = replacements[path] ?? path }
    return copy
  }

  func session() throws -> Session {
    try validate()
    let photos = try items.map { e -> Photo in
      let url = e.demo.flatMap(sampleURL) ?? URL(fileURLWithPath: e.path)
      guard var p = Photo.read(url, demo: e.demo, thumbnailEdge: items.count > 30 ? 360 : 480)
      else {
        throw StudioError.problem("无法读取「\(url.lastPathComponent)」，请把原片恢复到保存工程时的位置。")
      }
      p.pos = e.pos
      return p
    }
    for path in [style.overlay, style.badge?.logo].compactMap({ $0 })
    where Photo.read(URL(fileURLWithPath: path)) == nil {
      throw StudioError.problem("无法读取外部图片「" + (path as NSString).lastPathComponent + "」。")
    }
    if let path = style.lut {
      guard Self.isFile(path) else {
        throw StudioError.problem("找不到 LUT「\((path as NSString).lastPathComponent)」。")
      }
      _ = try Cube.load(path)
    }
    return Session(items: photos, active: active, style: style, collage: collage)
  }
  static func isProjectURL(_ url: URL) -> Bool {
    let ext = url.pathExtension.lowercased()
    return ext == "stillarc" || ext == "framebloom"
  }
  static func read(from url: URL) throws -> Project {
    guard FileManager.default.fileExists(atPath: url.path) else {
      throw StudioError.problem("找不到工程文件「\(url.lastPathComponent)」。")
    }
    guard let length = try url.resourceValues(forKeys: [.fileSizeKey]).fileSize,
      length < 16_000_000
    else { throw StudioError.problem("工程文件过大。") }
    let data = try Data(contentsOf: url)
    let project: Project
    do {
      project = try JSONDecoder().decode(Project.self, from: data)
    } catch {
      throw StudioError.problem("无法解析该工程文件，文件可能已损坏或格式不受支持。")
    }
    try project.validate()
    return project.relocated(searching: [url.deletingLastPathComponent()])
  }
  static func loadSession(from url: URL) throws -> Session {
    try read(from: url).session()
  }
  static func write(_ session: Session, to url: URL) throws {
    let project = Project(session)
    try project.validate()
    try JSONEncoder().encode(project).write(to: url, options: .atomic)
  }
}
extension Studio {
  func saveProject() {
    guard current != nil else { return }
    let p = NSSavePanel()
    p.nameFieldStringValue = projectURL?.lastPathComponent ?? suggestedProjectName
    if let dir = projectURL?.deletingLastPathComponent() { p.directoryURL = dir }
    p.canCreateDirectories = true
    p.message = "工程只保存原片、LUT、相框和水印图片的本地路径及编辑参数，请保留原文件。"
    p.allowedContentTypes = [
      UTType("studio.stillarc.project") ?? UTType(filenameExtension: "stillarc")!
    ]
    guard p.runModal() == .OK, let url = p.url else { return }
    do {
      try Project.write(state, to: url)
      projectURL = url
      suggestedProjectName = url.lastPathComponent
      notify("工程已保存")
    } catch { self.error = error.localizedDescription }
  }
  func openProject() {
    let p = NSOpenPanel()
    p.allowedContentTypes = [
      UTType("studio.stillarc.project"),
      UTType("studio.framebloom.project"),
      UTType(filenameExtension: "stillarc"),
      UTType(filenameExtension: "framebloom"),
    ].compactMap { $0 }
    p.prompt = "打开工程"
    guard p.runModal() == .OK, let url = p.url else { return }
    openProject(at: url)
  }
  func openProject(at url: URL) {
    guard busy.isEmpty else { return }
    loadProject(at: url)
  }

  private func loadProject(at url: URL, retry: Project? = nil, folders: [URL] = []) {
    busy = "正在打开工程…"
    DispatchQueue.global(qos: .userInitiated).async {
      do {
        let project = try retry?.relocated(searching: folders) ?? Project.read(from: url)
        if retry == nil {
          let missing = project.missingPaths()
          if let first = missing.first {
            DispatchQueue.main.async {
              self.busy = ""
              let firstName = (first as NSString).lastPathComponent
              let panel = NSOpenPanel()
              panel.canChooseDirectories = true
              panel.canChooseFiles = false
              panel.allowsMultipleSelection = true
              panel.prompt = "重新定位"
              panel.message = "找不到「\(firstName)」等 \(missing.count) 个外部文件。请选择原片或素材现在所在的文件夹。"
              guard panel.runModal() == .OK else {
                self.notify("已取消打开工程")
                return
              }
              self.loadProject(at: url, retry: project, folders: panel.urls)
            }
            return
          }
        }
        let session = try project.session()
        DispatchQueue.main.async {
          self.busy = ""
          self.install(session, from: url)
          if retry != nil { self.notify("已重新定位外部文件并打开工程") }
        }
      } catch {
        DispatchQueue.main.async {
          self.busy = ""
          self.error = error.localizedDescription
        }
      }
    }
  }

  private func install(_ session: Session, from url: URL) {
    let isLegacy = url.pathExtension.lowercased() == "framebloom"
    change(replacingProject: true) { $0 = session }
    zoom = 1
    compare = false
    if isLegacy {
      projectURL = nil
      suggestedProjectName =
        url.deletingPathExtension().lastPathComponent + ".stillarc"
      notify("已打开旧版工程，保存时将另存为 .stillarc")
    } else {
      projectURL = url
      suggestedProjectName = url.lastPathComponent
    }
    if session.style.cinema != nil {
      panel = .movie
      selectedTab = 5
    } else if session.collage {
      panel = .layout
      selectedTab = session.style.roll != nil ? 3 : 0
    } else if session.style.roll != nil {
      panel = .film
      selectedTab = 3
    } else if session.style.badge != nil {
      panel = .badge
      selectedTab = 4
    } else {
      panel = .frames
      selectedTab = 0
    }
  }
}
