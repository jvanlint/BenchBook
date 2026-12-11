import BenchBookModel
import BenchBookServices
import Foundation
import SwiftData
import Testing
@testable import BenchBook

@MainActor
struct OnboardingTests {
    @Test(.issue(51)) func aNewLibraryIsWelcomedOnce() throws {
        let suite = try TemporaryDefaults()
        let defaults = suite.defaults
        #expect(Onboarding.takeWelcome(libraryIsEmpty: true, defaults: defaults))
        #expect(Onboarding.takeWelcome(libraryIsEmpty: true, defaults: defaults) == false)
    }

    /// Someone upgrading with things in their library never sees it, even if
    /// they later empty the library.
    @Test(.issue(51)) func anUpgradedLibraryIsNeverWelcomed() throws {
        let suite = try TemporaryDefaults()
        let defaults = suite.defaults
        #expect(Onboarding.takeWelcome(libraryIsEmpty: false, defaults: defaults) == false)
        #expect(Onboarding.takeWelcome(libraryIsEmpty: true, defaults: defaults) == false)
    }

    @Test(.issue(51)) func aProjectKitOrPaintMeansTheLibraryIsntEmpty() throws {
        for add in [
            { (context: ModelContext) in _ = Fixtures.makeProject("F-16C", in: context) },
            { (context: ModelContext) in context.insert(Kit(brand: "Tamiya", name: "F-16C")) },
            { (context: ModelContext) in
                var draft = PaintDraft()
                draft.brand = "Tamiya"
                draft.code = "XF-54"
                _ = try? PaintService(context: context).createPaint(from: draft)
            },
        ] {
            let context = ModelContext(try Fixtures.makeInMemoryContainer())
            #expect(Onboarding.libraryIsEmpty(context))
            add(context)
            try context.save()
            #expect(Onboarding.libraryIsEmpty(context) == false)
        }
    }
}
