import BenchBookModel
import Foundation

extension AssetLibrary {
    /// The asset's original file, written first from `asset.data` if the
    /// file is missing (#111). Open originals through this, never by
    /// building the URL from `originalRelativePath` directly.
    public func ensureOriginal(for asset: ManagedAsset) -> URL {
        ensureOriginal(atRelativePath: asset.originalRelativePath) { asset.data }
    }
}
