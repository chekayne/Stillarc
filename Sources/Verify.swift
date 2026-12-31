import Foundation
import ImageIO
import MosaikkCore

func verifyStudio() {
  do {
    let path = URL(fileURLWithPath: CommandLine.arguments.last!)
    try FileManager.default.createDirectory(at: path, withIntermediateDirectories: true)
    let photos = try (0..<3).map { i -> Photo in
      guard let url = sampleURL(i), let p = Photo.read(url, demo: i) else {
        throw StudioError.problem("missing demo")
      }
      return p
    }
    try verifyCinema(photos, path)
    try verifyNewFeatures(photos, path)
    try verifyMigration(photos, path)
    try verifySubtitleWorkflows(photos, path)
    try verifyPortabilityAndPerformance(photos, path)
    var s = Style()
    var o = Output()
    o.edge = 1200
    for f in Frame.allCases {
      s.use(f)
      let files = try o.save([photos[0]], s, path)
      guard let r = Photo.read(files[0]), max(r.width, r.height) == 1200 else {
        fatalError("frame \(f)")
      }
      print(f, files[0].lastPathComponent)
    }
    s = Style()
    for (i, l) in Layout.allCases.enumerated() {
      s.layout = l
      s.look = Look.allCases[i]
      s.grain = 47
      s.leak = 42
      let b = Board.make(photos, s, 1200)
      precondition(
        b.cells.count == photos.count && b.cells.allSatisfy { $0.width > 0 && $0.height > 0 })
      _ = try o.save(photos, s, path)
    }
    for t in Templates.all
    where t.spec != nil {
      var style = Style()
      style.template = t.id
      let b = Board.make(Array(repeating: photos[0], count: t.count), style, 1200)
      precondition(b.cells.count == t.count)
    }
    for format in ExportFormat.allCases {
      o.format = format
      o.split = true
      let urls = try o.save([photos[2]], Style(), path)
      precondition(urls.count == 9 && urls.allSatisfy { Photo.read($0) != nil })
    }
    precondition(Stock.all.count == 49)
    for stock in Stock.all {
      var style = Style()
      style.stock = stock.id
      _ = try Render.paint([photos[0]], style, 220, preview: true)
    }
    for r in Recipe.all { _ = try Render.paint([photos[0]], r.style, 320, preview: true) }
    for sticker in Stickers.all {
      var style = Style()
      style.stamp = Stamp(id: sticker.id)
      _ = try Render.paint([photos[0]], style, 220, preview: true)
    }
    for t in Templates.all where t.family == .shapes {
      var style = Style()
      style.template = t.id
      let list = (0..<t.count).map { photos[$0 % 3] }
      _ = try Render.paint(list, style, 440, preview: true)
    }
    print("Catalogs", Templates.all.count, Stickers.all.count, Stock.all.count, Recipe.all.count)
    let cube = path.appendingPathComponent("test.cube")
    try writeTestCube(to: cube)
    s.lut = cube.path
    _ = try Render.paint(photos, s, 1080)
    let doc = Project(Session(items: photos, active: 2, style: s, collage: true))
    let restored = try JSONDecoder().decode(Project.self, from: JSONEncoder().encode(doc)).session()
    precondition(restored.items.count == 3 && restored.style == s && restored.active == 2)
    for look in Look.allCases {
      var v = Style()
      v.look = look
      _ = try Render.paint([photos[0]], v, 640)
    }
    print(
      "Verified project round trip, looks, frames, layouts, templates, JPEG/PNG/HEIC slices and cube"
    )
  } catch {
    print(error)
    exit(1)
  }
}

private func writeTestCube(to cube: URL) throws {
  try "LUT_3D_SIZE 2\n0 0 0\n1 0 0\n0 1 0\n1 1 0\n0 0 1\n1 0 1\n0 1 1\n1 1 1\n".write(
    to: cube, atomically: true, encoding: .utf8)
}

func verifyPortabilityAndPerformance(_ photos: [Photo], _ path: URL) throws {
  let fm = FileManager.default
  let folder = path.appendingPathComponent("portable", isDirectory: true)
  let assets = path.appendingPathComponent("assets", isDirectory: true)
  let originals = path.appendingPathComponent("originals", isDirectory: true)
  for dir in [folder, assets, originals] {
    try fm.createDirectory(at: dir, withIntermediateDirectories: true)
  }
  let photo = folder.appendingPathComponent("source.png")
  let logo = folder.appendingPathComponent("logo.png")
  let overlay = folder.appendingPathComponent("overlay.png")
  let lut = folder.appendingPathComponent("test.cube")
  try fm.copyItem(at: photos[0].url, to: photo)
  try fm.copyItem(at: photos[1].url, to: logo)
  try fm.copyItem(at: photos[2].url, to: overlay)
  try writeTestCube(to: lut)
  func old(_ url: URL) -> String {
    folder.appendingPathComponent("old").appendingPathComponent(url.lastPathComponent).path
  }
  var style = Style()
  style.badge = Badge(.logo)
  style.badge?.logo = old(logo)
  style.overlay = old(overlay)
  style.overlayOpacity = 15
  style.lut = old(lut)
  var project = Project(Session(items: photos, style: style))
  project.items[0].demo = nil
  project.items[0].path = old(photo)
  project.items[1].path = old(photo) // Demo references must remain untouched.
  project.items.append(project.items[0])
  precondition(project.missingPaths() == [old(photo), old(overlay), old(logo), old(lut)])
  let url = folder.appendingPathComponent("portable.stillarc")
  try JSONEncoder().encode(project).write(to: url)
  let restored = try Project.loadSession(from: url)
  precondition(restored.items[0].url.path == photo.path && restored.items[3].url.path == photo.path)
  precondition(restored.items[1].demo == 1 && restored.style.overlay == overlay.path)
  precondition(restored.style.lut == lut.path && restored.style.badge?.logo == logo.path)
  _ = try Render.paint(restored.visible, restored.style, 800)

  for file in [photo, logo, overlay, lut] {
    let target = file == photo ? originals : assets
    try fm.moveItem(at: file, to: target.appendingPathComponent(file.lastPathComponent))
  }
  let unresolved = try Project.read(from: url)
  precondition(unresolved.missingPaths().count == 4)
  let partial = unresolved.relocated(searching: [assets])
  precondition(partial.missingPaths() == [old(photo)])
  do {
    _ = try partial.session()
    preconditionFailure("Expected missing original")
  } catch { precondition(error.localizedDescription.contains("source.png")) }
  try fm.copyItem(at: assets.appendingPathComponent("logo.png"),
                  to: originals.appendingPathComponent("logo.png"))
  let found = unresolved.relocated(searching: [originals, originals, assets])
  precondition(found.missingPaths().isEmpty && found.items[1].path == old(photo))
  precondition(found.style.badge?.logo == originals.appendingPathComponent("logo.png").path)
  precondition(found.relocated(searching: [assets]).style == found.style)
  _ = try found.session()

  let list = (0..<30).map { index -> Photo in
    var p = photos[index % photos.count]
    p.id = UUID()
    p.batchIndex = index
    return p
  }
  var sheet = Style()
  sheet.roll = Roll(.thirtyFive)
  sheet.roll?.strip = .sheet
  var movie = Style()
  movie.movie(.dialogue)
  movie.cinema?.stacked = true
  for (name, settings) in [("grid", Style()), ("contact", sheet), ("stack", movie)] {
    let board = Board.make(list, settings, 1600)
    let bounds = CGRect(origin: .zero, size: board.size).insetBy(dx: -0.5, dy: -0.5)
    precondition(board.cells.count == 30 && board.cells.allSatisfy {
      $0.size.width > 0 && $0.size.height > 0 && bounds.contains($0)
    })
    if name == "contact" { precondition(board.tiles.count == 30) }
    if name == "stack" {
      precondition(zip(board.cells, board.cells.dropFirst()).allSatisfy { $0.maxY <= $1.minY })
    }
    Photo.cache.removeAllObjects()
    Render.gradeCache.removeAllObjects()
    let start = ContinuousClock.now
    let image = try Render.paint(list, settings, 1600, preview: true)
    let elapsed = start.duration(to: .now)
    let cached = list.filter { Photo.cache.object(forKey: $0.id.uuidString as NSString) != nil }.count
    print("Preview 30", name, image.width, image.height, elapsed, "HD cached", cached)
    precondition(image.width == Int(board.size.width) && image.height == Int(board.size.height))
    if name == "stack" { precondition(cached == 0) }
  }
  try verifyDragPreview(photos, path)
  let start = ContinuousClock.now
  let preview = try Render.paint([list[0]], Style(), 1600, preview: true)
  precondition(max(preview.width, preview.height) == 1600)
  var output = Output()
  output.edge = 2048
  let files = try output.save([list[0]], Style(), folder)
  guard let result = Photo.read(files[0]), max(result.width, result.height) == 2048 else {
    throw StudioError.problem("单图导出尺寸错误")
  }
  print("Verified relocation, single preview and JPEG export", start.duration(to: .now))
}

private func verifyDragPreview(_ photos: [Photo], _ path: URL) throws {
  var style = Style()
  style.movie(.dialogue)
  style.layout = .cover
  style.stock = "portra400"
  style.grain = 15
  precondition(Stock.find(style.stock) != nil)
  let photo = photos[0]
  func grade(_ settings: Style) throws -> CGImage {
    try Render.previewGrade(photo.thumb, photo: photo, style: settings)
  }
  func pixels(_ image: CGImage) -> Data {
    guard let data = image.dataProvider?.data else { preconditionFailure("No pixels") }
    return data as Data
  }
  let first = try grade(style)
  var changed = style
  changed.cinema?.bars = 25
  changed.cinema?.line1 = "重新构图"
  let hit = try grade(changed)
  precondition(first === hit)
  changed.contrast = 65
  let contrast = try grade(changed)
  precondition(first !== contrast && pixels(first) != pixels(contrast))
  changed = style
  changed.grain = 0
  let clean = try grade(changed)
  let uncached = try Render.adjust(photo.thumb, changed)
  precondition(first !== clean && pixels(clean) == pixels(uncached))
  precondition(pixels(first) != pixels(clean))
  print("Grain 15 vs 0 pixels differ:", pixels(first) != pixels(clean))
  changed.roll = Roll(.thirtyFive)
  changed.roll?.stock = "trix400"
  let normal = try grade(changed)
  precondition(normal === clean)
  changed.roll?.invert = true
  let mono = try grade(changed)
  changed.roll?.stock = "portra400"
  let color = try grade(changed)
  precondition(mono !== color && pixels(mono) != pixels(color))

  let lut = path.appendingPathComponent("refresh.cube")
  try writeTestCube(to: lut)
  var custom = Style()
  custom.lut = lut.path
  let before = try grade(custom)
  let black = "LUT_3D_SIZE 2\n" + String(repeating: "0 0 0\n", count: 8)
  try black.write(to: lut, atomically: true, encoding: .utf8)
  try FileManager.default.setAttributes([.modificationDate: Date(timeIntervalSince1970: 100)],
                                        ofItemAtPath: lut.path)
  let after = try grade(custom)
  precondition(pixels(before) != pixels(after))

  var scene = Session(items: photos, style: style, collage: true)
  // Simulate a drag starting from an already displayed full-resolution preview.
  _ = try Render.paint(scene.visible, style, 1600, preview: true)
  let start = ContinuousClock.now
  for i in 0..<30 {
    let offset = Double(i) / 29 * 2 - 1
    scene.items[0].pos.x = offset
    scene.items[0].pos.y = -offset
    let frame = try Render.paint(scene.visible, style, 1120, preview: true)
    precondition(max(frame.width, frame.height) == 1120)
  }
  let duration = start.duration(to: .now)
  print("Portra 400 drag 30 frames", duration, "average", duration / 30)
}

func verifyCinema(_ photos: [Photo], _ path: URL) throws {
  for (i, kind) in MovieKind.allCases.enumerated() {
    var s = Style()
    s.movie(kind)
    let p = photos[i % photos.count]
    let b = Board.make([p], s, 1200)
    precondition(abs(b.photoArea.width / b.photoArea.height - kind.defaults.ratio(p.ratio)) < 0.001)
    let image = try Render.paint([p], s, 1200)
    try ImageFiles.encode(image, as: .jpeg, quality: 0.95)!.write(
      to: path.appendingPathComponent("Movie-" + kind.rawValue + ".jpg"))
    let encoded = try JSONEncoder().encode(Project(Session(items: [p], style: s)))
    let decoded = try JSONDecoder().decode(Project.self, from: encoded).session()
    precondition(decoded.style == s)
    s.cinema?.shape = .vertical
    s.cinema?.fit = true
    s.cinema?.bars = 24
    s.cinema?.line1 = "{{file}}"
    s.badge = Badge(.rightBar)
    let board = Board.make(photos, s, 600)
    precondition(
      board.cells.count == 3
        && board.cells.allSatisfy {
          $0.minX >= -1 && $0.maxX <= board.size.width + 1 && $0.minY >= -1
            && $0.maxY <= board.size.height + 1
        })
    _ = try Render.paint(photos, s, 600, preview: true)
    s.use(.white)
    precondition(s.cinema == nil)
  }
  var style = Style()
  style.movie(.dialogue)
  style.cinema?.stacked = true
  var items = photos
  items[1].pos.firstLine = "午后，我们在海边停了一会儿。"
  items[1].pos.secondLine = "We stopped by the sea that afternoon."
  let p = Project(Session(items: items, style: style, collage: true))
  let restored = try JSONDecoder().decode(Project.self, from: JSONEncoder().encode(p)).session()
  precondition(restored.items[1].pos.firstLine == items[1].pos.firstLine)
  let strip = try Render.paint(restored.items, restored.style, 1800)
  try ImageFiles.encode(strip, as: .jpeg, quality: 0.96)!.write(
    to: path.appendingPathComponent("Movie-竖排连幕.jpg"))
  print(
    "Verified", MovieKind.allCases.count,
    "cinema templates with photo, collage, watermark and project reload")
}

func verifyMigration(_ photos: [Photo], _ path: URL) throws {
  // A. Isolated preference migration, idempotency, and non-overwrite protection.
  let suite1 = "studio.stillarc.verify." + UUID().uuidString
  let prefs1 = UserDefaults(suiteName: suite1)!
  defer { prefs1.removePersistentDomain(forName: suite1) }

  var legacyStyle = Style()
  legacyStyle.use(.plain)
  legacyStyle.roll = Roll(.thirtyFive)
  legacyStyle.badge = Badge(.classic)
  let rawPreset = try JSONEncoder().encode([Preset(name: "旧版常用", style: legacyStyle)])
  var presetArray = try JSONSerialization.jsonObject(with: rawPreset) as! [[String: Any]]
  var styleDict = presetArray[0]["style"] as! [String: Any]
  styleDict.removeValue(forKey: "cinema")
  presetArray[0]["style"] = styleDict
  let legacyPresetData = try JSONSerialization.data(withJSONObject: presetArray)

  var legacyDomain: [String: Any] = [
    "stars": ["s:portra400", "film:135 经典"],
    "savedStyles": legacyPresetData,
  ]
  precondition(Studio.migratePreferences(to: prefs1, from: legacyDomain) == true)
  precondition(prefs1.bool(forKey: "didMigrateV1") == true)
  precondition(Set(prefs1.stringArray(forKey: "stars") ?? []) == Set(["s:portra400", "film:135 经典"]))
  let decodedPresets = try JSONDecoder().decode([Preset].self, from: prefs1.data(forKey: "savedStyles")!)
  precondition(decodedPresets.count == 1 && decodedPresets[0].name == "旧版常用")

  prefs1.set(["movie:双语字幕"], forKey: "stars")
  legacyDomain["stars"] = ["s:velvia50"]
  precondition(Studio.migratePreferences(to: prefs1, from: legacyDomain) == false)
  precondition(prefs1.stringArray(forKey: "stars") == ["movie:双语字幕"])

  let suite2 = "studio.stillarc.verify." + UUID().uuidString
  let prefs2 = UserDefaults(suiteName: suite2)!
  defer { prefs2.removePersistentDomain(forName: suite2) }
  prefs2.set(["movie:双语字幕"], forKey: "stars")
  precondition(Studio.migratePreferences(to: prefs2, from: legacyDomain) == true)
  precondition(prefs2.stringArray(forKey: "stars") == ["movie:双语字幕"])
  precondition(prefs2.data(forKey: "savedStyles") != nil)

  // B. Legacy .framebloom project referencing a real non-demo JPEG file.
  let sourceURL = path.appendingPathComponent("legacy_source.jpg")
  let dest = CGImageDestinationCreateWithURL(sourceURL as CFURL, "public.jpeg" as CFString, 1, nil)!
  let meta: [CFString: Any] = [
    kCGImagePropertyTIFFDictionary: ["Make": "FUJIFILM", "Model": "X-T5"],
    kCGImagePropertyExifDictionary: [
      "LensModel": "XF 35mm F1.4",
      "FocalLength": 35.0,
      "FNumber": 2.0,
      "ISOSpeedRatings": [160],
      "ExposureTime": 0.004,
      "DateTimeOriginal": "2024:11:08 16:20:00",
    ],
  ]
  CGImageDestinationAddImage(dest, photos[0].thumb, meta as CFDictionary)
  precondition(CGImageDestinationFinalize(dest))
  let sourceBytes = try Data(contentsOf: sourceURL)

  let realPhoto = Photo.read(sourceURL)!
  var legacySession = Session(items: [realPhoto], active: 0, style: legacyStyle, collage: false)
  legacySession.items[0].pos.rotation = 1
  legacySession.items[0].pos.zoom = 1.25
  let projectData = try JSONEncoder().encode(Project(legacySession))
  var projectDict = try JSONSerialization.jsonObject(with: projectData) as! [String: Any]
  var styleJSON = projectDict["style"] as! [String: Any]
  styleJSON.removeValue(forKey: "cinema")
  projectDict["style"] = styleJSON
  var itemsJSON = projectDict["items"] as! [[String: Any]]
  var posJSON = itemsJSON[0]["pos"] as! [String: Any]
  posJSON.removeValue(forKey: "firstLine")
  posJSON.removeValue(forKey: "secondLine")
  itemsJSON[0]["pos"] = posJSON
  projectDict["items"] = itemsJSON
  let legacyProjectBytes = try JSONSerialization.data(withJSONObject: projectDict)

  let legacyURL = path.appendingPathComponent("legacy.framebloom")
  try legacyProjectBytes.write(to: legacyURL)

  let loaded = try Project.loadSession(from: legacyURL)
  precondition(loaded.items.count == 1)
  precondition(loaded.items[0].demo == nil && loaded.items[0].camera == "X-T5")
  precondition(loaded.items[0].pos.rotation == 1 && loaded.items[0].pos.zoom == 1.25)
  precondition(loaded.style.roll?.gauge == .thirtyFive && loaded.style.badge?.kind == .classic)
  let currentSourceBytes = try Data(contentsOf: sourceURL)
  let currentLegacyBytes = try Data(contentsOf: legacyURL)
  precondition(currentSourceBytes == sourceBytes)
  precondition(currentLegacyBytes == legacyProjectBytes)

  let newURL = path.appendingPathComponent("migrated.stillarc")
  try Project.write(loaded, to: newURL)
  let reloaded = try Project.loadSession(from: newURL)
  precondition(reloaded.style == loaded.style && reloaded.items[0].pos == loaded.items[0].pos)
  _ = try Render.paint(reloaded.visible, reloaded.style, 800, preview: true)

  var missingItems = itemsJSON
  missingItems[0]["path"] = path.appendingPathComponent("does_not_exist.jpg").path
  var missingDict = projectDict
  missingDict["items"] = missingItems
  let missingURL = path.appendingPathComponent("missing.framebloom")
  try JSONSerialization.data(withJSONObject: missingDict).write(to: missingURL)
  do {
    _ = try Project.loadSession(from: missingURL)
    preconditionFailure("Expected missing photo error")
  } catch {
    precondition(error.localizedDescription.contains("does_not_exist.jpg"))
  }

  // C. Individual vs shared subtitle consistency for non-stacked collage.
  var cine = Style()
  cine.movie(.dialogue)
  cine.cinema?.line1 = "拼图共用台词"
  var p0 = photos[0]
  p0.pos.firstLine = "单张独立台词"
  precondition(cine.cinema!.content(p0, cine, allowIndividual: true)[0] == "单张独立台词")
  precondition(cine.cinema!.content(p0, cine, allowIndividual: false)[0] == "拼图共用台词")
  cine.cinema?.stacked = true
  _ = try Render.paint([p0, photos[1], photos[2]], cine, 600, preview: true)
  cine.cinema?.stacked = false
  _ = try Render.paint([p0, photos[1], photos[2]], cine, 600, preview: true)

  print("Verified legacy project and preference migration")
}

func verifySubtitleWorkflows(_ photos: [Photo], _ path: URL) throws {
  // 1. Cross-group template switching and text preservation.
  var style = Style()
  style.movie(.dialogue)
  style.cinema?.line1 = "第一句共用台词"
  style.cinema?.line2 = "Shared second line."
  style.movie(.gold)
  precondition(style.cinema?.line1 == "第一句共用台词")
  precondition(style.cinema?.line2 == "Shared second line.")
  _ = try Render.paint([photos[0]], style, 800, preview: true)

  style.movie(.festival)
  style.cinema?.credit = "STILLARC FESTIVAL"
  precondition(style.cinema?.credit == "STILLARC FESTIVAL")
  _ = try Render.paint([photos[0]], style, 800, preview: true)

  style.movie(.monitor)
  style.cinema?.counter = "02:15:30:04"
  precondition(style.cinema?.counter == "02:15:30:04")
  _ = try Render.paint([photos[0]], style, 800, preview: true)

  style.movie(.dialogue)
  precondition(style.cinema?.counter == "02:15:30:04")
  _ = try Render.paint([photos[0]], style, 800, preview: true)

  // 2. Clearing individual caption to empty string must NOT fall back to demo text.
  var cleared = photos[1]
  cleared.pos.firstLine = ""
  cleared.pos.secondLine = ""
  precondition(style.cinema!.content(cleared, style, allowIndividual: true)[0] == "")
  precondition(style.cinema!.content(cleared, style, allowIndividual: true)[1] == "")
  // Turning off individual edit (nil) restores shared caption.
  cleared.pos.firstLine = nil
  cleared.pos.secondLine = nil
  style.cinema?.line1 = "恢复后的共用台词"
  precondition(style.cinema!.content(cleared, style, allowIndividual: true)[0] == "恢复后的共用台词")

  // Real (non-demo) photo with no caption stays empty (never injects demo dialogue).
  let blankURL = path.appendingPathComponent("blank_sub_test.png")
  let cg = CGContext(
    data: nil, width: 640, height: 420, bitsPerComponent: 8, bytesPerRow: 0,
    space: Render.space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
  cg.setFillColor(red: 0.25, green: 0.35, blue: 0.45, alpha: 1)
  cg.fill(CGRect(x: 0, y: 0, width: 640, height: 420))
  let dest = CGImageDestinationCreateWithURL(blankURL as CFURL, "public.png" as CFString, 1, nil)!
  CGImageDestinationAddImage(dest, cg.makeImage()!, nil)
  precondition(CGImageDestinationFinalize(dest))
  let realPhoto = Photo.read(blankURL)!
  var realStyle = Style()
  realStyle.movie(.dialogue)
  precondition(realStyle.cinema!.content(realPhoto, realStyle, allowIndividual: true) == ["", "", ""])

  // 3. Single-photo batch export with {{index}} and individual override on index 1.
  let batchDir = path.appendingPathComponent("batch_subtitles")
  try FileManager.default.createDirectory(at: batchDir, withIntermediateDirectories: true)
  var batchStyle = Style()
  batchStyle.movie(.dialogue)
  batchStyle.cinema?.line1 = "剧照 {{index}}"
  batchStyle.cinema?.line2 = "Still {{index}}"
  var batchItems = photos
  batchItems[1].pos.firstLine = "第二张专属台词"
  batchItems[1].pos.secondLine = "Custom line for frame 2."
  precondition(batchStyle.cinema!.content(batchItems[0], batchStyle)[0] == "剧照 01")
  precondition(batchStyle.cinema!.content(batchItems[1], batchStyle)[0] == "第二张专属台词")
  var batchOut = Output()
  batchOut.edge = 960
  batchOut.batch = true
  var exported = [URL]()
  for (i, var item) in batchItems.enumerated() {
    item.batchIndex = i
    if i == 2 {
      precondition(batchStyle.cinema!.content(item, batchStyle)[0] == "剧照 03")
    }
    exported += try batchOut.save([item], batchStyle, batchDir)
  }
  precondition(exported.count == 3 && exported.allSatisfy { Photo.read($0) != nil })
  print("Verified P1 subtitle workflows and device photo matrix")
}

func renderCinemaSamples() {
  do {
    let dir = URL(fileURLWithPath: CommandLine.arguments.last!)
    try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    let photos = try (0..<3).map { i -> Photo in
      guard let url = sampleURL(i), let p = Photo.read(url, demo: i) else {
        throw StudioError.problem("missing demo \(i)")
      }
      return p
    }
    func writeSample(_ list: [Photo], _ style: Style, _ edge: Int, _ filename: String) throws {
      let image = try Render.paint(list, style, edge)
      guard let data = ImageFiles.encode(image, as: .jpeg, quality: 0.94) else {
        throw StudioError.problem("encode failed: \(filename)")
      }
      let out = dir.appendingPathComponent(filename)
      try data.write(to: out, options: .atomic)
      print("Rendered sample:", filename, "\(image.width)x\(image.height)", data.count, "bytes")
    }

    var s09 = Style()
    s09.movie(.dialogue)
    try writeSample([photos[0]], s09, 2400, "09-电影双语字幕.jpg")

    var s10 = Style()
    s10.movie(.gold)
    s10.stock = "cinestill800t"
    s10.grain = 18
    s10.strength = 62
    try writeSample([photos[2]], s10, 2400, "10-电影港片黄字.jpg")

    var s11 = Style()
    s11.movie(.poster)
    try writeSample([photos[1]], s11, 2400, "11-电影海报排版.jpg")

    var s12 = Style()
    s12.movie(.festival)
    try writeSample([photos[0]], s12, 2400, "12-影展画册展签.jpg")

    var s13 = Style()
    s13.movie(.chapter)
    try writeSample([photos[2]], s13, 2400, "13-章节片头剧照.jpg")

    var s14 = Style()
    s14.movie(.monitor)
    try writeSample([photos[0]], s14, 2400, "14-导演监视器取景.jpg")

    var s15 = Style()
    s15.movie(.dialogue)
    s15.cinema?.stacked = true
    var stacked = photos
    stacked[1].pos.firstLine = "午后海风轻轻吹过，橘子落在蓝砖桌上。"
    stacked[1].pos.secondLine = "Afternoon light fell quietly across the blue tiles."
    try writeSample(stacked, s15, 2800, "15-电影竖排连幕.jpg")
  } catch {
    fputs("Render samples failed: \(error)\n", stderr)
    exit(1)
  }
}
