import BenchBookModel
import BenchBookServices
import Foundation
import Testing

/// Counted text takes its singular and plural from the package's String
/// Catalogs, so these fail if a catalog loses an entry's plural forms or
/// the code stops looking in the package's own bundle.
@Suite(.issue(82))
struct PluralTextTests {
    /// Each kind of record's count in search results.
    enum Kind: CaseIterable {
        case project, kit, paint, part, reference, buildPhoto

        func count(_ count: Int) -> String {
            switch self {
            case .project: Project.searchCount(count)
            case .kit: Kit.searchCount(count)
            case .paint: Paint.searchCount(count)
            case .part: AftermarketItem.searchCount(count)
            case .reference: Reference.searchCount(count)
            case .buildPhoto: BuildPhoto.searchCount(count)
            }
        }

        var noun: (one: String, other: String) {
            switch self {
            case .project: ("project", "projects")
            case .kit: ("kit", "kits")
            case .paint: ("paint", "paints")
            case .part: ("part", "parts")
            case .reference: ("reference", "references")
            case .buildPhoto: ("build photo", "build photos")
            }
        }
    }

    @Test(arguments: Kind.allCases)
    func searchCountsAgree(kind: Kind) {
        #expect(kind.count(1) == "1 \(kind.noun.one)")
        #expect(kind.count(2) == "2 \(kind.noun.other)")
        #expect(kind.count(21) == "21 \(kind.noun.other)")
    }

    @Test func twoCountsInOneSentenceAgreeSeparately() {
        #expect(PaintCSVImporter.Summary(added: 1, updated: 2).message.hasPrefix("1 new paint added.\n2 paints in your catalogue updated."))
    }

    @Test func mixRecipeLines() {
        #expect(MixAmount.line(parts: 1, paint: "XF-19") == "1 part XF-19")
        #expect(MixAmount.line(parts: 1.5, paint: "XF-2") == "1.5 parts XF-2")
    }
}
