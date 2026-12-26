import BenchBookCore
import Foundation
import OSLog
import SwiftData

/// Every shipped schema, oldest first. For each model change:
/// 1. Add a new `VersionedSchema` and stage; never edit a schema that has shipped.
/// 2. Update spec/library-format.md and add a row to spec/changes.md.
/// 3. Add a fixture set for the new version to spec/fixtures/format (see
///    its README); `FormatFixtureTests` fails until there is one.
/// 4. Once a release ships it, add a store made by that release and the
///    schema's hash (see Packages/BenchBookKit/Tests/BenchBookKitTests/Fixtures/Stores/README.md).
///    `ShippedStoreUpgradeTests` fails if a shipped schema changes.
///
/// Schema 1 is the 1.0 baseline. Libraries from the 0.9 betas still open,
/// as SwiftData upgrades them itself, but their image notes are dropped.
/// Schema 2 adds build photos and schema 3 adds kits; both upgrades only
/// add, so they're lightweight. Schema 4 links kits to projects and removes
/// the project's own kit fields, after copying them into its notes.
/// Schema 5 splits paint standards into a system and a code. Schema 6 adds
/// mixes, which only adds, so it's lightweight. Schema 7 adds an aftermarket
/// item's material and moves material-style types into it. Schema 8 adds
/// entry sheets and two indexes, which only adds, so it's lightweight.
/// Schema 9 adds a project's favourite flag, which only adds, so it's
/// lightweight. Schema 10 makes the library ready for iCloud: defaults on
/// every attribute, optional to-many lists renamed with `originalName`, and
/// a file's `data`. No values change, so it's lightweight. Schema 11 adds a
/// project's reference sort and each reference's place in a custom order,
/// and Schema 12 adds checklists; both only add, so they're lightweight.
/// Schema 13 turns aftermarket items into a catalogue (#119): it adds kit
/// fields and renames one, so it's lightweight, and `AftermarketUpgrade`
/// converts the old statuses once the library is open.
public enum BenchBookMigrationPlan: SchemaMigrationPlan {
    public static var schemas: [any VersionedSchema.Type] {
        [BenchBookSchemaV1.self, BenchBookSchemaV2.self, BenchBookSchemaV3.self, BenchBookSchemaV4.self,
         BenchBookSchemaV5.self, BenchBookSchemaV6.self, BenchBookSchemaV7.self,
         BenchBookSchemaV8.self, BenchBookSchemaV9.self, BenchBookSchemaV10.self, BenchBookSchemaV11.self,
         BenchBookSchemaV12.self, BenchBookSchemaV13.self]
    }

    public static var stages: [MigrationStage] {
        [
            .lightweight(fromVersion: BenchBookSchemaV1.self, toVersion: BenchBookSchemaV2.self),
            .lightweight(fromVersion: BenchBookSchemaV2.self, toVersion: BenchBookSchemaV3.self),
            .custom(
                fromVersion: BenchBookSchemaV3.self,
                toVersion: BenchBookSchemaV4.self,
                willMigrate: moveKitDetailsToNotes,
                didMigrate: nil
            ),
            .custom(
                fromVersion: BenchBookSchemaV4.self,
                toVersion: BenchBookSchemaV5.self,
                willMigrate: nil,
                didMigrate: splitPaintStandards
            ),
            .lightweight(fromVersion: BenchBookSchemaV5.self, toVersion: BenchBookSchemaV6.self),
            .custom(
                fromVersion: BenchBookSchemaV6.self,
                toVersion: BenchBookSchemaV7.self,
                willMigrate: nil,
                didMigrate: splitAftermarketMaterials
            ),
            .lightweight(fromVersion: BenchBookSchemaV7.self, toVersion: BenchBookSchemaV8.self),
            .lightweight(fromVersion: BenchBookSchemaV8.self, toVersion: BenchBookSchemaV9.self),
            .lightweight(fromVersion: BenchBookSchemaV9.self, toVersion: BenchBookSchemaV10.self),
            .lightweight(fromVersion: BenchBookSchemaV10.self, toVersion: BenchBookSchemaV11.self),
            .lightweight(fromVersion: BenchBookSchemaV11.self, toVersion: BenchBookSchemaV12.self),
            .lightweight(fromVersion: BenchBookSchemaV12.self, toVersion: BenchBookSchemaV13.self),
        ]
    }

    /// Before the fields go, each project's manufacturer, kit number and
    /// scale are added to the end of its notes. Running it again never adds
    /// the line twice.
    private static func moveKitDetailsToNotes(_ context: ModelContext) throws {
        let operation = LoggedOperation("Upgrade to schema 4", .migration)
        var changed = 0
        for project in try context.fetch(FetchDescriptor<BenchBookSchemaV3.Project>()) {
            let notes = KitDetailsNote.notes(
                project.notes,
                adding: KitDetailsNote.line(manufacturer: project.manufacturer,
                                            number: project.kitNumber, scale: project.scale)
            )
            if notes != project.notes {
                project.notes = notes
                changed += 1
            }
        }
        try saving(context, operation, "kit details added to \(changed) projects' notes")
    }

    /// Saves, and logs the stage's outcome.
    private static func saving(_ context: ModelContext, _ operation: LoggedOperation, _ details: String) throws {
        do {
            try context.save()
            operation.finish(details)
        } catch {
            operation.fail(error)
            throw error
        }
    }

    /// The new fields start empty, then each paint's and project paint's
    /// standard text is split into a system and a code. Text that isn't
    /// recognised is kept whole as Multiple or Custom, so nothing is lost.
    /// Only rows with no system yet are changed, so running it again is safe.
    private static func splitPaintStandards(_ context: ModelContext) throws {
        let operation = LoggedOperation("Upgrade to schema 5", .migration)
        var paints = 0
        var rows = 0
        for paint in try context.fetch(FetchDescriptor<BenchBookSchemaV5.Paint>())
        where paint.standardSystemRaw.isEmpty {
            guard let standard = PaintStandardParser.parse(paint.standardCode) else {
                if !paint.standardCode.isEmpty { paint.standardCode = "" }
                continue
            }
            paint.standardSystemRaw = standard.system.rawValue
            paint.standardCode = standard.code
            paints += 1
        }
        for row in try context.fetch(FetchDescriptor<BenchBookSchemaV5.ProjectPaint>())
        where row.standardSystemRaw.isEmpty {
            guard let standard = PaintStandardParser.parse(row.standard ?? "") else {
                if row.standard != nil { row.standard = nil }
                continue
            }
            row.standardSystemRaw = standard.system.rawValue
            row.standard = standard.code.isEmpty ? nil : standard.code
            rows += 1
        }
        try saving(context, operation, "standards split for \(paints) paints and \(rows) project paints")
    }
}

extension BenchBookMigrationPlan {
    /// Old types that named a material (resin, photo-etch, 3D printed,
    /// metal) become part Other with that material. Only rows with no
    /// material yet are changed, so running it again is safe.
    fileprivate static func splitAftermarketMaterials(_ context: ModelContext) throws {
        let operation = LoggedOperation("Upgrade to schema 7", .migration)
        var changed = 0
        for item in try context.fetch(FetchDescriptor<BenchBookSchemaV7.AftermarketItem>())
        where item.materialRaw == nil {
            let split = AftermarketType.normalised(type: item.typeRaw, material: nil)
            if split.type != item.typeRaw { item.typeRaw = split.type }
            if split.material != nil {
                item.materialRaw = split.material
                changed += 1
            }
        }
        try saving(context, operation, "\(changed) aftermarket parts given a material")
    }
}

/// The line the 4.0.0 upgrade adds to a project's notes, e.g.
/// "Kit: Italeri · 1234 · 1:72".
public nonisolated enum KitDetailsNote {
    /// Nil when manufacturer, number and scale are all empty.
    public static func line(manufacturer: String, number: String?, scale: String) -> String? {
        let parts = [manufacturer, number ?? "", scale]
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
        // Not localized: it's stored, and the Windows app writes the same text.
        return parts.isEmpty ? nil : "Kit: " + parts.joined(separator: " · ")
    }

    /// `notes` with `line` on its own at the end, after a blank line, unless
    /// it's already the last line.
    public static func notes(_ notes: String?, adding line: String?) -> String? {
        guard let line else { return notes }
        let existing = (notes ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        if existing.isEmpty { return line }
        if existing.components(separatedBy: .newlines).last == line { return notes }
        return existing + "\n\n" + line
    }
}

/// The current version of each model. Update these when a new schema ships.
public typealias CurrentSchema = BenchBookSchemaV13
public typealias Project = CurrentSchema.Project
public typealias Reference = CurrentSchema.Reference
public typealias ManagedAsset = CurrentSchema.ManagedAsset
public typealias Tag = CurrentSchema.Tag
public typealias ReferenceTag = CurrentSchema.ReferenceTag
public typealias VideoMoment = CurrentSchema.VideoMoment
public typealias Paint = CurrentSchema.Paint
public typealias OwnedPaint = CurrentSchema.OwnedPaint
public typealias ProjectPaint = CurrentSchema.ProjectPaint
public typealias AftermarketItem = CurrentSchema.AftermarketItem
public typealias Markup = CurrentSchema.Markup
public typealias BuildPhoto = CurrentSchema.BuildPhoto
public typealias BuildPhotoTag = CurrentSchema.BuildPhotoTag
public typealias Kit = CurrentSchema.Kit
public typealias PaintMixPart = CurrentSchema.PaintMixPart
public typealias EntrySheet = CurrentSchema.EntrySheet
public typealias EntrySheetItem = CurrentSchema.EntrySheetItem
public typealias ChecklistItem = CurrentSchema.ChecklistItem
