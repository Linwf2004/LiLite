// swift-tools-version: 5.10
// CI retrigger after queued runner cancellation (rounds 6-7); iOS 27 APIs compiler-guarded for Xcode 26 fallback.
import PackageDescription
import Foundation

// Built by LiLite.xcodeproj (the app target) for iphoneos or iphonesimulator; see build.sh.
// Development device builds (`build.sh --sign-dev`) keep -O but compile in parallel batches and
// incrementally instead of one single-threaded whole-module job; delivery builds are unchanged.
let fastBuild = ProcessInfo.processInfo.environment["PILI_FAST_BUILD"] == "1"
let developmentFlags: [SwiftSetting] = fastBuild ? [.unsafeFlags(["-no-whole-module-optimization"])] : []

// iOS 15 branch: Firebase is disabled (see Sources/CFirebaseTelemetry/Telemetry.m
// and docs/ios15.md), so there are no Firebase binary targets to stage.

let package = Package(
  name: "PiliNative",
  platforms: [.iOS("15.0")],
  products: [.library(name: "PiliNative", targets: ["PiliNative"])],
  dependencies: [.package(path: "Wire"), .package(path: "ArchiveKit"), .package(path: "MediaKit"), .package(path: "ColorKit")],
  targets: [
    .target(
      name: "CFirebaseTelemetry",
      dependencies: []),
    .target(
      name: "PiliNative",
      dependencies: [
        "CFirebaseTelemetry",
        .product(name: "PiliWire", package: "Wire"),
        .product(name: "PiliArchive", package: "ArchiveKit"),
        .product(name: "MaterialColorUtilities", package: "ColorKit"),
        .product(name: "CLiveRemux", package: "MediaKit"),
        .product(name: "CMPV", package: "MediaKit"),
      ],
      resources: [.copy("Notices"), .copy("UpscaleAssets")],
      swiftSettings: developmentFlags)
  ]
)
