import SwiftUI
import QuartzCore
import MosaikkCore

enum EditorTheme: String, CaseIterable {
  case dark, light, system
  var title: String {
    switch self {
    case .dark: return "深色工作室"
    case .light: return "浅色"
    case .system: return "跟随系统"
    }
  }
  var appearance: NSAppearance? {
    switch self {
    case .dark: return NSAppearance(named: .darkAqua)
    case .light: return NSAppearance(named: .aqua)
    case .system: return nil
    }
  }
}

// Keep appearance changes out of the editor's render and observation paths.
final class EditorPreferences: ObservableObject {
  private let defaults: UserDefaults
  static let sizes = [1080, 2048, 3072, 4096, 6000, 8192]
  @Published var theme: EditorTheme {
    didSet {
      guard theme != oldValue else { return }
      defaults.set(theme.rawValue, forKey: "editor.theme")
      // Collapse successive selections and let SwiftUI commit the picker first.
      let requested = theme
      DispatchQueue.main.async { [weak self] in
        guard let self, self.theme == requested else { return }
        self.applyAppearance(animated: true)
      }
    }
  }
  @Published var showSamples: Bool { didSet { defaults.set(showSamples, forKey: "editor.samples") } }
  @Published var previewEdge: Int { didSet { defaults.set(previewEdge, forKey: "editor.preview") } }
  @Published var format: ExportFormat { didSet { defaults.set(format.rawValue, forKey: "export.format") } }
  @Published var edge: Int { didSet { defaults.set(edge, forKey: "export.edge") } }
  @Published var quality: Double { didSet { defaults.set(quality, forKey: "export.quality") } }

  init(defaults: UserDefaults) {
    self.defaults = defaults
    theme = EditorTheme(rawValue: defaults.string(forKey: "editor.theme") ?? "") ?? .dark
    showSamples = defaults.object(forKey: "editor.samples") as? Bool ?? true
    let preview = defaults.integer(forKey: "editor.preview")
    previewEdge = [800, 1120, 1600].contains(preview) ? preview : 1120
    format = ExportFormat(rawValue: defaults.string(forKey: "export.format") ?? "") ?? .jpeg
    let size = defaults.integer(forKey: "export.edge")
    edge = Self.sizes.contains(size) ? size : 0
    let q = defaults.double(forKey: "export.quality")
    quality = (10...100).contains(q) ? q : 94
  }

  func applyAppearance(animated: Bool = false) {
    let target = theme.appearance
    guard NSApp.appearance?.name != target?.name else { return }
    // Let Core Animation composite the window. Never capture or decode a photo here.
    if animated && !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion {
      let fade = CATransition()
      fade.type = .fade
      fade.duration = 0.20
      fade.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
      for window in NSApp.windows where window.isVisible && window.level == .normal {
        window.contentView?.layer?.add(fade, forKey: "stillarc.appearance")
      }
    }
    NSApp.appearance = target
  }
}

struct AppearancePicker: View {
  @ObservedObject var prefs: EditorPreferences
  var body: some View {
    Picker("外观", selection: $prefs.theme) {
      ForEach(EditorTheme.allCases, id: \.self) { Text($0.title).tag($0) }
    }
  }
}

struct PreferencesView: View {
  let m: Studio
  @ObservedObject var prefs: EditorPreferences
  var body: some View {
    Form {
      Section("工作室") {
        AppearancePicker(prefs: prefs).pickerStyle(.segmented)
        Toggle("启动时载入示例照片", isOn: $prefs.showSamples)
        Picker("拖动时的预览", selection: $prefs.previewEdge) {
          Text("流畅").tag(800)
          Text("均衡").tag(1120)
          Text("清晰").tag(1600)
        }.pickerStyle(.segmented)
        .help("拖动时长边为 \(String(prefs.previewEdge)) px，松开后为 1600 px")
      }
      Section {
        Picker("格式", selection: $prefs.format) {
          Text("JPEG").tag(ExportFormat.jpeg)
          Text("PNG").tag(ExportFormat.png)
          Text("HEIC").tag(ExportFormat.heic)
        }.pickerStyle(.segmented)
        Picker("长边尺寸", selection: $prefs.edge) {
          Text("自动").tag(0)
          ForEach(EditorPreferences.sizes, id: \.self) { Text("\(String($0)) px").tag($0) }
        }
        LabeledContent("压缩质量") {
          Slider(value: Binding(
            get: { prefs.quality },
            set: { if prefs.quality != $0.rounded() { prefs.quality = $0.rounded() } }
          ), in: 10...100).frame(width: 172).accessibilityLabel("压缩质量")
          Text(prefs.format == .png ? "无损" : "\(Int(prefs.quality))%")
            .monospacedDigit().frame(width: 45, alignment: .trailing)
        }.disabled(prefs.format == .png)
      } header: {
        Text("导出默认值")
      }
    }
    .formStyle(.grouped)
    .navigationTitle("Stillarc 设置")
    .frame(width: 490, height: 342)
    .onChange(of: prefs.format) { _, value in m.output.format = value }
    .onChange(of: prefs.edge) { _, value in m.output.edge = value }
    .onChange(of: prefs.quality) { _, value in m.output.quality = value }
  }
}
