import AppKit
import BenchBookModel
import BenchBookServices
import Foundation
import SwiftData
import Testing
@testable import BenchBook

/// A temporary folder removed when the value is released.
final class TemporaryFolder {
    let url: URL

    init() throws {
        url = FileManager.default.temporaryDirectory
            .appending(path: "BenchBookTests-\(UUID().uuidString)", directoryHint: .isDirectory)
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

/// A defaults domain of its own, removed when the value is released, so
/// test runs don't leave preference files behind.
final class TemporaryDefaults {
    let name = "BenchBookTests-\(UUID().uuidString)"
    let defaults: UserDefaults

    init() throws {
        defaults = try #require(UserDefaults(suiteName: name))
    }

    deinit {
        UserDefaults.standard.removePersistentDomain(forName: name)
    }
}

/// Checks `condition` until it holds, for what can only be seen by looking,
/// such as AppKit having drawn a window. Gives up after `timeout`, which is
/// generous: on a fast machine it holds straight away.
@MainActor
func eventually(timeout: Duration = .seconds(10), _ condition: () -> Bool) async throws -> Bool {
    let deadline = ContinuousClock.now + timeout
    while !condition() {
        guard ContinuousClock.now < deadline else { return false }
        try await Task.sleep(for: .milliseconds(50))
    }
    return true
}

enum Fixtures {
    /// The repository's spec/fixtures folder, shared with the Windows app.
    /// Found from this file, which sits at the top of the test folder.
    nonisolated static let specFixtures = URL(filePath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
        .appending(path: "spec/fixtures", directoryHint: .isDirectory)

    static func makeInMemoryContainer() throws -> ModelContainer {
        try PersistenceController.makeContainer(
            configuration: ModelConfiguration(schema: PersistenceController.schema, isStoredInMemoryOnly: true)
        )
    }

    @discardableResult
    static func writePNG(to url: URL, width: Int = 8, height: Int = 6, red: CGFloat = 1) throws -> URL {
        try #require(try imageRep(width: width, height: height, red: red).representation(using: .png, properties: [:]))
            .write(to: url)
        return url
    }

    @discardableResult
    static func writeJPEG(to url: URL) throws -> URL {
        try #require(try imageRep(width: 10, height: 10, red: 0.5).representation(using: .jpeg, properties: [:]))
            .write(to: url)
        return url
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

    private static func imageRep(width: Int, height: Int, red: CGFloat) throws -> NSBitmapImageRep {
        let rep = try #require(NSBitmapImageRep(
            bitmapDataPlanes: nil, pixelsWide: width, pixelsHigh: height,
            bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
            colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0
        ))
        for x in 0..<width {
            for y in 0..<height {
                rep.setColor(NSColor(deviceRed: red, green: CGFloat(x) / CGFloat(width), blue: 0, alpha: 1), atX: x, y: y)
            }
        }
        return rep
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
    /// Opens AppKit windows or views.
    @Tag static var appKit: Self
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
