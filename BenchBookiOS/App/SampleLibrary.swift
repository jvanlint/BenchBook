#if DEBUG
import BenchBookModel
import BenchBookServices
import SwiftData
import UIKit

/// Fills an empty test library with a few projects, for trying the app in
/// the simulator without iCloud. Debug runs only, and only with a test
/// library: `-BenchBookStoreName <name> -BenchBookSampleLibrary YES`.
enum SampleLibrary {
    static var isRequested: Bool {
        !PersistenceController.usesDefaultLibrary && UserDefaults.standard.bool(forKey: "BenchBookSampleLibrary")
    }

    static func fillIfEmpty(_ container: ModelContainer, library: AssetLibrary) async throws {
        let context = container.mainContext
        guard try context.fetchCount(FetchDescriptor<Project>()) == 0 else { return }
        let projects = ProjectService(context: context)
        let kits = KitService(context: context, library: library)
        let paints = PaintService(context: context)
        let checklist = ChecklistService(context: context)
        let notes = ReferenceService(context: context, library: library)
        let parts = AftermarketService(context: context, library: library)
        let photos = BuildPhotoService(context: context, library: library)

        let samples: [(name: String, subject: String, status: ProjectStatus, kit: (String, String, String), hue: CGFloat)] = [
            ("Mosquito FB Mk.VI", "No. 487 Sqn RNZAF, 1944", .inProgress, ("Tamiya", "Mosquito FB Mk.VI", "1/48"), 0.08),
            ("Tiger I Early", "s.Pz.Abt. 503, Kursk", .inProgress, ("Rye Field Model", "Tiger I Early Production", "1/35"), 0.12),
            ("F-14A Tomcat", "VF-84 Jolly Rogers", .researching, ("Academy", "F-14A Tomcat", "1/72"), 0.58),
            ("Spitfire Mk.IX", "No. 485 (NZ) Sqn", .completed, ("Eduard", "Spitfire LF Mk.IXc", "1/48"), 0.3),
        ]
        var paintRows: [Paint] = []
        for (code, name, hex, owned) in [("XF-81", "Dark Green 2 (RAF)", "#4A5A3C", true),
                                         ("XF-82", "Ocean Grey 2 (RAF)", "#6E7378", false),
                                         ("XF-83", "Medium Sea Grey 2", "#8C9196", true),
                                         ("X-18", "Semi Gloss Black", "#1E1E1E", true),
                                         ("XF-60", "Dark Yellow", "#B49A5A", false)] {
            var draft = PaintDraft()
            draft.brand = "Tamiya"
            draft.range = code.hasPrefix("XF") ? "Acrylic Mini (XF)" : "Acrylic Mini (X)"
            draft.code = code
            draft.name = name
            draft.swatchHex = hex
            draft.isOwned = owned
            paintRows.append(try paints.createPaint(from: draft))
        }

        for (index, sample) in samples.enumerated() {
            var draft = ProjectDraft()
            draft.name = sample.name
            draft.subject = sample.subject
            draft.status = sample.status
            let project = try projects.createProject(from: draft)
            if index == 0 { try projects.setFavorite(true, for: project) }

            var kit = KitDraft()
            kit.brand = sample.kit.0
            kit.name = sample.kit.1
            kit.scale = sample.kit.2
            kit.isOwned = index != 2
            kit.status = sample.status == .completed ? .built : (sample.status == .inProgress ? .wip : .bnib)
            kit.stars = 4
            _ = try kits.create(from: kit, in: project)

            if index < 2 {
                _ = try paints.add(Array(paintRows.prefix(index == 0 ? 4 : 2) + [paintRows[4]]), to: project)
                for text in ["Wash and dry fit the fuselage", "Cockpit painted", "Seal the canopy", "Decals"] {
                    if let item = try checklist.add(text, to: project), text == "Cockpit painted" {
                        try checklist.setDone(true, on: item)
                    }
                }
                _ = try notes.createNote(in: project, title: "Colour notes",
                                         text: "Upper surfaces Dark Green and Ocean Grey; undersides Medium Sea Grey.",
                                         tagsText: "colours")
                var part = AftermarketDraft()
                part.productName = "\(sample.kit.1) Seatbelts"
                part.manufacturer = "Eduard"
                part.productNumber = "FE1234"
                part.type = .seats
                part.scale = sample.kit.2
                part.isOwned = index == 0
                _ = try parts.create(from: part, in: project)

                let files = (0..<5).compactMap { step in
                    sampleImage(hue: sample.hue + CGFloat(step) * 0.03, label: "\(sample.name) · \(step + 1)")
                }
                _ = await photos.addPhotos(files.map { (url: $0, filename: nil) }, to: project)
            }
        }
    }

    /// A plain picture with a caption, saved as a temporary JPEG.
    private static func sampleImage(hue: CGFloat, label: String) -> URL? {
        let size = CGSize(width: 1200, height: 900)
        let image = UIGraphicsImageRenderer(size: size).image { context in
            let colors = [UIColor(hue: hue, saturation: 0.35, brightness: 0.75, alpha: 1).cgColor,
                          UIColor(hue: hue, saturation: 0.5, brightness: 0.35, alpha: 1).cgColor]
            if let gradient = CGGradient(colorsSpace: nil, colors: colors as CFArray, locations: [0, 1]) {
                context.cgContext.drawLinearGradient(gradient, start: .zero, end: CGPoint(x: size.width, y: size.height),
                                                     options: [])
            }
            (label as NSString).draw(at: CGPoint(x: 48, y: size.height - 110), withAttributes: [
                .font: UIFont.systemFont(ofSize: 56, weight: .semibold), .foregroundColor: UIColor.white,
            ])
        }
        let url = FileManager.default.temporaryDirectory.appending(path: "\(UUID().uuidString).jpg")
        guard let data = image.jpegData(compressionQuality: 0.85), (try? data.write(to: url)) != nil else { return nil }
        return url
    }
}
#endif
