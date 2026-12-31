import AppKit

// Convert the AfterFrame registry's local SVGs for deterministic offline compositing.
let source = URL(fileURLWithPath: CommandLine.arguments[1])
let target = URL(fileURLWithPath: CommandLine.arguments[2])
struct Catalog: Decodable {
  struct Entry: Decodable {
    struct Item: Decodable {
      let file: String
      let aspect: Double
    }
    let variants: [Item]
  }
  let logos: [Entry]
}
let catalog = try JSONDecoder().decode(
  Catalog.self, from: Data(contentsOf: source.appendingPathComponent("logos.json")))
for item in catalog.logos.flatMap({ $0.variants }) {
  try autoreleasepool {
    let url = source.appendingPathComponent(item.file)
    guard let img = NSImage(contentsOf: url) else {
      print("FAIL", item.file)
      return
    }
    let ratio = img.size.width / img.size.height
    let w = 1620
    let h = Int((Double(w) / ratio).rounded())
    let rep = NSBitmapImageRep(
      bitmapDataPlanes: nil, pixelsWide: w, pixelsHigh: h, bitsPerSample: 8, samplesPerPixel: 4,
      hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    img.draw(
      in: NSRect(x: 0, y: 0, width: w, height: h), from: .zero, operation: .copy, fraction: 1)
    NSGraphicsContext.restoreGraphicsState()
    var nonzero = 0
    let px = rep.bitmapData!
    for i in stride(from: 3, to: rep.bytesPerRow * h, by: 4) { if px[i] > 128 { nonzero += 1 } }
    let fraction = Double(nonzero) / Double(w * h)
    if fraction < 0.015 || fraction > 0.98 || abs(ratio - item.aspect) > 0.15 {
      print("CHECK", item.file, ratio, item.aspect, fraction)
    }
    let name = item.file.replacingOccurrences(of: "/", with: "-").replacingOccurrences(
      of: ".svg", with: ".png")
    try rep.representation(using: .png, properties: [:])!.write(
      to: target.appendingPathComponent(name))
  }
}
print("Converted", catalog.logos.count, catalog.logos.flatMap { $0.variants }.count)
