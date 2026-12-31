import AppKit
import ImageIO
import MosaikkCore

func verifyNewFeatures(_ images: [Photo], _ dir: URL) throws {
  var photo = images[0]
  func save(_ image: CGImage, _ name: String) throws {
    guard let encoded = ImageFiles.encode(image, as: .jpeg, quality: 0.93) else { fatalError() }
    try encoded.write(to: dir.appendingPathComponent(name + ".jpg"))
  }
  precondition(EdgeRecord.all.count == 49)
  let edgeCount = EdgeRecord.all.values.map { $0.marks.count }.reduce(0, +)
  precondition(edgeCount == 73)
  print("Edgemarks", edgeCount)
  for (i, g) in Gauge.allCases.enumerated() {
    var style = Style()
    style.use(.plain)
    style.roll = Roll(g)
    photo.pos.rotation = 0
    let image = try Render.paint([photo], style, 960, preview: true)
    try save(image, "G\(i)")
    photo.pos.rotation = 1
    style.badge = Badge(.night)
    let b = Board.make([photo], style, 1024)
    precondition(
      b.cells.allSatisfy {
        $0.minX >= -1 && $0.maxX <= b.size.width + 1 && $0.minY >= -1
          && $0.maxY <= b.size.height + 1
      })
    let test = try Render.paint([photo], style, 850, preview: true)
    if i == 0 { try save(test, "portrait") }
  }
  for stock in Stock.all {
    for g in [Gauge.thirtyFive, .roll, .super16, .super35] where EdgeRecord.get(stock.id, g) != nil
    {
      var style = Style()
      style.use(.plain)
      style.roll = Roll(g)
      style.roll?.stock = stock.id
      style.roll?.number = 22
      _ = try Render.paint([photo], style, 360, preview: true)
    }
  }
  photo.pos.rotation = 0
  var multiple = Style()
  multiple.use(.plain)
  multiple.roll = Roll(.thirtyFive)
  multiple.roll?.strip = .row
  multiple.badge = Badge(.logo)
  multiple.badge?.perCell = true
  let selected = images.map { dbimage in BrandMarks.library.resolve(multiple.badge!, dbimage)?.file
  }
  precondition(Set(selected.compactMap { $0 }).count == 3)
  try save(Render.paint(images, multiple, 1500, preview: true), "ByCamera")
  for (i, k) in BadgeKind.allCases.enumerated() {
    var s = Style()
    s.use(.plain)
    s.badge = Badge(k)
    s.badge?.author = "文嘉 / J. Chen"
    s.badge?.place = "镰仓"
    let image = try Render.paint([photo], s, 900, preview: true)
    try save(image, "W\(i)")
  }
  for strip in Strip.allCases {
    var style = Style()
    style.use(.plain)
    style.roll = Roll(.thirtyFive)
    style.roll?.strip = strip
    style.roll?.columns = 2
    style.roll?.number = 7
    style.roll?.scratch = 35
    style.roll?.dust = 45
    style.roll?.wear = 45
    style.gap = 0.5
    style.paper = "111110"
    style.badge = Badge(.overlay)
    style.badge?.perCell = true
    let list = strip == .sheet ? images + images : images
    let image = try Render.paint(list, style, 1344, preview: true)
    try save(image, "S" + strip.rawValue)
  }
  for effect in ProcessEffect.allCases {
    var style = Style()
    style.adjustment = Finishing(effect: effect)
    _ = try Render.paint([photo], style, 320, preview: true)
  }
  let file = dir.appendingPathComponent("fixture.jpg")
  let dest = CGImageDestinationCreateWithURL(file as CFURL, "public.jpeg" as CFString, 1, nil)!
  let exif: [String: Any] = [
    "BodySerialNumber": "TEST123", "LensModel": "Summilux 35", "FocalLength": 35.0, "FNumber": 1.4,
    "ISOSpeedRatings": [400], "ExposureTime": 0.002, "DateTimeOriginal": "2024:03:12 17:04:00",
  ]
  let meta: [CFString: Any] = [
    kCGImagePropertyExifDictionary: exif,
    kCGImagePropertyGPSDictionary: [
      "Latitude": 38.1, "LatitudeRef": "N", "Longitude": 99.8, "LongitudeRef": "E",
    ], kCGImagePropertyTIFFDictionary: ["Make": "Leica", "Model": "Leica M11"],
  ]
  CGImageDestinationAddImage(dest, photo.thumb, meta as CFDictionary)
  precondition(CGImageDestinationFinalize(dest))
  let real = Photo.read(file)!
  var export = Output()
  export.edge = 640
  export.keepCamera = true
  for fmt in [ExportFormat.heic, .jpeg] {
    export.format = fmt
    let file = try export.save([real], Style(), dir)[0]
    let recovered = Photo.read(file)!
    precondition(recovered.camera == "Leica M11" && recovered.metadata.iso == "400")
    let src = CGImageSourceCreateWithURL(file as CFURL, nil)!
    let props = CGImageSourceCopyPropertiesAtIndex(src, 0, nil) as! [String: Any]
    precondition(props[kCGImagePropertyGPSDictionary as String] == nil)
    let fields = props[kCGImagePropertyExifDictionary as String] as? [String: Any]
    precondition(fields?["BodySerialNumber"] == nil)
    print("EXIF export", fmt, recovered.metadata.date, recovered.metadata.exposure)
  }
  let db = BrandMarks.library
  let marks = db.logos.flatMap { $0.variants }
  precondition(marks.count == 39 && marks.allSatisfy { db.image($0) != nil })
  precondition(db.auto(real.metadata)?.id == "leica")
  print("Brand artwork", db.logos.count, marks.count)
  var example = Style()
  example.use(.plain)
  example.roll = Roll(.thirtyFive)
  example.badge = Badge(.classic)
  try save(Render.paint([real], example, 1280, preview: true), "M11")
  for (i, g) in [Gauge.thirtyFive, .roll, .super35].enumerated() {
    example.roll = Roll(g)
    example.badge = Badge(i == 1 ? .night : .classic)
    try save(Render.paint([images[i]], example, 1800, preview: true), "Demo" + String(i))
  }
  let line = real.metadata.resolve(
    "{{camera}} {{lens}} {{params}} {{date}} {{time}}", real, Style())
  print(line)
  precondition(
    line.contains("M11") && line.contains("ISO 400") && line.contains("2024-03-12")
      && line.contains("35mm") && line.contains("1/500s"))
  var s = Style()
  s.badge = Badge(.classic)
  s.badge?.logo = resources?.appendingPathComponent("Brand.png").path
  s.roll = Roll(.roll)
  s.roll?.strip = .sheet
  s.adjustment = Finishing(effect: .bloom)
  let project = Project(Session(items: images, active: 1, style: s, collage: true))
  let restored = try JSONDecoder().decode(Project.self, from: JSONEncoder().encode(project))
    .session()
  precondition(restored.style == s)
  try save(Render.paint(restored.items, s, 1080, preview: true), "withLogo")
  try verifyDevicePhotoCases(photo, dir)
  print(
    "Verified", Gauge.allCases.count, "film formats,", BadgeKind.allCases.count, "watermarks,",
    ProcessEffect.allCases.count, "effects, EXIF, strips, embedded template configuration")
}

func verifyDevicePhotoCases(_ photo: Photo, _ dir: URL) throws {
  // 1. Rotated EXIF JPEG (960x640 raw pixels, Orientation = 6 => logical 640x960 portrait).
  let ctx = CGContext(
    data: nil, width: 960, height: 640, bitsPerComponent: 8, bytesPerRow: 0,
    space: Render.space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
  ctx.draw(photo.thumb, in: CGRect(x: 0, y: 0, width: 960, height: 640))
  let rotatedRaw = ctx.makeImage()!
  let rotatedURL = dir.appendingPathComponent("rotated_exif.jpg")
  let rotDest = CGImageDestinationCreateWithURL(
    rotatedURL as CFURL, "public.jpeg" as CFString, 1, nil)!
  let rotMeta: [CFString: Any] = [
    kCGImagePropertyOrientation: 6,
    kCGImagePropertyTIFFDictionary: ["Make": "SONY", "Model": "ILCE-7CM2"],
    kCGImagePropertyExifDictionary: [
      "BodySerialNumber": "SECRET999",
      "LensModel": "FE 24-70mm F2.8 GM II",
      "FocalLength": 50.0,
      "FNumber": 2.8,
      "ISOSpeedRatings": [800],
      "ExposureTime": 0.001,
      "DateTimeOriginal": "2025:06:18 19:12:33",
    ],
    kCGImagePropertyGPSDictionary: [
      "Latitude": 35.6762, "LatitudeRef": "N", "Longitude": 139.6503, "LongitudeRef": "E",
    ],
  ]
  CGImageDestinationAddImage(rotDest, rotatedRaw, rotMeta as CFDictionary)
  precondition(CGImageDestinationFinalize(rotDest))

  var rotated = Photo.read(rotatedURL)!
  precondition(rotated.width == 640 && rotated.height == 960 && rotated.ratio < 1)
  rotated.pos.rotation = 1
  for mode in ["movie", "film", "badge"] {
    var st = Style()
    if mode == "movie" {
      st.movie(.dialogue)
    } else if mode == "film" {
      st.use(.plain)
      st.roll = Roll(.thirtyFive)
    } else {
      st.badge = Badge(.classic)
    }
    let b = Board.make([rotated], st, 900)
    precondition(
      b.cells.allSatisfy {
        $0.minX >= -1 && $0.maxX <= b.size.width + 1 && $0.minY >= -1
          && $0.maxY <= b.size.height + 1
      })
    _ = try Render.paint([rotated], st, 900, preview: true)
  }

  // 2. Default export (metadata stripped) vs explicit keepCamera for JPEG and HEIC.
  for fmt in [ExportFormat.jpeg, .heic] {
    var strippedOut = Output()
    strippedOut.edge = 640
    strippedOut.format = fmt
    strippedOut.keepCamera = false
    let strippedURL = try strippedOut.save([rotated], Style(), dir)[0]
    let strippedSrc = CGImageSourceCreateWithURL(strippedURL as CFURL, nil)!
    let strippedProps = CGImageSourceCopyPropertiesAtIndex(strippedSrc, 0, nil) as! [String: Any]
    precondition(strippedProps[kCGImagePropertyGPSDictionary as String] == nil)
    let strippedTiff = strippedProps[kCGImagePropertyTIFFDictionary as String] as? [String: Any]
    precondition(strippedTiff?["Model"] == nil && strippedTiff?["Make"] == nil)
    let strippedExif = strippedProps[kCGImagePropertyExifDictionary as String] as? [String: Any]
    precondition(
      strippedExif?["BodySerialNumber"] == nil && strippedExif?["DateTimeOriginal"] == nil)

    var keptOut = Output()
    keptOut.edge = 640
    keptOut.format = fmt
    keptOut.keepCamera = true
    let keptURL = try keptOut.save([rotated], Style(), dir)[0]
    let keptPhoto = Photo.read(keptURL)!
    precondition(keptPhoto.camera == "ILCE-7CM2" && keptPhoto.metadata.iso == "800")
    precondition(keptPhoto.metadata.aperture == "2.8" && keptPhoto.metadata.date == "2025-06-18")
    let keptSrc = CGImageSourceCreateWithURL(keptURL as CFURL, nil)!
    let keptProps = CGImageSourceCopyPropertiesAtIndex(keptSrc, 0, nil) as! [String: Any]
    precondition(keptProps[kCGImagePropertyGPSDictionary as String] == nil)
    let keptOrientation = keptProps[kCGImagePropertyOrientation as String] as? Int ?? 1
    precondition(keptOrientation != 6)
    let keptExif = keptProps[kCGImagePropertyExifDictionary as String] as? [String: Any]
    precondition(keptExif?["BodySerialNumber"] == nil)
  }

  // 3. Clean PNG with zero EXIF must not leak demo metadata.
  let cleanURL = dir.appendingPathComponent("no_exif.png")
  let cleanDest = CGImageDestinationCreateWithURL(
    cleanURL as CFURL, "public.png" as CFString, 1, nil)!
  CGImageDestinationAddImage(cleanDest, photo.thumb, nil)
  precondition(CGImageDestinationFinalize(cleanDest))
  let cleanPhoto = Photo.read(cleanURL)!
  precondition(
    cleanPhoto.camera.isEmpty && cleanPhoto.metadata.date.isEmpty
      && cleanPhoto.metadata.exposure.isEmpty)
  for kind in [0, 1, 2] {
    var st = Style()
    if kind == 0 {
      st.movie(.dialogue)
    } else if kind == 1 {
      st.badge = Badge(.classic)
    } else {
      st.use(.plain)
      st.roll = Roll(.thirtyFive)
    }
    _ = try Render.paint([cleanPhoto], st, 720, preview: true)
  }
  var cleanKeepOut = Output()
  cleanKeepOut.edge = 480
  cleanKeepOut.format = .jpeg
  cleanKeepOut.keepCamera = true
  let cleanExportURL = try cleanKeepOut.save([cleanPhoto], Style(), dir)[0]
  let cleanExportSrc = CGImageSourceCreateWithURL(cleanExportURL as CFURL, nil)!
  let cleanExportProps =
    CGImageSourceCopyPropertiesAtIndex(cleanExportSrc, 0, nil) as! [String: Any]
  let cleanExportTiff = cleanExportProps[kCGImagePropertyTIFFDictionary as String] as? [String: Any]
  precondition(cleanExportTiff?["Make"] == nil && cleanExportTiff?["Model"] == nil)
  let cleanExportExif = cleanExportProps[kCGImagePropertyExifDictionary as String] as? [String: Any]
  precondition(
    cleanExportExif?["LensModel"] == nil && cleanExportExif?["FNumber"] == nil
      && cleanExportExif?["ExposureTime"] == nil && cleanExportExif?["ISOSpeedRatings"] == nil
      && cleanExportExif?["DateTimeOriginal"] == nil
      && cleanExportExif?["BodySerialNumber"] == nil)

  // 4. Manual brand override and transparent custom PNG logo.
  var brandStyle = Style()
  brandStyle.badge = Badge(.classic)
  brandStyle.badge?.markFile = "hasselblad/wordmark.svg"
  let resolved = BrandMarks.library.resolve(brandStyle.badge!, cleanPhoto)
  precondition(resolved?.file == "hasselblad/wordmark.svg")
  _ = try Render.paint([cleanPhoto], brandStyle, 720, preview: true)

  let logoURL = dir.appendingPathComponent("custom_logo.png")
  let logoCtx = CGContext(
    data: nil, width: 160, height: 64, bitsPerComponent: 8, bytesPerRow: 0,
    space: Render.space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
  logoCtx.clear(CGRect(x: 0, y: 0, width: 160, height: 64))
  logoCtx.setFillColor(red: 0.93, green: 0.25, blue: 0.12, alpha: 1)
  logoCtx.fillEllipse(in: CGRect(x: 12, y: 12, width: 40, height: 40))
  logoCtx.fill(CGRect(x: 68, y: 24, width: 76, height: 16))
  let logoDest = CGImageDestinationCreateWithURL(
    logoURL as CFURL, "public.png" as CFString, 1, nil)!
  CGImageDestinationAddImage(logoDest, logoCtx.makeImage()!, nil)
  precondition(CGImageDestinationFinalize(logoDest))

  for badgeKind in [BadgeKind.classic, .overlay, .logo] {
    var logoStyle = Style()
    logoStyle.badge = Badge(badgeKind)
    logoStyle.badge?.logo = logoURL.path
    _ = try Render.paint([cleanPhoto], logoStyle, 720, preview: true)
  }

  // 5. Long CJK/English text and vertical sidebars (.leftBar / .rightBar).
  let longZH = String(repeating: "海风拂过老街尽头，我们在暮色里拍下最后一张底片。", count: 4)
  let longEN = String(
    repeating: "The last frame was exposed as evening light settled along the harbor. ", count: 3)
  var longMovie = Style()
  longMovie.movie(.dialogue)
  longMovie.cinema?.line1 = longZH
  longMovie.cinema?.line2 = longEN
  for barKind in [BadgeKind.leftBar, .rightBar] {
    longMovie.badge = Badge(barKind)
    longMovie.badge?.author = "Stillarc 超长摄影师署名测试 · " + String(repeating: "旅拍记录", count: 8)
    longMovie.badge?.place = "北海道小樽运河与海岸线沿途漫步拍摄记录"
    let b = Board.make([rotated], longMovie, 960)
    precondition(
      b.cells.allSatisfy {
        $0.minX >= -1 && $0.maxX <= b.size.width + 1 && $0.minY >= -1
          && $0.maxY <= b.size.height + 1
      })
    _ = try Render.paint([rotated], longMovie, 960, preview: true)
  }
}
