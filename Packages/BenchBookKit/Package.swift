// swift-tools-version: 6.2
import PackageDescription

/// The same language settings as the app's targets, so code behaves the
/// same in the package: Swift 6, the main actor by default, approachable
/// concurrency and imports that only reach the file they're in.
let settings: [SwiftSetting] = [
    .defaultIsolation(MainActor.self),
    .enableUpcomingFeature("NonisolatedNonsendingByDefault"),
    .enableUpcomingFeature("InferIsolatedConformances"),
    .enableUpcomingFeature("MemberImportVisibility"),
]

/// Code the Mac app, its extensions and a future iPhone and iPad app share.
/// No AppKit: anything that needs it stays in the app.
let package = Package(
    name: "BenchBookKit",
    platforms: [.macOS(.v15), .iOS(.v26)],
    products: [
        .library(name: "BenchBookCore", targets: ["BenchBookCore"]),
    ],
    targets: [
        /// File formats, the capture hand-off between the extensions and the
        /// app, web page and video details, and logging. No SwiftData models.
        .target(name: "BenchBookCore", swiftSettings: settings),
    ]
)
