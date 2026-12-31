import AppKit

// Offline brand artwork and matching data from AfterFrame. See Resources/Licenses.
struct BrandMarks: Decodable {
  struct Brand: Decodable, Identifiable {
    let id, name: String
    let variants: [Variant]
  }
  struct Variant: Decodable, Identifiable {
    let id, file: String
    let colorLocked: Bool?
    var title: String { ["symbol": "图形", "wordmark": "字标", "christmas": "纪念版"][id] ?? id }
    var png: String {
      file.replacingOccurrences(of: "/", with: "-").replacingOccurrences(of: ".svg", with: ".png")
    }
  }
  let logos: [Brand], match: [String: String?]
  static let directory = resources!.appendingPathComponent("Marks")
  static let library: BrandMarks = {
    guard let data = try? Data(contentsOf: directory.appendingPathComponent("logos.json")),
      let db = try? JSONDecoder().decode(Self.self, from: data)
    else { return BrandMarks(logos: [], match: [:]) }
    return db
  }()
  static let cache: NSCache<NSString, CGImage> = {
    let c = NSCache<NSString, CGImage>()
    c.totalCostLimit = 32_000_000
    return c
  }()
  func image(_ mark: Variant) -> CGImage? {
    if let old = Self.cache.object(forKey: mark.png as NSString) { return old }
    guard
      let src = CGImageSourceCreateWithURL(
        Self.directory.appendingPathComponent(mark.png) as CFURL, nil),
      let result = CGImageSourceCreateImageAtIndex(src, 0, nil)
    else { return nil }
    Self.cache.setObject(
      result, forKey: mark.png as NSString, cost: result.bytesPerRow * result.height)
    return result
  }
  func auto(_ metadata: Metadata) -> Brand? {
    let key = (metadata.make + " " + metadata.camera).lowercased()
    for needle in match.keys.sorted(by: { $0.count > $1.count }) where key.contains(needle) {
      guard let id = match[needle] ?? nil else { return nil }
      return logos.first { $0.id == id }
    }
    return nil
  }
  func resolve(_ b: Badge, _ p: Photo) -> Variant? {
    guard b.logo == nil, b.showBrand else { return nil }
    if let file = b.markFile, !file.isEmpty {
      return logos.lazy.flatMap { $0.variants }.first { $0.file == file }
    }
    guard b.kind.automatic else { return nil }
    return auto(b.values(p))?.variants.first
  }
}
