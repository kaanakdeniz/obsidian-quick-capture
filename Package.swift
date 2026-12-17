// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "ObsidianQuickCapture",
    platforms: [.macOS(.v13)],
    products: [
        .executable(name: "QuickCapture", targets: ["QuickCapture"]),
        .executable(name: "CaptureCoreChecks", targets: ["CaptureCoreChecks"]),
        .executable(name: "UpdateChecks", targets: ["UpdateChecks"]),
    ],
    targets: [
        .target(name: "CaptureCore"),
        .executableTarget(name: "QuickCapture", dependencies: ["CaptureCore"]),
        .executableTarget(name: "CaptureCoreChecks", dependencies: ["CaptureCore"], path: "Tests/CaptureCoreTests"),
        .executableTarget(name: "UpdateChecks", dependencies: ["CaptureCore"], path: "Tests/UpdateChecks"),
    ]
)
