// swift-tools-version: 5.9
import PackageDescription
let package = Package(name: "PrepPilot", platforms: [.macOS(.v14)], products: [.executable(name: "PrepPilot", targets: ["PrepPilot"])], targets: [.executableTarget(name: "PrepPilot")])
