import Foundation
import ImageIO
import MosaikkCore

extension Output {
  // Rendered pixels are already upright. Never copy orientation, GPS, serials, MakerNote,
  // embedded thumbnails, XMP or the photographer's free-form text into a new file.
  func encode(_ image: CGImage, photos: [Photo]) -> Data? {
    guard keepCamera, format != .png, photos.count == 1, photos[0].demo == nil else {
      return ImageFiles.encode(image, as: format, quality: quality / 100)
    }
    guard let src = CGImageSourceCreateWithURL(photos[0].url as CFURL, nil),
      let meta = CGImageSourceCopyPropertiesAtIndex(src, 0, nil) as? [String: Any]
    else { return nil }
    let data = NSMutableData()
    guard
      let dest = CGImageDestinationCreateWithData(data, format.type.identifier as CFString, 1, nil)
    else { return nil }
    var props: [CFString: Any] = [kCGImageDestinationLossyCompressionQuality: quality / 100]
    func fields(_ section: CFString, _ names: [String]) {
      guard let values = meta[section as String] as? [String: Any] else { return }
      let filtered = values.filter { names.contains($0.key) }
      if !filtered.isEmpty { props[section] = filtered }
    }
    fields(kCGImagePropertyTIFFDictionary, ["Make", "Model"])
    fields(
      kCGImagePropertyExifDictionary,
      [
        "LensMake", "LensModel", "FNumber", "ExposureTime", "ISOSpeedRatings", "ExposureBiasValue",
        "FocalLength", "FocalLenIn35mmFilm", "PhotographicSensitivity", "DateTimeOriginal",
        "OffsetTimeOriginal",
      ])
    CGImageDestinationAddImage(dest, image, props as CFDictionary)
    return CGImageDestinationFinalize(dest) ? data as Data : nil
  }
}
