import BenchBookCore
import BenchBookModel
import Foundation
import PDFKit

/// Why a reference's PDF can't be shown, in words for the user.
public nonisolated enum PDFLoadError: LocalizedError, Equatable {
    case noFile, missingFile, unreadable, locked

    public var errorDescription: String? {
        switch self {
        case .noFile: String(localized: "This reference has no saved PDF.", bundle: #bundle)
        case .missingFile: String(localized: "The saved copy of this PDF is missing from the library.", bundle: #bundle)
        case .unreadable: String(localized: "The saved copy of this PDF can't be read.", bundle: #bundle)
        case .locked: String(localized: "This PDF is protected with a password, so BenchBook can't show it. Use Open in Default App instead.", bundle: #bundle)
        }
    }
}

extension PDFDocument {
    /// Loads a reference's saved PDF. The file is read into memory, so the
    /// library's copy is never held open or written to.
    public static func load(_ reference: Reference, from library: AssetLibrary) async throws -> PDFDocument {
        guard let asset = reference.asset else { throw PDFLoadError.noFile }
        let url = library.ensureOriginal(for: asset)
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
