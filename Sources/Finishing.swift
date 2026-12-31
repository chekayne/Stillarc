import CoreImage

enum ProcessEffect: String, CaseIterable, Codable {
  case dots = "网点印刷"
  case pix = "像素"
  case comic = "漫画"
  case line = "轮廓"
  case crystal = "晶格"
  case print = "线性网屏"
  case poster = "色阶海报"
  case sketch = "素描"
  case bloom = "柔光晕染"
  case chrome = "浓郁反转"
  case process = "交叉冲洗"
  case curve = "高反差黑白"
  func apply(_ image: CIImage, strength: Double) -> CIImage {
    let x = image.extent
    let scale = max(1, max(x.width, x.height) / 240)
    let result: CIImage
    switch self {
    case .dots:
      result = image.applyingFilter("CICMYKHalftone", parameters: ["inputWidth": scale * 1.8])
    case .pix: result = image.applyingFilter("CIPixellate", parameters: ["inputScale": scale * 2])
    case .comic: result = image.applyingFilter("CIComicEffect")
    case .line: result = image.applyingFilter("CIEdges", parameters: ["inputIntensity": 4.5])
    case .crystal:
      result = image.applyingFilter("CICrystallize", parameters: ["inputRadius": scale * 2.1])
    case .print:
      result = image.applyingFilter("CILineScreen", parameters: ["inputWidth": scale * 1.8])
    case .poster: result = image.applyingFilter("CIColorPosterize", parameters: ["inputLevels": 6])
    case .sketch: result = image.applyingFilter("CILineOverlay")
    case .bloom:
      result = image.clampedToExtent().applyingFilter(
        "CIBloom", parameters: ["inputRadius": scale * 3.5, "inputIntensity": 0.7])
    case .chrome: result = image.applyingFilter("CIPhotoEffectChrome")
    case .process: result = image.applyingFilter("CIPhotoEffectProcess")
    case .curve:
      result = image.applyingFilter("CIPhotoEffectNoir").applyingFilter(
        "CIColorControls", parameters: ["inputContrast": 1.4])
    }
    return result.cropped(to: x).applyingFilter(
      "CIDissolveTransition",
      parameters: [kCIInputTargetImageKey: image, "inputTime": 1 - strength])
  }
}
struct Finishing: Codable, Equatable {
  var effect: ProcessEffect?, mix = 85.0, highlights = 0.0, shadows = 0.0, sharp = 0.0, blur = 0.0,
    tint = 0.0, hue = 0.0, luminosity = 0.0
  var valid: Bool {
    [mix, sharp, blur].allSatisfy { (0...100).contains($0) }
      && [highlights, shadows, tint, hue, luminosity].allSatisfy { (-100...100).contains($0) }
  }
}
