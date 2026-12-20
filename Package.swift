// swift-tools-version: 6.0
import PackageDescription
import Foundation
let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().path
#if arch(arm64)
let host = "arm64"
#else
let host = "x86_64"
#endif
let arch = ProcessInfo.processInfo.environment["AKIS_ARCH"] ?? ProcessInfo.processInfo.environment["CLEARPANE_ARCH"] ?? ProcessInfo.processInfo.environment["BINOCULARS_ARCH"] ?? host
let deps = "\(root)/.deps/\(arch)"
let sdkRoot = ProcessInfo.processInfo.environment["SDKROOT"] ?? ""
let akisSwiftSettings: [SwiftSetting] = sdkRoot.contains("MacOSX15") ? [.define("AKIS_MACOS15_SDK")] : []
let package = Package(
    name: "Akis",
    platforms: [.macOS("15.0")],
    products: [.executable(name: "Akis", targets: ["Akis"]),
               .executable(name: "AkisChecks", targets: ["ViewerCoreTests"])],
    targets: [
        .target(name: "CImageDecoder", publicHeadersPath: "include",
                cSettings: [.unsafeFlags(["-I\(deps)/include"])],
                linkerSettings: [.unsafeFlags(["-L\(deps)/lib"]), .linkedLibrary("avif"), .linkedLibrary("aom"), .linkedLibrary("webpdecoder"), .linkedLibrary("raw"), .linkedLibrary("c++"), .linkedLibrary("z")]),
        .target(name: "ViewerCore", dependencies: ["CImageDecoder"]),
        .executableTarget(name: "Akis", dependencies: ["ViewerCore"], swiftSettings: akisSwiftSettings),
        .executableTarget(name: "ViewerCoreTests", dependencies: ["ViewerCore"], path: "Tests/ViewerCoreTests", resources: [.copy("Fixtures")])
    ]
)
