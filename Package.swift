// swift-tools-version: 5.9
import PackageDescription

// Exercise the compositor without recording a screen or launching a browser.
let package = Package(
    name: "LongShot",
    platforms: [.macOS(.v14)],
    targets: [
        .target(name: "Stitching", path: "LongShot/LongPageCapture",
                exclude: ["BrowserDriver.swift", "PageCapturer.swift"]),
        .testTarget(name: "StitchingTests", dependencies: ["Stitching"])
    ]
)
