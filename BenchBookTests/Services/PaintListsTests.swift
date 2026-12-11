import BenchBookModel
import BenchBookServices
import Foundation
import SwiftData
import Testing
@testable import BenchBook

/// The website's paint lists: reading the manifest and adding chosen ranges.
@Suite(.issue(53))
@MainActor
struct PaintListsTests {
    let manifestURL: URL

    static let manifest = #"""
    {
      "format": 1,
      "future": "ignored",
      "lists": [
        { "file": "Tamiya_paints.csv", "brand": "Tamiya", "paints": 3,
          "ranges": [
            { "name": "Acrylic XF", "paints": 2, "type": "Alcohol-compatible acrylic", "swatches": ["#333333", "bluish", "#734834"] },
            { "name": "Lacquer LP", "paints": 1, "type": "Lacquer" }
          ] },
        { "file": "AK_Real_Color_paints.csv", "brand": "AK Interactive",
          "ranges": [ { "name": "Real Color", "paints": 1 } ] },
        { "file": "AK_more.csv", "brand": "AK Interactive",
          "ranges": [ { "name": "AIR", "paints": 5 }, { "name": "real color", "paints": 9 } ] },
        { "file": "../secrets.csv", "brand": "Sneaky", "ranges": [ { "name": "A", "paints": 1 } ] },
        { "file": "https://elsewhere.example/x.csv", "brand": "Elsewhere", "ranges": [ { "name": "A", "paints": 1 } ] },
        { "file": "NoBrand.csv", "brand": " ", "ranges": [ { "name": "A", "paints": 1 } ] },
        { "brand": "No File" },
        { "file": "Empty.csv", "brand": "Empty", "ranges": [ { "name": "" } ] }
      ]
    }
    """#

    nonisolated static let tamiya = """
    Brand,Range,Code,Name,Type,Standard,Colour
    Tamiya,Acrylic XF,XF-1,Flat Black,Alcohol-compatible acrylic,,#333333
    Tamiya,Acrylic XF,XF-54,Dark Sea Grey,Alcohol-compatible acrylic,BS 381C 638,#52565F
    Tamiya,Lacquer LP,LP-1,Black,Lacquer,,#000000
    """

    let container: ModelContainer
    var context: ModelContext { container.mainContext }

    init() throws {
        container = try Fixtures.makeInMemoryContainer()
        manifestURL = try URL(test: "https://example.com/assets/paints/paint-lists.json")
    }

    private func brands() throws -> [PaintListBrand] {
        try PaintLists.brands(in: Data(Self.manifest.utf8), manifestURL: manifestURL)
    }

    @Test func theManifestListsBrandsAlphabeticallyWithTheirRanges() throws {
        let brands = try brands()
        #expect(brands.map(\.name) == ["AK Interactive", "Tamiya"])
        // A brand's lists come together; a range in two lists is kept once.
        #expect(brands[0].ranges.map(\.name) == ["AIR", "Real Color"])
        #expect(brands[0].paints == 6)
        let xf = try #require(brands[1].ranges.first)
        #expect(xf.type == .alcoholAcrylic)
        #expect(xf.swatches == ["#333333", "#734834"])
        #expect(xf.file == URL(string: "https://example.com/assets/paints/Tamiya_paints.csv"))
    }

    @Test func listsOutsideTheManifestsFolderAreSkipped() {
        #expect(PaintLists.fileURL("../secrets.csv", beside: manifestURL) == nil)
        #expect(PaintLists.fileURL("https://elsewhere.example/x.csv", beside: manifestURL) == nil)
        #expect(PaintLists.fileURL("sub/x.csv", beside: manifestURL) == nil)
        #expect(PaintLists.fileURL(".hidden.csv", beside: manifestURL) == nil)
        #expect(PaintLists.fileURL("Tamiya_paints.csv", beside: manifestURL) != nil)
    }

    @Test func aNewerFormatAsksForANewerBenchBook() {
        #expect(throws: PaintLists.LoadError.newerFormat) {
            try PaintLists.brands(in: Data(#"{"format": 2, "lists": []}"#.utf8), manifestURL: manifestURL)
        }
        #expect(throws: PaintLists.LoadError.notAManifest) {
            try PaintLists.brands(in: Data("<html>".utf8), manifestURL: manifestURL)
        }
    }

    @Test func onlyTheChosenRangesAreAddedNotOwned() throws {
        let summary = try PaintLists.add([(Self.tamiya, Set(["acrylic xf"]))], to: context)
        #expect(summary == PaintLists.Summary(added: 2))
        let paints = try context.fetch(FetchDescriptor<Paint>())
        #expect(Set(paints.map(\.code)) == ["XF-1", "XF-54"])
        #expect(paints.allSatisfy { !$0.isOwned })
        let grey = try #require(paints.first { $0.code == "XF-54" })
        #expect(grey.type == .alcoholAcrylic)
        #expect(grey.standardSystemRaw.isEmpty == false)
    }

    /// A list never changes what the user has: adding it again, or over
    /// paints they've edited, leaves them as they are.
    @Test func paintsAlreadyInTheCatalogueAreLeftAlone() throws {
        try PaintLists.add([(Self.tamiya, Set(["acrylic xf"]))], to: context)
        let black = try #require(try context.fetch(FetchDescriptor<Paint>()).first { $0.code == "XF-1" })
        try PaintService(context: context).setOwned(true, for: black)
        black.name = "My Black"
        try context.save()

        let summary = try PaintLists.add([(Self.tamiya, Set(["acrylic xf", "lacquer lp"]))], to: context)
        #expect(summary == PaintLists.Summary(added: 1, alreadyThere: 2))
        #expect(black.isOwned)
        #expect(black.name == "My Black")
    }

    @Test func eachListIsDownloadedOnce() async throws {
        let brands = try brands()
        let ranges = brands[1].ranges
        let fetched = Fetched()
        let summary = try await PaintLists.add(ranges, to: context) { url, _ in
            await fetched.append(url)
            return Data(Self.tamiya.utf8)
        }
        #expect(summary.added == 3)
        #expect(await fetched.urls.map(\.lastPathComponent) == ["Tamiya_paints.csv"])
    }

    @Test func nothingIsAddedWhenADownloadFails() async throws {
        let ranges = try brands().flatMap(\.ranges)
        await #expect(throws: URLError.self) {
            try await PaintLists.add(ranges, to: context) { url, _ in
                if url.lastPathComponent == "AK_more.csv" { throw URLError(.notConnectedToInternet) }
                return Data(Self.tamiya.utf8)
            }
        }
        #expect(try context.fetchCount(FetchDescriptor<Paint>()) == 0)
    }
}

private actor Fetched {
    var urls: [URL] = []
    func append(_ url: URL) { urls.append(url) }
}
