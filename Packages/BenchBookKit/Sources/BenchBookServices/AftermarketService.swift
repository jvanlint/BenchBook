import BenchBookCore
import BenchBookModel
import Foundation
import SwiftData

public enum AftermarketError: LocalizedError, Equatable {
    case blankName
    case invalidURL
    case notAnImage(String)
    case noPageImage

    public var errorDescription: String? {
        switch self {
        case .blankName: String(localized: "A part needs a name.", bundle: #bundle)
        case .invalidURL: String(localized: "The product page isn't a web address.", bundle: #bundle)
        case .notAnImage(let name): String(localized: "“\(name)” isn't an image BenchBook can use.", bundle: #bundle)
        case .noPageImage: String(localized: "The product page doesn't offer a picture BenchBook can use.", bundle: #bundle)
        }
    }
}

/// Owns a Project's aftermarket items: saving, status changes, deleting and
/// their pictures, including cleanup of stored files.
public struct AftermarketService {
    public let context: ModelContext
    public let library: AssetLibrary

    public init(context: ModelContext, library: AssetLibrary) {
        self.context = context
        self.library = library
    }

    @discardableResult
    public func create(in project: Project, from draft: AftermarketDraft) throws -> AftermarketItem {
        try validate(draft)
        let item = AftermarketItem(
            project: project,
            productName: "",
            typeRaw: draft.type.rawValue,
            materialRaw: draft.material?.rawValue,
            statusRaw: draft.status.rawValue
        )
        context.insert(item)
        apply(draft, to: item)
        project.updatedAt = .now
        try context.saveOrRollback()
        return item
    }

    public func update(_ item: AftermarketItem, from draft: AftermarketDraft) throws {
        try validate(draft)
        guard draft != AftermarketDraft(item: item) else { return }
        apply(draft, to: item)
        item.updatedAt = .now
        try context.saveOrRollback()
    }

    public func setStatus(_ status: AftermarketStatus, for items: [AftermarketItem]) throws {
        for item in items where item.statusRaw != status.rawValue {
            item.statusRaw = status.rawValue
            item.updatedAt = .now
        }
        try context.saveOrRollback()
    }

    /// Deletes the items, then their pictures if nothing else uses them.
    public func delete(_ items: [AftermarketItem]) throws {
        let assets = items.compactMap(\.imageAsset)
        for item in items { context.delete(item) }
        try context.saveOrRollback()
        try cleanup.removeIfUnused(assets)
    }

    // MARK: Pictures

    /// Copies an image file into the library as the item's picture,
    /// replacing any earlier one.
    public func setImage(from url: URL, on item: AftermarketItem) async throws {
        let asset: ManagedAsset
        do {
            asset = try await PictureImporter(library: library).importImage(from: url)
        } catch PictureImporter.PictureError.notAnImage(let name) {
            throw AftermarketError.notAnImage(name)
        }
        let assetID = asset.id
        let relativePath = asset.originalRelativePath
        let previous = item.imageAsset
        context.insert(asset)
        item.imageAsset = asset
        item.updatedAt = .now
        do {
            try context.saveOrRollback()
        } catch {
            library.removeFiles(assetID: assetID, originalRelativePath: relativePath)
            throw error
        }
        if let previous { try cleanup.removeIfUnused(previous) }
    }

    public func removeImage(from item: AftermarketItem) throws {
        guard let previous = item.imageAsset else { return }
        item.imageAsset = nil
        item.updatedAt = .now
        try context.saveOrRollback()
        try cleanup.removeIfUnused(previous)
    }

    /// Downloads the picture a product page offers for link previews into
    /// `folder`, ready for `setImage(from:on:)`.
    public static func downloadPageImage(from page: URL, into folder: URL, fetcher: PageInfoFetcher = PageInfoFetcher()) async throws -> URL {
        let info: PageInfo
        do {
            info = try await fetcher.info(for: page)
        } catch {
            throw AftermarketError.noPageImage
        }
        // Site icons aren't pictures of the product.
        guard let preview = await fetcher.previewImage(for: PageInfo(imageURLs: info.imageURLs)) else {
            throw AftermarketError.noPageImage
        }
        let isPNG = preview.data.starts(with: [0x89, 0x50, 0x4E, 0x47])
        let file = folder.appending(path: "Product Image.\(isPNG ? "png" : "jpg")", directoryHint: .notDirectory)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try preview.data.write(to: file, options: .atomic)
        return file
    }

    // MARK: Helpers

    private var cleanup: AssetCleanup { AssetCleanup(context: context, library: library) }

    private func validate(_ draft: AftermarketDraft) throws {
        guard draft.hasValidName else { throw AftermarketError.blankName }
        guard draft.hasValidURL else { throw AftermarketError.invalidURL }
    }

    private func apply(_ draft: AftermarketDraft, to item: AftermarketItem) {
        item.productName = draft.productName.trimmedOrNil ?? ""
        item.manufacturer = draft.manufacturer.trimmedOrNil ?? ""
        item.productNumber = draft.productNumber.trimmedOrNil
        item.typeRaw = draft.type.rawValue
        item.materialRaw = draft.material?.rawValue
        item.statusRaw = draft.status.rawValue
        item.scaleCompatibility = ScaleText.normalizedLeading(draft.scaleCompatibility).trimmedOrNil
        item.productURL = draft.parsedURL
        item.notes = draft.notes.trimmedOrNil
    }

}
