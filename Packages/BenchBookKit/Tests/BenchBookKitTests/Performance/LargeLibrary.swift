import BenchBookCore
import BenchBookModel
import BenchBookServices
import Foundation
import SwiftData

/// A large made-up library on disk, for timing BenchBook as a library grows
/// (#83). It's built in a temporary folder by the tests only, never in the
/// app or a real library. The same seed always makes the same library.
@MainActor
final class LargeLibrary {
    /// How many of each record. `standard` is a big but plausible library.
    struct Size: Sendable {
        var projects = 50
        var referencesPerProject = 100
        var buildPhotosPerProject = 20
        var paintRowsPerProject = 25
        var aftermarketPerProject = 4
        var paints = 2_000
        var mixes = 20
        var kits = 300
        var tags = 120

        static let standard = Size()
        var references: Int { projects * referencesPerProject }
        var buildPhotos: Int { projects * buildPhotosPerProject }
    }

    let folder: TemporaryFolder
    let location: LibraryLocation
    let assets: AssetLibrary
    let container: ModelContainer
    let size: Size
    var context: ModelContext { container.mainContext }

    init(size: Size = .standard) throws {
        folder = try TemporaryFolder()
        location = LibraryLocation(
            storeURL: folder.url.appending(path: "BenchBook.store"),
            libraryURL: folder.url.appending(path: "Library", directoryHint: .isDirectory)
        )
        assets = AssetLibrary(rootURL: location.libraryURL)
        self.size = size
        container = try PersistenceController.makeContainer(
            configuration: ModelConfiguration(schema: PersistenceController.schema, url: location.storeURL)
        )
        var builder = try Builder(library: self)
        try builder.build()
    }

    /// The words titles, notes and names are made from, so searches find
    /// a realistic share of records.
    static let words = [
        "cockpit", "intake", "exhaust", "landing", "gear", "wheel", "well", "panel", "line", "weathering",
        "canopy", "ejection", "seat", "pylon", "tank", "missile", "decal", "stencil", "rivet", "hatch",
        "turret", "track", "fender", "antenna", "propeller", "spinner", "radome", "nozzle", "flap", "slat",
        "rudder", "elevator", "aileron", "fuselage", "wing", "tail", "nose", "camouflage", "faded", "chipped",
        "oil", "stain", "soot", "dust", "mud", "rust", "primer", "interior", "green", "grey",
    ]
    static let subjects = [
        "F-16C Viper", "Spitfire Mk.IX", "Bf 109 G-6", "P-51D Mustang", "Tiger I", "Sherman M4A3",
        "F-4 Phantom", "A-10 Warthog", "Zero A6M2", "Hurricane Mk.I", "T-34/85", "Panther Ausf. G",
        "Mirage III", "Harrier GR.3", "Lancaster B.III", "Corsair F4U-1", "MiG-21", "Leopard 2A4",
    ]
    static let brands = ["Tamiya", "Vallejo", "Mr. Color", "AK", "Ammo", "Humbrol", "Revell", "MRP", "Citadel", "Testors"]
    static let ranges = ["Acrylic", "Lacquer", "Air", "Model Color"]
    static let kitBrands = ["Tamiya", "Eduard", "Hasegawa", "Airfix", "Italeri", "Revell", "Kinetic", "Academy"]
    static let scales = ["1:32", "1:35", "1:48", "1:72"]
}

/// SplitMix64: small, fast and the same on every Mac.
struct SeededGenerator: RandomNumberGenerator {
    private var state: UInt64
    init(seed: UInt64) { state = seed }
    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }
}

@MainActor
private struct Builder {
    let library: LargeLibrary
    var random = SeededGenerator(seed: 83)
    let image: (data: Data, sha256: String)
    let pdf: (data: Data, sha256: String)
    var tags: [BenchBookModel.Tag] = []
    var paints: [Paint] = []
    var inserted = 0

    init(library: LargeLibrary) throws {
        self.library = library
        let originals = library.assets.url(forRelativePath: "Originals")
        try FileManager.default.createDirectory(at: originals, withIntermediateDirectories: true)
        // One small image and one small PDF, written once per asset.
        let imageFile = try Fixtures.writeJPEG(to: library.folder.file("image.jpg"))
        let pdfFile = try Fixtures.writePDF(to: library.folder.file("page.pdf"))
        image = (try Data(contentsOf: imageFile), try LibraryBackup.sha256(of: imageFile))
        pdf = (try Data(contentsOf: pdfFile), try LibraryBackup.sha256(of: pdfFile))
    }

    private var context: ModelContext { library.context }
    private var size: LargeLibrary.Size { library.size }

    mutating func build() throws {
        try makeTags()
        try makePaints()
        let projects = try makeProjects()
        try makeKits(projects)
        try context.save()
    }

    // MARK: Pieces

    private mutating func words(_ count: ClosedRange<Int>) -> String {
        (0..<Int.random(in: count, using: &random))
            .map { _ in LargeLibrary.words.randomElement(using: &random)! }
            .joined(separator: " ")
    }

    private mutating func title() -> String {
        let text = words(2...4)
        return text.prefix(1).uppercased() + text.dropFirst()
    }

    private mutating func insert(_ model: some PersistentModel) throws {
        context.insert(model)
        inserted += 1
        if inserted.isMultiple(of: 2_000) { try context.save() }
    }

    private mutating func asset(isPDF: Bool) throws -> ManagedAsset {
        let id = UUID()
        let file = isPDF ? pdf : image
        let path = AssetLibrary.originalRelativePath(assetID: id, fileExtension: isPDF ? "pdf" : "jpg")
        try file.data.write(to: library.assets.url(forRelativePath: path))
        let asset = ManagedAsset(
            id: id, originalRelativePath: path, originalFilename: isPDF ? "page.pdf" : "photo.jpg",
            mimeType: isPDF ? "application/pdf" : "image/jpeg", byteCount: Int64(file.data.count),
            sha256: file.sha256, pixelWidth: isPDF ? nil : 10, pixelHeight: isPDF ? nil : 10
        )
        try insert(asset)
        return asset
    }

    private mutating func someTags(_ count: ClosedRange<Int>) -> [BenchBookModel.Tag] {
        Array(Set((0..<Int.random(in: count, using: &random)).map { _ in tags.randomElement(using: &random)! }))
            .sorted { $0.name < $1.name }
    }

    // MARK: Records

    private mutating func makeTags() throws {
        var names = Set<String>()
        while names.count < size.tags {
            names.insert(words(1...2))
        }
        for name in names.sorted() {
            let tag = BenchBookModel.Tag(name: name, normalizedName: TagNames.normalize(name))
            try insert(tag)
            tags.append(tag)
        }
    }

    private mutating func makePaints() throws {
        let standards = PaintStandardSystem.allCases
        let types = PaintType.allCases
        for n in 0..<size.paints {
            let brand = LargeLibrary.brands[n % LargeLibrary.brands.count]
            let range = LargeLibrary.ranges[(n / LargeLibrary.brands.count) % LargeLibrary.ranges.count]
            let code = "\(brand.prefix(2).uppercased())-\(n)"
            let paint = Paint(
                brand: brand, range: range, code: code, name: title(),
                swatchHex: String(format: "#%06X", Int.random(in: 0...0xFFFFFF, using: &random)),
                identityKey: PaintIdentity.key(brand: brand, range: range, code: code)
            )
            paint.typeRaw = types[n % types.count].rawValue
            if n.isMultiple(of: 3) {
                paint.standardSystemRaw = standards[n % standards.count].rawValue
                paint.standardCode = String(30_000 + n)
            }
            try insert(paint)
            if Int.random(in: 0..<10, using: &random) < 4 { try insert(OwnedPaint(paint: paint)) }
            paints.append(paint)
        }
        for n in 0..<size.mixes {
            let name = "Mix \(n) " + title()
            let mix = Paint(brand: "Custom", code: "", name: name, identityKey: PaintIdentity.mixKey(brand: "Custom", name: name))
            mix.isMix = true
            try insert(mix)
            for position in 0..<3 {
                try insert(PaintMixPart(mix: mix, paint: paints.randomElement(using: &random)!,
                                        parts: Double(Int.random(in: 1...4, using: &random)), position: position))
            }
            paints.append(mix)
        }
    }

    private mutating func makeProjects() throws -> [Project] {
        let statuses = ProjectStatus.allCases
        let kinds: [ReferenceKind] = [.image, .image, .image, .image, .image, .image, .pdf, .webpage, .webpage, .videoLink,
                                      .textSnippet, .note]
        let types = AftermarketType.allCases
        var projects: [Project] = []
        for p in 0..<size.projects {
            let subject = LargeLibrary.subjects[p % LargeLibrary.subjects.count]
            let project = Project(name: "\(subject) \(p + 1)", subject: subject, notes: words(5...30))
            project.statusRaw = statuses[p % statuses.count].rawValue
            try insert(project)
            projects.append(project)

            for _ in 0..<size.referencesPerProject {
                try makeReference(kinds.randomElement(using: &random)!, in: project)
            }
            for _ in 0..<size.buildPhotosPerProject {
                let photo = BuildPhoto(project: project, notes: Bool.random(using: &random) ? words(3...20) : nil,
                                       takenAt: .now, stageRaw: Bool.random(using: &random) ? "wip" : "completed")
                try insert(photo)
                photo.asset = try asset(isPDF: false)
                for tag in someTags(0...2) { try insert(BuildPhotoTag(photo: photo, tag: tag)) }
            }
            for row in 0..<size.paintRowsPerProject {
                let chosen = row.isMultiple(of: 5) ? nil : paints.randomElement(using: &random)
                let selection = ProjectPaint(project: project, paint: chosen, standard: String(34_000 + row), usedFor: words(1...3))
                selection.standardSystemRaw = "fs595"
                try insert(selection)
            }
            for _ in 0..<size.aftermarketPerProject {
                try insert(AftermarketItem(
                    project: project, productName: title(), manufacturer: LargeLibrary.kitBrands.randomElement(using: &random)!,
                    typeRaw: types.randomElement(using: &random)!.rawValue,
                    statusRaw: AftermarketStatus.allCases.randomElement(using: &random)!.rawValue
                ))
            }
        }
        return projects
    }

    private mutating func makeReference(_ kind: ReferenceKind, in project: Project) throws {
        let reference = Reference(project: project, kind: kind, title: title(),
                                  note: Bool.random(using: &random) ? words(5...40) : nil)
        switch kind {
        case .image, .pdf:
            reference.asset = try asset(isPDF: kind == .pdf)
        case .webpage, .videoLink:
            reference.sourcePageURL = URL(string: "https://example.com/\(UUID().uuidString)")
        default:
            reference.text = words(20...120)
        }
        try insert(reference)
        for tag in someTags(0...3) { try insert(ReferenceTag(reference: reference, tag: tag)) }
        if kind == .image, Int.random(in: 0..<5, using: &random) == 0 {
            for _ in 0..<Int.random(in: 1...3, using: &random) {
                try insert(Markup(reference: reference, pageIndex: 0, kindRaw: "note", colorName: "yellow",
                                  x: 0.1, y: 0.1, width: 0.2, height: 0.2, text: words(3...15)))
            }
        }
    }

    private mutating func makeKits(_ projects: [Project]) throws {
        for n in 0..<size.kits {
            let kit = Kit(brand: LargeLibrary.kitBrands[n % LargeLibrary.kitBrands.count],
                          name: LargeLibrary.subjects[n % LargeLibrary.subjects.count],
                          scale: LargeLibrary.scales[n % LargeLibrary.scales.count], number: String(1_000 + n),
                          isOwned: n % 7 != 0, statusRaw: KitStatus.allCases[n % KitStatus.allCases.count].rawValue)
            kit.notes = Bool.random(using: &random) ? words(3...20) : nil
            try insert(kit)
            if n < projects.count { kit.project = projects[n] }
        }
    }
}
