import BenchBookModel
import Foundation

/// Records with a creation date, for a stable export order.
public protocol Dated { var createdAt: Date { get } }
extension Reference: Dated {}
extension BuildPhoto: Dated {}
extension ProjectPaint: Dated {}
extension AftermarketItem: Dated {}
extension Kit: Dated {}
extension ReferenceTag: Dated {}
extension BuildPhotoTag: Dated {}
extension VideoMoment: Dated {}
extension Markup: Dated {}
extension EntrySheetItem: Dated {}
