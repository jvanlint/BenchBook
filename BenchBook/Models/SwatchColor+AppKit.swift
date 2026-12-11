import AppKit
import BenchBookModel
import SwiftUI

extension SwatchColor {
    /// "#RRGGBB" for a colour chosen in a colour well, in sRGB.
    static func hex(from color: Color) -> String? {
        guard let srgb = NSColor(color).usingColorSpace(.sRGB) else { return nil }
        return hex(red: srgb.redComponent, green: srgb.greenComponent, blue: srgb.blueComponent)
    }
}
