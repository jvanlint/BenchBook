import AppKit
import Testing
@testable import BenchBook

/// Which fetched previews are shown at their own size: small square ones,
/// such as the site icons `LinkInfoService` saves when a page has no
/// preview image. The service's own tests are in the package.
@MainActor
struct NSImageIconTests {
    private func image(width: Int, height: Int) throws -> NSImage {
        let rep = try #require(NSBitmapImageRep(
            bitmapDataPlanes: nil, pixelsWide: width, pixelsHigh: height,
            bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
            colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0
        ))
        let image = NSImage(size: NSSize(width: width, height: height))
        image.addRepresentation(rep)
        return image
    }

    @Test func smallSquareImagesAreIcons() throws {
        #expect(try image(width: 192, height: 192).looksLikeIcon)
        #expect(try image(width: 256, height: 256).looksLikeIcon)
    }

    @Test func previewsAndLargeImagesAreNot() throws {
        #expect(try image(width: 960, height: 504).looksLikeIcon == false)
        #expect(try image(width: 512, height: 512).looksLikeIcon == false)
        #expect(NSImage(size: NSSize(width: 64, height: 64)).looksLikeIcon == false)  // nothing drawn
    }
}
