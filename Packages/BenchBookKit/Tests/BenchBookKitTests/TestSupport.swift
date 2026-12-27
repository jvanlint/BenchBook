import BenchBookModel
import BenchBookServices
import CoreGraphics
import Foundation
import ImageIO
import SwiftData
import Testing
import UniformTypeIdentifiers

// Helpers for the package's tests. The app's tests have their own copy in
// BenchBookTests/TestSupport.swift, which draws images with AppKit; these
// use Core Graphics, as the package has no AppKit.

/// A temporary folder removed when the value is released.
final class TemporaryFolder {
    let url: URL

    init() throws {
        url = FileManager.default.temporaryDirectory
            .appending(path: "BenchBookKitTests-\(UUID().uuidString)", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
    }

    deinit {
        try? FileManager.default.removeItem(at: url)
    }

    func file(_ name: String) -> URL {
        url.appending(path: name, directoryHint: .notDirectory)
    }
}

extension URL {
    /// A URL written in a test. One that doesn't parse fails the test
    /// instead of crashing the run.
    init(test string: String) throws {
        self = try #require(URL(string: string))
    }
}

/// A defaults domain of its own, kept in a temporary folder and removed with
/// it. These tests run outside the sandbox, where a named domain would be
/// written to the real ~/Library/Preferences; a full path keeps it out.
final class TemporaryDefaults {
    private let folder: TemporaryFolder
    let defaults: UserDefaults

    init() throws {
        folder = try TemporaryFolder()
        defaults = try #require(UserDefaults(suiteName: folder.file("defaults").path))
    }
}

enum Fixtures {
    /// The repository's spec/fixtures folder, shared with the Windows app.
    /// Found from this file: Packages/BenchBookKit/Tests/BenchBookKitTests.
    nonisolated static let specFixtures = URL(filePath: #filePath)
        .deletingLastPathComponent() // BenchBookKitTests
        .deletingLastPathComponent() // Tests
        .deletingLastPathComponent() // BenchBookKit
        .deletingLastPathComponent() // Packages
        .deletingLastPathComponent() // the repository
        .appending(path: "spec/fixtures", directoryHint: .isDirectory)

    static func makeInMemoryContainer() throws -> ModelContainer {
        try PersistenceController.makeContainer(
            configuration: ModelConfiguration(schema: PersistenceController.schema, isStoredInMemoryOnly: true, cloudKitDatabase: .none)
        )
    }

    @discardableResult
    static func writePNG(to url: URL, width: Int = 8, height: Int = 6, red: CGFloat = 1) throws -> URL {
        try write(image(width: width, height: height, red: red), as: .png, to: url)
    }

    @discardableResult
    static func writeJPEG(to url: URL) throws -> URL {
        try write(image(width: 10, height: 10, red: 0.5), as: .jpeg, to: url)
    }

    @discardableResult
    static func writeHEIC(to url: URL) throws -> URL {
        try write(image(width: 12, height: 9, red: 0.5), as: .heic, to: url)
    }

    @discardableResult
    static func writeAVIF(to url: URL) throws -> URL {
        try write(image(width: 12, height: 9, red: 0.5), as: try #require(UTType("public.avif")), to: url)
    }

    @discardableResult
    static func writePDF(to url: URL) throws -> URL {
        var box = CGRect(x: 0, y: 0, width: 200, height: 200)
        let context = try #require(CGContext(url as CFURL, mediaBox: &box, nil))
        context.beginPDFPage(nil)
        context.fill(CGRect(x: 10, y: 10, width: 50, height: 50))
        context.endPDFPage()
        context.closePDF()
        return url
    }

    @discardableResult
    static func writeText(_ text: String, to url: URL) throws -> URL {
        try Data(text.utf8).write(to: url)
        return url
    }

    static func makeProject(_ name: String, in context: ModelContext) -> Project {
        let project = Project(name: name)
        context.insert(project)
        try? context.save()
        return project
    }

    /// Red fixed, green rising from left to right, as the app's tests draw it.
    private static func image(width: Int, height: Int, red: CGFloat) throws -> CGImage {
        let context = try #require(CGContext(
            data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ))
        for x in 0..<width {
            context.setFillColor(red: red, green: CGFloat(x) / CGFloat(width), blue: 0, alpha: 1)
            context.fill(CGRect(x: x, y: 0, width: 1, height: height))
        }
        return try #require(context.makeImage())
    }

    private static func write(_ image: CGImage, as type: UTType, to url: URL) throws -> URL {
        let destination = try #require(CGImageDestinationCreateWithURL(url as CFURL, type.identifier as CFString, 1, nil))
        CGImageDestinationAddImage(destination, image, nil)
        try #require(CGImageDestinationFinalize(destination))
        return url
    }
}

extension PaintDraft {
    /// Sets the standard from text such as "FS 36270", as the upgrade reads it.
    mutating func setStandard(_ text: String) {
        let standard = PaintStandardParser.parse(text)
        standardSystem = standard?.system
        standardCode = standard?.code ?? ""
    }
}

extension PaintStandard {
    static func fs(_ code: String) -> PaintStandard { PaintStandard(system: .fs595, code: code) }
}

extension Testing.Tag {
    /// The networking layer, with canned responses rather than the internet.
    @Tag static var networking: Self
    /// Takes noticeably longer than the rest, at 0.2 s or more.
    @Tag static var slow: Self
}

extension Trait where Self == Bug {
    /// The BenchBook issue a test was written for, so a failure leads back
    /// to it: github.com/jvanlint/BenchBook/issues/<number>. Swift Testing
    /// takes a link only as a literal, so the number is the bug's ID.
    static func issue(_ number: Int) -> Self {
        .bug(id: number)
    }
}
