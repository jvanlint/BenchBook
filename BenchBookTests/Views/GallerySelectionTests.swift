import CoreGraphics
import Foundation
import Testing
@testable import BenchBook

/// The selection rules shared by the References and Build Photos galleries.
@Suite(.issue(60))
@MainActor
struct GallerySelectionTests {
    let ids = (0..<6).map { _ in UUID() }
    let gallery = GallerySelection()

    init() {
        gallery.order = ids
    }

    @Test func aClickSelectsOneTile() {
        gallery.click(ids[1], command: false, shift: false)
        gallery.click(ids[3], command: false, shift: false)
        #expect(gallery.selected == [ids[3]])
    }

    @Test func commandClickAddsAndRemoves() {
        gallery.click(ids[1], command: false, shift: false)
        gallery.click(ids[3], command: true, shift: false)
        #expect(gallery.selected == [ids[1], ids[3]])
        gallery.click(ids[1], command: true, shift: false)
        #expect(gallery.selected == [ids[3]])
    }

    @Test func shiftClickSelectsARangeFromTheAnchorInEitherDirection() {
        gallery.click(ids[2], command: false, shift: false)
        gallery.click(ids[4], command: false, shift: true)
        #expect(gallery.selected == Set(ids[2...4]))
        gallery.click(ids[0], command: false, shift: true)
        #expect(gallery.selected == Set(ids[0...2]))
    }

    @Test func shiftClickWithNoAnchorSelectsJustThatTile() {
        gallery.click(ids[4], command: false, shift: true)
        #expect(gallery.selected == [ids[4]])
    }

    @Test func actionsApplyToTheSelectionOnlyWhenTheTileIsPartOfIt() {
        gallery.click(ids[3], command: false, shift: false)
        gallery.click(ids[1], command: true, shift: false)
        // Grid order, not the order they were chosen in.
        #expect(gallery.targets(for: ids[3]) == [ids[1], ids[3]])
        #expect(gallery.targets(for: ids[5]) == [ids[5]])
    }

    @Test func selectAllClearAndDeselect() {
        gallery.selectAll()
        #expect(gallery.selected == Set(ids))
        gallery.deselect(ids[0...1])
        #expect(gallery.selected == Set(ids[2...]))
        gallery.clear()
        #expect(gallery.selected.isEmpty)
        // With no anchor, ⇧-click starts afresh.
        gallery.click(ids[2], command: false, shift: true)
        #expect(gallery.selected == [ids[2]])
    }

    @Test func revealSelectsAndScrollsToTheTile() {
        gallery.click(ids[0], command: false, shift: false)
        gallery.reveal(ids[4])
        #expect(gallery.selected == [ids[4]])
        #expect(gallery.scrollTarget == ids[4])
        gallery.click(ids[5], command: false, shift: true)
        #expect(gallery.selected == Set(ids[4...5]))
    }

    @Test func deleteAppliesOnlyWhileTheGalleryIsInUse() {
        gallery.click(ids[1], command: false, shift: false)
        gallery.windowIsActive = true
        #expect(gallery.deleteKeyTargets() == nil)  // last click was elsewhere
        gallery.wasClicked = true
        #expect(gallery.deleteKeyTargets() == [ids[1]])

        gallery.pendingDeletion = [ids[1]]
        #expect(gallery.deleteKeyTargets() == nil)  // already asking
        gallery.pendingDeletion = []

        gallery.windowIsActive = false
        #expect(gallery.deleteKeyTargets() == nil)
    }

    @Test func deleteUsesTheFocusedTileWhenNothingIsSelected() {
        gallery.windowIsActive = true
        gallery.focusedID = ids[2]
        #expect(gallery.isActive)
        #expect(gallery.deleteKeyTargets() == [ids[2]])
    }

    /// Tiles at x = 0, 100, 200… in one row, 80 points wide.
    private func layOutInARow() {
        for (index, id) in ids.enumerated() {
            gallery.marquee.frames[id] = CGRect(x: index * 100, y: 0, width: 80, height: 80)
        }
    }

    @Test func aRectangleSelectsTheTilesItTouchesAndEscPutsTheSelectionBack() {
        layOutInARow()
        gallery.click(ids[5], command: false, shift: false)

        gallery.drag(from: CGPoint(x: 90, y: -10), to: CGPoint(x: 250, y: 40), command: false, shift: false)
        #expect(gallery.selected == [ids[1], ids[2]])
        #expect(gallery.rectangle != nil)

        gallery.cancelDrag()
        #expect(gallery.selected == [ids[5]])
        #expect(gallery.rectangle == nil)
        gallery.endDrag()
    }

    @Test func shiftDraggingAddsToTheSelection() {
        layOutInARow()
        gallery.click(ids[5], command: false, shift: false)
        gallery.drag(from: CGPoint(x: -10, y: -10), to: CGPoint(x: 50, y: 40), command: false, shift: true)
        gallery.endDrag()
        #expect(gallery.selected == [ids[0], ids[5]])
        #expect(gallery.rectangle == nil)
        // The next ⇧-click ranges from the first selected tile.
        gallery.click(ids[2], command: false, shift: true)
        #expect(gallery.selected == Set(ids[0...2]))
    }
}

/// Arrow keys in a gallery of three columns:
///
///     0 1 2
///     3 4 5
///     6 7
@MainActor
struct GalleryArrowKeyTests {
    let ids = (0..<8).map { _ in UUID() }
    let gallery = GallerySelection()

    init() {
        gallery.order = ids
        for (index, id) in ids.enumerated() {
            // Tiles in a row differ in height and are centred, as in the grid.
            let height: CGFloat = index.isMultiple(of: 2) ? 100 : 80
            let top = CGFloat(index / 3) * 130 + (100 - height) / 2
            gallery.marquee.frames[id] = CGRect(x: CGFloat(index % 3) * 200, y: top, width: 180, height: height)
        }
    }

    @Test func withNothingChosenTheFirstTileIsSelected() {
        #expect(gallery.move(.right, extending: false) == ids[0])
        #expect(gallery.selected == [ids[0]])
        #expect(gallery.focusRequest == ids[0])
    }

    @Test func leftAndRightFollowGridOrderAcrossRows() {
        gallery.click(ids[2], command: false, shift: false)
        gallery.focusedID = ids[2]
        #expect(gallery.move(.right, extending: false) == ids[3])
        gallery.focusedID = ids[3]
        #expect(gallery.move(.left, extending: false) == ids[2])
        #expect(gallery.selected == [ids[2]])
    }

    @Test func upAndDownKeepTheColumn() {
        gallery.focusedID = ids[1]
        #expect(gallery.move(.down, extending: false) == ids[4])
        gallery.focusedID = ids[4]
        #expect(gallery.move(.down, extending: false) == ids[7])
        gallery.focusedID = ids[7]
        #expect(gallery.move(.up, extending: false) == ids[4])
    }

    @Test func downFromTheLastColumnGoesToTheNearestTileInAShortRow() {
        gallery.focusedID = ids[5]
        #expect(gallery.move(.down, extending: false) == ids[7])
    }

    @Test func edgesStayPut() {
        gallery.click(ids[0], command: false, shift: false)
        gallery.focusedID = ids[0]
        #expect(gallery.move(.up, extending: false) == nil)
        #expect(gallery.move(.left, extending: false) == nil)
        gallery.focusedID = ids[7]
        #expect(gallery.move(.right, extending: false) == nil)
        #expect(gallery.move(.down, extending: false) == nil)
        #expect(gallery.selected == [ids[0]])
    }

    @Test func shiftExtendsFromTheAnchor() {
        gallery.click(ids[1], command: false, shift: false)
        gallery.focusedID = ids[1]
        gallery.move(.down, extending: true)
        #expect(gallery.selected == Set(ids[1...4]))
        gallery.focusedID = ids[4]
        gallery.move(.up, extending: true)
        #expect(gallery.selected == [ids[1]])
    }
}
