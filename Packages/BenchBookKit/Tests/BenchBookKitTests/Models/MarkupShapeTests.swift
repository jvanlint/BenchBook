import BenchBookCore
import BenchBookModel
import BenchBookServices
import CoreGraphics
import Foundation
import SwiftData
import Testing

/// Ovals on images and build photos (#108).
@MainActor
struct MarkupShapeTests {
    let image = CGSize(width: 1000, height: 500)

    @Test func boxesAreNotesAndOvalsAreEllipses() {
        #expect(MarkupShape.box.kindRaw == "note")
        #expect(MarkupShape.oval.kindRaw == "ellipse")
        #expect(MarkupShape(kindRaw: "ellipse") == .oval)
        // Anything else, including kinds from a newer version, shows as a box.
        #expect(MarkupShape(kindRaw: "note") == .box)
        #expect(MarkupShape(kindRaw: "star") == .box)
        // An oval never reaches the PDF viewer's tools (a cross, #118, is its own kind).
        #expect(MarkupKind.allCases == [.note, .highlight, .arrow, .cross])
        #expect(!MarkupKind.allCases.map(\.rawValue).contains(MarkupShape.oval.kindRaw))
    }

    @Test func shiftKeepsADrawnShapeSquare() {
        // The shorter side wins, in whichever direction the drag went.
        #expect(NoteGeometry.rect(from: CGPoint(x: 100, y: 100), to: CGPoint(x: 300, y: 160), in: image, square: true)
                == CGRect(x: 100, y: 100, width: 60, height: 60))
        #expect(NoteGeometry.rect(from: CGPoint(x: 300, y: 300), to: CGPoint(x: 100, y: 250), in: image, square: true)
                == CGRect(x: 250, y: 250, width: 50, height: 50))
        // Past the image's edge it stays square and inside.
        let atEdge = NoteGeometry.rect(from: CGPoint(x: 900, y: 400), to: CGPoint(x: 1200, y: 700), in: image, square: true)
        #expect(atEdge == CGRect(x: 900, y: 400, width: 100, height: 100))
        // Without Shift, nothing changes.
        #expect(NoteGeometry.rect(from: CGPoint(x: 100, y: 100), to: CGPoint(x: 300, y: 160), in: image)
                == CGRect(x: 100, y: 100, width: 200, height: 60))
    }

    @Test func shiftKeepsAResizedShapeSquare() {
        let rect = CGRect(x: 100, y: 100, width: 200, height: 100)
        #expect(NoteGeometry.resize(rect, moving: .bottomRight, to: CGPoint(x: 400, y: 180), in: image, square: true)
                == CGRect(x: 100, y: 100, width: 80, height: 80))
        #expect(NoteGeometry.resize(rect, moving: .topLeft, to: CGPoint(x: 0, y: 20), in: image, square: true)
                == CGRect(x: 120, y: 20, width: 180, height: 180))
    }

    @Test func anOvalIsOnlyClickedInsideItsOutline() {
        let rect = CGRect(x: 100, y: 100, width: 200, height: 100)
        let centre = CGPoint(x: 200, y: 150), corner = CGPoint(x: 105, y: 105)
        #expect(NoteGeometry.contains(centre, in: rect, shape: .oval, tolerance: 0))
        #expect(NoteGeometry.contains(CGPoint(x: 299, y: 150), in: rect, shape: .oval, tolerance: 0))
        #expect(NoteGeometry.contains(corner, in: rect, shape: .oval, tolerance: 0) == false)
        #expect(NoteGeometry.contains(corner, in: rect, shape: .box, tolerance: 0))
        // The tolerance makes a thin outline easier to catch, as for boxes.
        #expect(NoteGeometry.contains(CGPoint(x: 303, y: 150), in: rect, shape: .oval, tolerance: 8))
        #expect(NoteGeometry.contains(CGPoint(x: 303, y: 150), in: rect, shape: .oval, tolerance: 0) == false)
    }

    @Test func theBadgeSitsOnTheOvalsEdge() {
        let rect = CGRect(x: 100, y: 100, width: 200, height: 100)
        #expect(NoteGeometry.badgeAnchor(for: rect, shape: .box) == CGPoint(x: 100, y: 100))
        let anchor = NoteGeometry.badgeAnchor(for: rect, shape: .oval)
        // On the outline: x²/a² + y²/b² = 1 about the centre, towards the top-left.
        let dx = (anchor.x - 200) / 100, dy = (anchor.y - 150) / 50
        #expect(abs(dx * dx + dy * dy - 1) < 0.000_001)
        #expect(anchor.x < 200 && anchor.y < 150)
    }

    @Test func notesAreDrawnAsEitherShapeAndCanChange() throws {
        let container = try Fixtures.makeInMemoryContainer()
        let context = container.mainContext
        let project = Fixtures.makeProject("F-16", in: context)
        let reference = Reference(project: project, kind: .image, title: "Cockpit")
        context.insert(reference)
        let service = ImageNoteService(context: context)
        let rect = CGRect(x: 100, y: 100, width: 200, height: 100)

        let box = try #require(try service.addNote(to: reference, pixelRect: rect, imageSize: image))
        let oval = try #require(try service.addNote(to: reference, pixelRect: rect, imageSize: image, shape: .oval))
        #expect(box.kindRaw == "note" && box.shape == .box)
        #expect(oval.kindRaw == "ellipse" && oval.shape == .oval)

        let before = (oval.x, oval.y, oval.width, oval.height, oval.createdAt)
        try service.setShape(.box, on: oval)
        #expect(oval.shape == .box)
        #expect((oval.x, oval.y, oval.width, oval.height, oval.createdAt) == before)
        #expect(reference.sortedImageNotes.map(\.id) == [box.id, oval.id])
    }
}
