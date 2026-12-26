import BenchBookCore
import Foundation
import OSLog
import SwiftData

/// Imports a CSV file the user chose into the kit or paint catalogue, for
/// the catalogue screens and the welcome window.
public struct CatalogueImport {
    public let context: ModelContext

    public init(context: ModelContext) {
        self.context = context
    }

    /// A Scalemates stash export, or a BenchBook kit or aftermarket export:
    /// kits go to Kits and parts to Aftermarket (#119).
    public func kits(from url: URL) throws -> KitCSVImporter.Summary {
        try LoggedOperation.run("Import kits CSV", .catalogueImport, details: { summary in
            "\(summary.added) added, \(summary.updated) updated, \(summary.unchanged) unchanged, " +
                "parts \(summary.partsAdded) added, \(summary.partsUpdated) updated, \(summary.partsUnchanged) unchanged, " +
                "\(summary.skipped.reduce(0) { $0 + $1.count }) skipped"
        }) {
            try KitCSVImporter(context: context).importCSV(try Self.readText(at: url, empty: KitCSVImporter.ImportError.empty))
        }
    }

    /// A BenchBook paint export.
    public func paints(from url: URL) throws -> PaintCSVImporter.Summary {
        try LoggedOperation.run("Import paints CSV", .catalogueImport, details: { summary in
            "\(summary.added) added, \(summary.updated) updated, \(summary.unchanged) unchanged, " +
                "\(summary.repeated) repeated, \(summary.problems.count) problems"
        }) {
            try PaintCSVImporter(context: context).importCSV(try Self.readText(at: url, empty: PaintCSVImporter.ImportError.empty))
        }
    }

    /// A Scalemates paint stash export: marks those paints owned.
    public func scalematesPaints(from url: URL) throws -> ScalematesPaintImporter.Summary {
        try LoggedOperation.run("Import Scalemates paints", .catalogueImport, details: { summary in
            "\(summary.markedOwned) marked owned, \(summary.added) added, \(summary.alreadyOwned) already owned, " +
                "\(summary.sameRows) repeated, \(summary.problems.count) problems"
        }) {
            try ScalematesPaintImporter(context: context).importCSV(try Self.readText(at: url, empty: PaintCSVImporter.ImportError.empty))
        }
    }

    /// The import's outcome or its error, ready for an alert.
    public func kitsReport(from url: URL) -> AlertMessage {
        do {
            let summary = try kits(from: url)
            return AlertMessage(title: summary.title, message: summary.message)
        } catch {
            return AlertMessage(title: String(localized: "Couldn't Import Kits", bundle: #bundle), message: error.localizedDescription)
        }
    }

    public func paintsReport(from url: URL) -> AlertMessage {
        do {
            return AlertMessage(title: String(localized: "Imported Paints", bundle: #bundle), message: try paints(from: url).message)
        } catch {
            return AlertMessage(title: String(localized: "Couldn't Import Paints", bundle: #bundle), message: error.localizedDescription)
        }
    }

    public func scalematesPaintsReport(from url: URL) -> AlertMessage {
        do {
            return AlertMessage(title: String(localized: "Imported Your Scalemates Stash", bundle: #bundle), message: try scalematesPaints(from: url).message)
        } catch {
            return AlertMessage(title: String(localized: "Couldn't Import Paints", bundle: #bundle), message: error.localizedDescription)
        }
    }

    /// UTF-8, or Mac Roman for older exports.
    public static func readText(at url: URL, empty: some Error) throws -> String {
        let accessing = url.startAccessingSecurityScopedResource()
        defer { if accessing { url.stopAccessingSecurityScopedResource() } }
        let data = try Data(contentsOf: url)
        guard let text = String(data: data, encoding: .utf8) ?? String(data: data, encoding: .macOSRoman) else {
            throw empty
        }
        return text
    }
}
