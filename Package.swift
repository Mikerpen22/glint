// swift-tools-version: 6.2
import PackageDescription

let isolation: [SwiftSetting] = [
    .defaultIsolation(MainActor.self),
    .enableUpcomingFeature("NonisolatedNonsendingByDefault"),
    .enableUpcomingFeature("InferIsolatedConformances"),
]

let package = Package(
    name: "GlintKit",
    platforms: [.macOS(.v26)],
    products: [.library(name: "GlintApp", targets: ["GlintApp"])],
    targets: [
        .target(name: "GlintCore", swiftSettings: isolation),
        .target(name: "GlintOverlay", dependencies: ["GlintCore"], swiftSettings: isolation),
        .target(name: "GlintEditor", dependencies: ["GlintCore"], swiftSettings: isolation),
        .target(name: "GlintRecording", dependencies: ["GlintCore"], swiftSettings: isolation),
        .target(name: "GlintShell", dependencies: ["GlintCore"], swiftSettings: isolation),
        .target(name: "GlintBubble", dependencies: ["GlintCore"], swiftSettings: isolation),
        .target(
            name: "GlintApp",
            dependencies: ["GlintCore", "GlintOverlay", "GlintEditor", "GlintRecording", "GlintShell", "GlintBubble"],
            swiftSettings: isolation
        ),
        .testTarget(name: "GlintCoreTests", dependencies: ["GlintCore"], swiftSettings: isolation),
        .testTarget(name: "GlintOverlayTests", dependencies: ["GlintOverlay"], swiftSettings: isolation),
        .testTarget(name: "GlintRecordingTests", dependencies: ["GlintRecording"], swiftSettings: isolation),
        .testTarget(name: "GlintBubbleTests", dependencies: ["GlintBubble"], swiftSettings: isolation),
        .testTarget(name: "GlintEditorTests", dependencies: ["GlintEditor"], swiftSettings: isolation),
        .testTarget(name: "GlintShellTests", dependencies: ["GlintShell"], swiftSettings: isolation),
    ]
)
