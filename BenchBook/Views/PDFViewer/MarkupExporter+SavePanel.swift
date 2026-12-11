import AppKit
import BenchBookModel
import BenchBookServices
import PDFKit
import UniformTypeIdentifiers

extension MarkupExporter {
    /// Asks where to save, then writes a separate PDF with the reference's
    /// markups drawn in. The library's copy is untouched. Does nothing if
    /// the user cancels.
    static func saveMarkedUpCopy(of reference: Reference, from library: AssetLibrary) async throws {
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.pdf]
        panel.nameFieldStringValue = String(localized: "\(reference.displayTitle) (Marked Up)")
        panel.canCreateDirectories = true
        guard panel.runModal() == .OK, let destination = panel.url else { return }
        do {
            // A fresh copy, so no viewer's on-screen markups are part of it.
            let source = try await PDFDocument.load(reference, from: library)
            guard let data = markedUpData(of: source, markups: MarkupItem.items(for: reference.sortedMarkups)) else {
                throw PDFLoadError.unreadable
            }
            try data.write(to: destination, options: .atomic)
        } catch {
            throw ExportError(underlying: error)
        }
    }

    struct ExportError: LocalizedError {
        let underlying: Error
        var errorDescription: String? {
            String(localized: "The marked-up copy couldn't be saved. \(underlying.localizedDescription)")
        }
    }
}
