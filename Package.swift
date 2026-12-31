// swift-tools-version: 5.10
import PackageDescription

let package = Package(
  name: "Stillarc", platforms: [.macOS(.v14)],
  targets: [
    .target(name: "MosaikkCore", path: "Vendor/MosaikkCore"),
    .executableTarget(
      name: "Stillarc", dependencies: ["MosaikkCore"], path: ".",
      exclude: ["Vendor", "Tools", "README.md", "AGENTS.md", "HANDOFF.md", "build.sh", "Info.plist"], sources: ["Sources"],
      resources: [.copy("Resources")]),
  ])
