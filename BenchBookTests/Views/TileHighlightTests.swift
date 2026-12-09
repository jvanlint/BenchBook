import Testing
@testable import BenchBook

struct TileHighlightTests {
    /// Selected tiles are all accent while the gallery is active, all grey otherwise.
    @Test(arguments: [
        (true, true, TileHighlight.emphasized),
        (true, false, .unemphasized),
        (false, true, .none),
        (false, false, .none),
    ])
    func everySelectedTileMatchesTheGallery(isSelected: Bool, galleryIsActive: Bool, expected: TileHighlight) {
        #expect(TileHighlight(isSelected: isSelected, galleryIsActive: galleryIsActive) == expected)
    }
}
