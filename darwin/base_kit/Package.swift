// swift-tools-version: 5.9
import Foundation
import PackageDescription

let plugin = Target.target(name: "base_kit", resources: [.process("PrivacyInfo.xcprivacy")])
let package = Package(name: "base_kit", platforms: [.iOS(.v13), .macOS(.v10_15)],
                      products: [.library(name: "base-kit", targets: ["base_kit"])], targets: [plugin])
let siblings = URL(fileURLWithPath: Context.packageDirectory).deletingLastPathComponent()
if FileManager.default.fileExists(atPath: siblings.appendingPathComponent("FlutterFramework/Package.swift").path) {
    package.dependencies.append(.package(name: "FlutterFramework", path: "../FlutterFramework"))
    plugin.dependencies.append(.product(name: "FlutterFramework", package: "FlutterFramework"))
}
