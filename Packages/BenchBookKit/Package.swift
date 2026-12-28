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
/// No AppKit: anything that needs it stays in the app. Each module has its
/// own String Catalog, so its text is looked up with `bundle: #bundle`, and
/// its own privacy manifest, for the APIs Apple asks apps to give reasons for.
let package = Package(
    name: "BenchBookKit",
    defaultLocalization: "en",
    platforms: [.macOS(.v15), .iOS(.v26)],
    products: [
        .library(name: "BenchBookCore", targets: ["BenchBookCore"]),
        .library(name: "BenchBookModel", targets: ["BenchBookModel"]),
        .library(name: "BenchBookServices", targets: ["BenchBookServices"]),
        .library(name: "BenchBookUI", targets: ["BenchBookUI"]),
    ],
    targets: [
        /// File formats, the capture hand-off between the extensions and the
        /// app, web page and video details, and logging. No SwiftData models.
        .target(
            name: "BenchBookCore",
            resources: [.process("Localizable.xcstrings"), .copy("PrivacyInfo.xcprivacy")],
            swiftSettings: settings
        ),
        /// The SwiftData schemas, every one that shipped, the migration plan
        /// between them, and the rules and labels that go with the records.
        .target(
            name: "BenchBookModel",
            dependencies: ["BenchBookCore"],
            resources: [.process("Localizable.xcstrings"), .copy("PrivacyInfo.xcprivacy")],
            swiftSettings: settings
        ),
        /// Everything that reads and changes the library: adding, editing and
        /// deleting records, search, imports and exports, project files,
        /// backup and restore, and opening and upgrading the store.
        .target(
            name: "BenchBookServices",
            dependencies: ["BenchBookCore", "BenchBookModel"],
            resources: [.process("Localizable.xcstrings"), .copy("PrivacyInfo.xcprivacy")],
            swiftSettings: settings
        ),
        /// SwiftUI views both apps draw the same way, such as paint swatches
        /// and star ratings. No AppKit or UIKit: platform-only views stay in
        /// their app.
        .target(
            name: "BenchBookUI",
            dependencies: ["BenchBookCore", "BenchBookModel", "BenchBookServices"],
            resources: [.process("Localizable.xcstrings"), .copy("PrivacyInfo.xcprivacy")],
            swiftSettings: settings
        ),
        /// Tests of the shared code. They run outside the app and its
        /// sandbox; the stores that shipped releases made are in Fixtures.
        .testTarget(
            name: "BenchBookKitTests",
            dependencies: ["BenchBookCore", "BenchBookModel", "BenchBookServices"],
            exclude: ["Fixtures"],
            swiftSettings: settings
        ),
    ]
)
