import BenchBookCore
import BenchBookModel
import BenchBookServices
import Foundation
import PDFKit

/// Why a reference's PDF can't be shown, in words for the user.
nonisolated enum PDFLoadError: LocalizedError, Equatable {
    case noFile, missingFile, unreadable, locked

    var errorDescription: String? {
        switch self {
        case .noFile: String(localized: "This reference has no saved PDF.")
        case .missingFile: String(localized: "The saved copy of this PDF is missing from the library.")
        case .unreadable: String(localized: "The saved copy of this PDF can't be read.")
        case .locked: String(localized: "This PDF is protected with a password, so BenchBook can't show it. Use Open in Default App instead.")
        }
    }
}

extension PDFDocument {
    /// Loads a reference's saved PDF. The file is read into memory, so the
    /// library's copy is never held open or written to.
    static func load(_ reference: Reference, from library: AssetLibrary) async throws -> PDFDocument {
        guard let asset = reference.asset else { throw PDFLoadError.noFile }
        let url = library.url(forRelativePath: asset.originalRelativePath)
        let data: Data
        do {
            data = try await BlockingWork.run { try Data(contentsOf: url) }
        } catch {
            throw FileManager.default.fileExists(atPath: url.path) ? PDFLoadError.unreadable : PDFLoadError.missingFile
        }
        guard let document = PDFDocument(data: data), document.pageCount > 0 else { throw PDFLoadError.unreadable }
        guard !document.isLocked else { throw PDFLoadError.locked }
        return document
    }
}
