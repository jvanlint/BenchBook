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

/// Owns the Aftermarket catalogue (#119): adding and editing parts, status,
/// ownership and sale changes, putting parts in projects, pictures and
/// deleting, including cleanup of stored files. Parts work like kits.
///
/// Changing a part doesn't change its project's last updated date; adding
/// a part to a project, or removing it, does.
public struct AftermarketService {
    public let context: ModelContext
    public let library: AssetLibrary

    public init(context: ModelContext, library: AssetLibrary) {
        self.context = context
        self.library = library
    }

    // MARK: Adding and editing

    /// A new part in the catalogue, and in `project` if one is given.
    @discardableResult
    public func create(from draft: AftermarketDraft, in project: Project? = nil) throws -> AftermarketItem {
        try validate(draft)
        let item = AftermarketItem(productName: "", typeRaw: draft.type.rawValue)
        context.insert(item)
        apply(draft, to: item)
        if let project { assign(item, to: project) }
        try save()
        return item
    }

    public func update(_ item: AftermarketItem, from draft: AftermarketDraft) throws {
        try validate(draft)
        guard draft != AftermarketDraft(item: item) else { return }
        apply(draft, to: item)
        item.updatedAt = .now
        try save()
    }

    /// Another of the same part: the same name, maker, number, type,
    /// material, scale, fits, page and picture, owned and BNIB, with no
    /// price, rating, sale details or notes.
    @discardableResult
    public func addCopy(of item: AftermarketItem) throws -> AftermarketItem {
        let copy = AftermarketItem(productName: item.productName, manufacturer: item.manufacturer,
                                   typeRaw: item.typeRaw, materialRaw: item.materialRaw)
        context.insert(copy)
        copy.productNumber = item.productNumber
        copy.scale = item.scale
        copy.fits = item.fits
        copy.productURL = item.productURL
        copy.imageAsset = item.imageAsset
        try save()
        return copy
    }

    public func setStatus(_ status: KitStatus, for items: [AftermarketItem]) throws {
        for item in items where item.statusRaw != status.rawValue {
            item.status = status
            item.updatedAt = .now
        }
        try save()
    }

    public func setOwned(_ owned: Bool, for items: [AftermarketItem]) throws {
        for item in items where item.isOwned != owned {
            item.isOwned = owned
            item.updatedAt = .now
        }
        try save()
    }

    /// A needed part has been bought: it's owned, and BNIB.
    public func markBought(_ items: [AftermarketItem]) throws {
        for item in items where !item.isOwned {
            item.isOwned = true
            item.status = .bnib
            item.updatedAt = .now
        }
        try save()
    }

    /// Turning For Sale off keeps the sale price.
    public func setForSale(_ forSale: Bool, for items: [AftermarketItem]) throws {
        for item in items where item.isForSale != forSale {
            item.isForSale = forSale
            item.updatedAt = .now
        }
        try save()
    }

    // MARK: Projects

    /// Adds the parts to `project`. A part in another project moves to this one.
    public func add(_ items: [AftermarketItem], to project: Project) throws {
        for item in items { assign(item, to: project) }
        try save()
    }

    /// Takes the parts out of `project`. They stay in the catalogue, unallocated.
    public func remove(_ items: [AftermarketItem], from project: Project) throws {
        for item in items where item.project?.persistentModelID == project.persistentModelID {
            item.project = nil
            touch(project)
        }
        try save()
    }

    private func assign(_ item: AftermarketItem, to project: Project) {
        guard item.project?.persistentModelID != project.persistentModelID else { return }
        if let previous = item.project { touch(previous) }
        item.project = project
        item.follow(project.status)
        touch(project)
    }

    /// A project that's just been created keeps its last updated date.
    private func touch(_ project: Project) {
        guard !context.insertedModelsArray.contains(where: { $0.persistentModelID == project.persistentModelID }) else { return }
        project.updatedAt = .now
    }

    /// Deletes the parts, then their pictures if nothing else uses them.
    public func delete(_ items: [AftermarketItem]) throws {
        let assets = Dictionary(items.compactMap(\.imageAsset).map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        for item in items { context.delete(item) }
        try save()
        try cleanup.removeIfUnused(assets.values)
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
        guard draft.hasValidPricePaid, draft.hasValidSalePrice else { throw KitError.invalidPrice }
    }

    private func apply(_ draft: AftermarketDraft, to item: AftermarketItem) {
        item.productName = draft.productName.trimmedOrNil ?? ""
        item.manufacturer = draft.manufacturer.trimmedOrNil ?? ""
        item.productNumber = draft.productNumber.trimmedOrNil
        item.typeRaw = draft.type.rawValue
        // Decals of either kind have no material.
        item.materialRaw = draft.type.isDecals ? nil : draft.material?.rawValue
        item.scale = ScaleText.normalized(draft.scale).trimmedOrNil
        item.fits = draft.fits.trimmedOrNil
        item.isOwned = draft.isOwned
        // Leaves an unknown stored status alone unless the user chose another.
        if draft.status != item.status { item.status = draft.status }
        item.stars = draft.stars
        item.productURL = draft.parsedURL
        item.pricePaid = KitPrice.parse(draft.pricePaid)
        item.isForSale = draft.isForSale
        item.salePrice = KitPrice.parse(draft.salePrice)
        item.notes = draft.notes.trimmedOrNil
    }

    /// Editing a part doesn't change its project's last updated date;
    /// `assign` and `remove` touch the projects a part moves between.
    private func save() throws {
        try context.saveOrRollback(touchingProjects: false)
    }
}
