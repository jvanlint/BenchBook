import AppKit

extension NSImage {
    /// A small square image, such as a site icon, which looks best shown at
    /// its own size rather than stretched to fill a tile.
    var looksLikeIcon: Bool {
        guard let rep = representations.first else { return false }
        return rep.pixelsWide == rep.pixelsHigh && rep.pixelsWide <= 256
    }
}
