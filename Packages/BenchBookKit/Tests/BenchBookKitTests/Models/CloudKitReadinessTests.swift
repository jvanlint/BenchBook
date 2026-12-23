import BenchBookModel
import BenchBookServices
import CoreData
import Foundation
import SwiftData
import Testing

/// Schema 10 rules (#111): the library must stay acceptable to CloudKit,
/// which Core Data checks when a store opens with sync on. The same rules
/// are checked here on the model itself, without iCloud.
@MainActor
struct CloudKitReadinessTests {
    private var model: NSManagedObjectModel {
        get throws {
            try #require(NSManagedObjectModel.makeManagedObjectModel(for: CurrentSchema.models))
        }
    }

    @Test func everyAttributeHasADefaultOrIsOptional() throws {
        let missing = try model.entities.flatMap { entity in
            entity.attributesByName.values
                .filter { !$0.isOptional && $0.defaultValue == nil }
                .map { "\(entity.name ?? "?").\($0.name)" }
        }
        #expect(missing.sorted() == [])
    }

    @Test func everyRelationshipIsOptional() throws {
        let required = try model.entities.flatMap { entity in
            entity.relationshipsByName.values
                .filter { !$0.isOptional }
                .map { "\(entity.name ?? "?").\($0.name)" }
        }
        #expect(required.sorted() == [])
    }

    @Test func noUniqueConstraintsOrDenyRules() throws {
        for entity in try model.entities {
            #expect(entity.uniquenessConstraints.isEmpty, "\(entity.name ?? "?") has a unique constraint")
            for relationship in entity.relationshipsByName.values {
                #expect(relationship.deleteRule != .denyDeleteRule,
                        "\(entity.name ?? "?").\(relationship.name) denies deletion")
            }
        }
    }

    /// SwiftData stores a `UUID()` default as one fixed value, so the
    /// initialisers must keep setting ids themselves.
    @Test func newRecordsNeverShareAnID() throws {
        let container = try PersistenceController.makeContainer(
            configuration: ModelConfiguration(schema: PersistenceController.schema, isStoredInMemoryOnly: true))
        let context = container.mainContext
        let projects = (0..<3).map { Project(name: "Build \($0)") }
        let tags = (0..<3).map { Tag(name: "Tag \($0)", normalizedName: "tag \($0)") }
        projects.forEach(context.insert)
        tags.forEach(context.insert)
        try context.save()
        #expect(Set(projects.map(\.id)).count == 3)
        #expect(Set(tags.map(\.id)).count == 3)
    }

    /// A list that arrives from iCloud may be nil; adding to it must still work.
    @Test func addingToANilListWorks() throws {
        let container = try PersistenceController.makeContainer(
            configuration: ModelConfiguration(schema: PersistenceController.schema, isStoredInMemoryOnly: true))
        let context = container.mainContext
        let project = Project(name: "Kestrel")
        context.insert(project)
        project.storedKits = nil
        #expect(project.kits.isEmpty)
        let kit = Kit(brand: "Tamiya", name: "F-16CJ")
        context.insert(kit)
        project.kits.append(kit)
        try context.save()
        #expect(project.kits.map(\.id) == [kit.id])
        #expect(kit.project?.id == project.id)
    }
}
