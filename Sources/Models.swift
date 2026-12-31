import AppKit
import CoreImage
import ImageIO
import UniformTypeIdentifiers

let demos = ["海岸公路", "橘子汽水", "浪花"]
func sampleURL(_ i: Int) -> URL? {
  #if SWIFT_PACKAGE
    return Bundle.module.url(
      forResource: "demo\(i)", withExtension: "png", subdirectory: "Resources")
  #else
    return Bundle.main.url(forResource: "demo\(i)", withExtension: "png")
  #endif
}
enum Frame: String, CaseIterable, Codable {
  case editorial = "画册"
  case white = "留白"
  case polaroid = "拍立得"
  case glass = "柔焦"
  case negative = "135 胶卷"
  case medium = "120 底片"
  case mount = "幻灯片"
  case cinema = "宽银幕"
  case float = "悬浮"
  case mat = "装裱"
  case line = "细线"
  case plain = "无边框"
  var film: Bool { self == .negative || self == .medium || self == .mount || self == .cinema }
  var paper: String {
    switch self {
    case .negative, .medium, .cinema: return "161513"
    case .mount: return "E7E4D9"
    case .polaroid: return "FFFDF5"
    case .float: return "D5D6D0"
    case .mat: return "F0ECE3"
    default: return "FFFFFF"
    }
  }
  var inset: Double {
    switch self {
    case .plain: return 0
    case .glass, .mat, .float: return 10
    case .line: return 6
    case .negative, .medium: return 3
    case .cinema: return 0
    default: return 4
    }
  }
}
enum Look: String, CaseIterable, Codable {
  case natural = "原片"
  case summer = "夏日晴空"
  case warm = "暖金 200"
  case tea = "青茶"
  case faded = "褪色记忆"
  case rose = "樱粉"
  case cobalt = "蓝调"
  case night = "霓虹夜"
  case mono = "银盐黑白"
  case noir = "高反差"
  case sepia = "琥珀"
  case soft = "奶油"
}
enum Layout: String, CaseIterable, Codable {
  case smart = "智能适配"
  case auto = "均分"
  case hero = "左侧主图"
  case reverse = "右侧主图"
  case cover = "上方主图"
  case wide = "横向长卷"
  case tall = "竖向长卷"
  case two = "双列"
  case three = "三列"
  case mosaic = "交错"
  case free = "自由叠放"
}
enum Ratio: String, CaseIterable, Codable {
  case auto = "自动"
  case square = "1:1"
  case portrait = "4:5"
  case land = "3:2"
  case book = "3:4"
  case wide = "16:9"
  case phone = "9:16"
  case post = "4:3"
  var value: Double? {
    let parts = rawValue.split(separator: ":").compactMap { Double($0) }
    return parts.count == 2 ? parts[0] / parts[1] : nil
  }
}
enum Caption: String, CaseIterable, Codable {
  case auto = "相机与参数"
  case date = "拍摄日期"
  case custom = "自定义"
  case file = "文件名"
  case off = "关闭"
}
enum Face: String, CaseIterable, Codable {
  case modern = "现代"
  case book = "衬线"
  case mono = "等宽"
  case script = "手写"
}
struct Style: Codable, Equatable {
  var cinema: Cinema?
  var roll: Roll?, badge: Badge?, adjustment: Finishing?
  var overlay: String?, overlayOpacity = 100.0
  var stock: String?, stamp: Stamp?, centered = false, autoPaper = false, gradient = false
  var lut: String? = nil, template: String? = nil, seed: UInt64 = 0
  var frame = Frame.editorial, look = Look.natural, layout = Layout.auto, ratio = Ratio.auto
  var margin = 4.0, gap = 1.5, radius = 0.0, split = 56.0, paper = "FFFFFF"
  var strength = 85.0, brightness = 0.0, contrast = 0.0, saturation = 0.0, warmth = 0.0
  var grain = 0.0, leak = 0.0, vignette = 0.0
  var caption = Caption.auto, title = "", detail = "", face = Face.modern, typeSize = 100.0
  var watermark = "", opacity = 80.0
  mutating func use(_ f: Frame) {
    cinema = nil
    roll = nil
    frame = f
    centered = false
    autoPaper = false
    gradient = false
    margin = f.inset
    paper = f.paper
    caption =
      [.editorial, .polaroid, .mount, .medium, .negative, .cinema].contains(f) ? .auto : .off
  }
  mutating func resetColor() {
    adjustment = nil
    look = .natural
    stock = nil
    strength = 85
    brightness = 0
    contrast = 0
    saturation = 0
    warmth = 0
    grain = 0
    leak = 0
    vignette = 0
  }
}
struct Placement: Codable, Equatable {
  var firstLine: String?, secondLine: String?
  var zoom = 1.0, x = 0.0, y = 0.0, rotation = 0, flip = false
  var dx = 0.0, dy = 0.0, scale = 1.0, tilt = 0.0
}
struct Photo: Identifiable, Equatable {
  var id = UUID()
  let url: URL, thumb: CGImage, width: Int, height: Int
  let name: String, camera: String, details: String, date: String
  var batchIndex = 0
  var metadata = Metadata()
  var demo: Int?
  var pos = Placement()
  var ratio: Double {
    pos.rotation % 2 == 0 ? Double(width) / Double(height) : Double(height) / Double(width)
  }
  static func == (a: Photo, b: Photo) -> Bool { a.id == b.id && a.pos == b.pos }
  static func read(_ url: URL, demo: Int? = nil, thumbnailEdge: Int = 480) -> Photo? {
    guard let src = CGImageSourceCreateWithURL(url as CFURL, nil),
      let meta = CGImageSourceCopyPropertiesAtIndex(src, 0, nil) as? [String: Any],
      var w = meta[kCGImagePropertyPixelWidth as String] as? Int,
      var h = meta[kCGImagePropertyPixelHeight as String] as? Int,
      w > 0, h > 0, let thumb = decode(src, thumbnailEdge)
    else { return nil }
    if (meta[kCGImagePropertyOrientation as String] as? Int ?? 1) > 4 { swap(&w, &h) }
    let exif = meta[kCGImagePropertyExifDictionary as String] as? [String: Any] ?? [:]
    let tiff = meta[kCGImagePropertyTIFFDictionary as String] as? [String: Any] ?? [:]
    let camera = (tiff["Model"] as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
    var data = [String]()
    if let f = exif["FocalLength"] as? Double { data.append(String(format: "%.0f mm", f)) }
    if let f = exif["FNumber"] as? Double { data.append(String(format: "ƒ/%g", f)) }
    if let f = exif["ExposureTime"] as? Double, f > 0 {
      data.append(f < 1 ? String(format: "1/%.0f s", 1 / f) : String(format: "%g s", f))
    }
    if let iso = (exif["ISOSpeedRatings"] as? [Int])?.first { data.append("ISO \(iso)") }
    let date = String(
      (exif["DateTimeOriginal"] as? String ?? tiff["DateTime"] as? String ?? "").prefix(10)
    ).replacingOccurrences(of: ":", with: ".")
    return Photo(
      url: url, thumb: thumb, width: w, height: h,
      name: demo.map { demos[$0] } ?? url.deletingPathExtension().lastPathComponent, camera: camera,
      details: data.joined(separator: "   "), date: date, metadata: Metadata(exif, tiff, demo),
      demo: demo)
  }
  static func decode(_ src: CGImageSource, _ edge: Int) -> CGImage? {
    let opts: [CFString: Any] = [
      kCGImageSourceCreateThumbnailFromImageAlways: true,
      kCGImageSourceCreateThumbnailWithTransform: true, kCGImageSourceThumbnailMaxPixelSize: edge,
      kCGImageSourceShouldCacheImmediately: true,
    ]
    return CGImageSourceCreateThumbnailAtIndex(src, 0, opts as CFDictionary)
  }
  static let cache: NSCache<NSString, CGImage> = {
    let c = NSCache<NSString, CGImage>()
    c.totalCostLimit = 140_000_000
    return c
  }()
  func image(_ edge: Int, preview: Bool) -> CGImage? {
    if preview && edge <= max(thumb.width, thumb.height) { return thumb }
    let key = id.uuidString as NSString
    let target = preview ? (edge <= 720 ? 720 : edge <= 1080 ? 1080 : 2000) : edge
    if preview, let img = Self.cache.object(forKey: key),
      max(img.width, img.height) >= min(target, max(width, height))
    {
      return img
    }
    guard let src = CGImageSourceCreateWithURL(url as CFURL, nil),
      let img = Self.decode(src, target)
    else { return nil }
    if preview { Self.cache.setObject(img, forKey: key, cost: img.bytesPerRow * img.height) }
    return img
  }
}
struct Session: Equatable {
  var items = [Photo](), active = 0, style = Style(), collage = false
  var current: Photo? { items.indices.contains(active) ? items[active] : nil }
  var visible: [Photo] {
    if collage {
      return items.enumerated().map { i, item in
        var p = item
        p.batchIndex = i
        return p
      }
    }
    guard var p = current else { return [] }
    p.batchIndex = active
    return [p]
  }
}
struct Preset: Codable, Identifiable {
  var id = UUID()
  var name: String
  var style: Style
  var camera: String?
  init(name: String, style: Style) {
    self.name = name
    self.style = style
  }
}
extension Double {
  func bound(_ lo: Double, _ hi: Double) -> Double { min(hi, max(lo, self)) }
}
extension NSColor {
  convenience init(hex: String) {
    let v = Int(hex, radix: 16) ?? 0
    self.init(
      srgbRed: Double((v >> 16) & 255) / 255, green: Double((v >> 8) & 255) / 255,
      blue: Double(v & 255) / 255, alpha: 1)
  }
  var rgbHex: String {
    let c = usingColorSpace(.sRGB) ?? .white
    return String(
      format: "%02X%02X%02X", Int(round(c.redComponent * 255)), Int(round(c.greenComponent * 255)),
      Int(round(c.blueComponent * 255)))
  }
}
