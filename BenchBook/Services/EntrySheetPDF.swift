import AppKit
import BenchBookCore
import BenchBookModel
import BenchBookServices
import CoreText
import ImageIO

/// What an entry sheet prints, copied out of the store so the PDF can be
/// drawn away from the main actor.
nonisolated struct EntrySheetContent: Equatable, Sendable {
    /// A photo or reference image, with its caption and note boxes.
    struct Picture: Equatable, Sendable {
        struct Note: Equatable, Sendable {
            /// Fractions of the image, top-left origin, as stored.
            var x, y, width, height: Double
            var number: Int
            var text: String
            var shape: MarkupShape = .box
        }

        var fileURL: URL
        var caption: String
        var notes: [Note] = []
    }

    /// A kit's details as the project's Kits tab has them.
    struct KitDetails: Equatable, Sendable {
        var manufacturer: String
        var name: String
        var scale = ""
        var number = ""
    }

    var modelName: String
    var kits: [KitDetails] = []
    var entryClass: String
    var category = ""
    var entryNumber = ""
    var entrantName = ""
    var history = ""
    var mentionsInstructions = true
    var coverPhoto: Picture?
    var isBuiltOutOfBox = false
    var workDone = ""
    var buildPhotos: [Picture] = []
    var finishNotes = ""
    var references: [Picture] = []
}

extension EntrySheetContent {
    /// A snapshot of `sheet`, with file locations from `library`.
    @MainActor
    init(_ sheet: EntrySheet, library: AssetLibrary) {
        let project = sheet.project
        func picture(_ asset: ManagedAsset?, caption: String?, notes: [Markup]) -> Picture? {
            guard let asset else { return nil }
            return Picture(
                fileURL: library.ensureOriginal(for: asset),
                caption: caption?.trimmedOrNil ?? "",
                notes: notes.enumerated().map { index, note in
                    Picture.Note(x: note.x, y: note.y, width: note.width, height: note.height,
                                 number: index + 1, text: note.text.trimmingCharacters(in: .whitespacesAndNewlines),
                                 shape: note.shape)
                }
            )
        }
        self.init(modelName: sheet.displayModelName, entryClass: sheet.entryClass.displayName)
        kits = project?.sortedKits.map {
            KitDetails(manufacturer: $0.brand.trimmingCharacters(in: .whitespacesAndNewlines),
                       name: $0.name.trimmingCharacters(in: .whitespacesAndNewlines),
                       scale: $0.scale?.trimmedOrNil ?? "", number: $0.number?.trimmedOrNil ?? "")
        } ?? []
        category = sheet.category?.trimmedOrNil ?? ""
        entryNumber = sheet.entryNumber?.trimmedOrNil ?? ""
        entrantName = sheet.entrantName?.trimmedOrNil ?? ""
        history = sheet.history?.trimmedOrNil ?? ""
        mentionsInstructions = sheet.mentionsInstructions
        if sheet.showsProjectPhoto, let photo = project?.projectPhoto {
            // The cover shows the model itself; its notes are for the build pages.
            coverPhoto = picture(photo.asset, caption: nil, notes: [])
        }
        isBuiltOutOfBox = sheet.isBuiltOutOfBox
        workDone = sheet.workDoneText.trimmingCharacters(in: .whitespacesAndNewlines)
        buildPhotos = sheet.photoItems.compactMap { item in
            item.buildPhoto.flatMap { picture($0.asset, caption: item.caption, notes: $0.sortedImageNotes) }
        }
        finishNotes = sheet.finishNotes?.trimmedOrNil ?? ""
        references = sheet.referenceItems.compactMap { item in
            item.reference.flatMap { picture($0.asset, caption: item.caption, notes: $0.sortedImageNotes) }
        }
    }
}

/// Draws an entry sheet as a PDF: a cover, the work done with build photos,
/// then the colour scheme references. Black on white, for printing.
nonisolated enum EntrySheetPDF {
    static let margin: CGFloat = 48
    /// How tall a picture can be, as a share of the space inside the margins.
    static let pictureShare: CGFloat = 0.42
    static let coverPictureShare: CGFloat = 0.45

    /// The system's default paper, such as A4 in Australia, in points.
    @MainActor
    static var defaultPageSize: CGSize {
        let size = NSPrintInfo.shared.paperSize
        return size.width > 200 && size.height > 200 ? size : CGSize(width: 595, height: 842)
    }

    /// The PDF, or nil if it couldn't be drawn. Pictures whose files can't be
    /// read are left out.
    static func data(for content: EntrySheetContent, pageSize: CGSize) -> Data? {
        let pages = layout(content, pageSize: pageSize)
        let data = NSMutableData()
        var mediaBox = CGRect(origin: .zero, size: pageSize)
        let info = [kCGPDFContextTitle as String: content.modelName,
                    kCGPDFContextCreator as String: "BenchBook"] as CFDictionary
        guard let consumer = CGDataConsumer(data: data as CFMutableData),
              let context = CGContext(consumer: consumer, mediaBox: &mediaBox, info)
        else { return nil }
        for (index, page) in pages.enumerated() {
            context.beginPDFPage(nil)
            for block in page { draw(block, in: context, pageHeight: pageSize.height) }
            drawFooter(content, page: index + 1, of: pages.count, in: context, pageSize: pageSize)
            context.endPDFPage()
        }
        context.closePDF()
        return data as Data
    }

    // MARK: Layout

    /// Something placed on a page. Rects use a top-left origin.
    enum Block {
        case text(NSAttributedString, CFRange, CGRect)
        case image(CGImage, CGRect, notes: [EntrySheetContent.Picture.Note])
    }

    private enum Flow {
        case heading(String)
        case text(NSAttributedString)
        case picture(EntrySheetContent.Picture, share: CGFloat)
        case pageBreak
    }

    /// Splits the sheet into pages.
    static func layout(_ content: EntrySheetContent, pageSize: CGSize) -> [[Block]] {
        var pages: [[Block]] = [[]]
        let width = pageSize.width - margin * 2
        let bottom = pageSize.height - margin - 18 // room for the footer
        let usable = bottom - margin
        var y = margin

        func newPage() {
            pages.append([])
            y = margin
        }
        func place(_ block: Block) { pages[pages.count - 1].append(block) }

        /// Fills what's left of the page, then carries on over new pages.
        func flowText(_ text: NSAttributedString, spacingAfter: CGFloat) {
            let framesetter = CTFramesetterCreateWithAttributedString(text)
            var start = 0
            while start < text.length {
                let height = bottom - y
                let rect = CGRect(x: margin, y: y, width: width, height: height)
                let frame = CTFramesetterCreateFrame(framesetter, CFRange(location: start, length: 0),
                                                     CGPath(rect: CGRect(origin: .zero, size: rect.size), transform: nil), nil)
                let visible = CTFrameGetVisibleStringRange(frame).length
                if visible == 0 {
                    // Not even one line fits here.
                    if y == margin { return }
                    newPage()
                    continue
                }
                let range = CFRange(location: start, length: visible)
                let used = CTFramesetterSuggestFrameSizeWithConstraints(
                    framesetter, range, nil, CGSize(width: width, height: .greatestFiniteMagnitude), nil
                ).height
                place(.text(text, range, CGRect(x: margin, y: y, width: width, height: ceil(used))))
                start += visible
                y += ceil(used)
                if start < text.length { newPage() }
            }
            y += spacingAfter
        }

        func textHeight(_ text: NSAttributedString) -> CGFloat {
            ceil(CTFramesetterSuggestFrameSizeWithConstraints(
                CTFramesetterCreateWithAttributedString(text), CFRange(), nil,
                CGSize(width: width, height: .greatestFiniteMagnitude), nil
            ).height)
        }

        var flow: [Flow] = []
        // Cover.
        flow.append(.text(Style.title(content.modelName)))
        // Each kit's details, labelled as entry forms ask for them.
        for kit in content.kits {
            flow.append(.text(Style.fields([
                (String(localized: "Manufacturer"), kit.manufacturer),
                (String(localized: "Kit"), kit.name),
                (String(localized: "Scale"), kit.scale),
                (String(localized: "Kit number"), kit.number),
            ])))
        }
        flow.append(.text(Style.fields([
            (String(localized: "Class"), content.entryClass),
            (String(localized: "Category"), content.category),
            (String(localized: "Entry number"), content.entryNumber),
            (String(localized: "Entrant"), content.entrantName),
        ])))
        if let cover = content.coverPhoto { flow.append(.picture(cover, share: coverPictureShare)) }
        if !content.history.isEmpty {
            flow.append(.heading(String(localized: "About the Model")))
            flow.append(.text(Style.body(content.history)))
        }
        if content.mentionsInstructions {
            flow.append(.text(Style.note(String(localized: "The kit's instructions are enclosed."))))
        }

        // Work done.
        flow.append(.pageBreak)
        flow.append(.heading(String(localized: "Work Done")))
        if content.isBuiltOutOfBox {
            flow.append(.text(Style.body(String(localized: "Built from the kit with no changes or additions."))))
        } else if !content.workDone.isEmpty {
            flow.append(.text(Style.body(content.workDone)))
        }
        flow += content.buildPhotos.map { .picture($0, share: pictureShare) }

        // Colour scheme.
        if !content.finishNotes.isEmpty || !content.references.isEmpty {
            flow.append(.heading(String(localized: "Colour Scheme and Markings")))
            if !content.finishNotes.isEmpty { flow.append(.text(Style.body(content.finishNotes))) }
            flow += content.references.map { .picture($0, share: pictureShare) }
        }

        for (index, item) in flow.enumerated() {
            switch item {
            case .pageBreak:
                if !pages[pages.count - 1].isEmpty { newPage() }
            case .heading(let title):
                let text = Style.heading(title)
                let height = textHeight(text)
                // Keep a heading with at least a few lines of what follows it.
                let following: CGFloat = switch flow[safe: index + 1] {
                case .picture?: usable * pictureShare * 0.5
                case .text(let next)?: min(textHeight(next), 60)
                default: 0
                }
                if y > margin, y + height + following > bottom { newPage() }
                if y > margin { y += 10 }
                flowText(text, spacingAfter: 6)
            case .text(let text):
                flowText(text, spacingAfter: 10)
            case .picture(let picture, let share):
                guard let image = loadImage(picture.fileURL) else { continue }
                let imageSize = CGSize(width: image.width, height: image.height)
                let scale = min(width / imageSize.width, usable * share / imageSize.height, 1.5)
                let size = CGSize(width: floor(imageSize.width * scale), height: floor(imageSize.height * scale))
                let caption = Style.caption(picture)
                let captionHeight = caption.length > 0 ? textHeight(caption) + 4 : 0
                if y > margin, y + size.height + min(captionHeight, 60) > bottom { newPage() }
                place(.image(image, CGRect(x: margin + (width - size.width) / 2, y: y, width: size.width, height: size.height),
                             notes: picture.notes))
                y += size.height + 4
                if caption.length > 0 { flowText(caption, spacingAfter: 14) } else { y += 14 }
            }
        }
        return pages
    }

    /// The image the right way up, at most 2400 pixels on its long side.
    static func loadImage(_ url: URL) -> CGImage? {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, [kCGImageSourceShouldCache: false] as CFDictionary)
        else { return nil }
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: 2400,
        ]
        return CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary)
    }

    // MARK: Drawing

    private static func draw(_ block: Block, in context: CGContext, pageHeight: CGFloat) {
        switch block {
        case .text(let text, let range, let rect):
            let flipped = CGRect(x: rect.minX, y: pageHeight - rect.maxY, width: rect.width, height: rect.height)
            let framesetter = CTFramesetterCreateWithAttributedString(text)
            // A little extra height so the last line is never dropped by rounding.
            let path = CGPath(rect: flipped.insetBy(dx: 0, dy: -1), transform: nil)
            let frame = CTFramesetterCreateFrame(framesetter, range, path, nil)
            context.saveGState()
            context.textMatrix = .identity
            CTFrameDraw(frame, context)
            context.restoreGState()
        case .image(let image, let rect, let notes):
            let flipped = CGRect(x: rect.minX, y: pageHeight - rect.maxY, width: rect.width, height: rect.height)
            context.interpolationQuality = .high
            context.draw(image, in: flipped)
            for note in notes { drawNoteBox(note, on: flipped, in: context) }
        }
    }

    /// A numbered box or oval, as the image viewer shows it.
    private static func drawNoteBox(_ note: EntrySheetContent.Picture.Note, on image: CGRect, in context: CGContext) {
        let box = CGRect(
            x: image.minX + note.x * image.width,
            y: image.maxY - (note.y + note.height) * image.height,
            width: note.width * image.width,
            height: note.height * image.height
        )
        context.saveGState()
        func outline() {
            switch note.shape {
            case .box: context.addRect(box)
            case .oval: context.addEllipse(in: box)
            }
        }
        context.setStrokeColor(CGColor(gray: 0, alpha: 0.45))
        context.setLineWidth(3)
        outline()
        context.strokePath()
        context.setStrokeColor(NSColor.systemYellow.cgColor)
        context.setLineWidth(1.5)
        outline()
        context.strokePath()

        // At the top-left corner, or on an oval's edge there. PDF space is
        // bottom-up, so measure the anchor from the box's top.
        let diameter: CGFloat = 14
        let anchor = NoteGeometry.badgeAnchor(for: CGRect(origin: .zero, size: box.size), shape: note.shape)
        let inset = note.shape == .box ? diameter / 3 : diameter / 2
        let badge = CGRect(x: box.minX + anchor.x - inset, y: box.maxY - anchor.y - (diameter - inset),
                           width: diameter, height: diameter)
        context.setFillColor(NSColor.systemYellow.cgColor)
        context.fillEllipse(in: badge)
        let label = NSAttributedString(string: "\(note.number)", attributes: [
            .font: NSFont.systemFont(ofSize: 8, weight: .bold), .foregroundColor: NSColor.black,
        ])
        let line = CTLineCreateWithAttributedString(label)
        let bounds = CTLineGetBoundsWithOptions(line, .useOpticalBounds)
        context.textMatrix = .identity
        context.textPosition = CGPoint(x: badge.midX - bounds.width / 2 - bounds.minX,
                                       y: badge.midY - bounds.height / 2 - bounds.minY)
        CTLineDraw(line, context)
        context.restoreGState()
    }

    /// e.g. "Mosquito FB Mk.VI · A12 · 345 — Page 2 of 4", so loose pages can be matched up.
    private static func drawFooter(_ content: EntrySheetContent, page: Int, of total: Int, in context: CGContext,
                                   pageSize: CGSize) {
        let name = [content.modelName, content.category, content.entryNumber].filter { !$0.isEmpty }.joined(separator: " · ")
        let text = NSAttributedString(string: String(localized: "\(name) — Page \(page) of \(total)"),
                                      attributes: [.font: NSFont.systemFont(ofSize: 8), .foregroundColor: NSColor(white: 0.4, alpha: 1)])
        let line = CTLineCreateWithAttributedString(text)
        let width = CTLineGetTypographicBounds(line, nil, nil, nil)
        context.saveGState()
        context.textMatrix = .identity
        context.textPosition = CGPoint(x: (pageSize.width - width) / 2, y: margin / 2)
        CTLineDraw(line, context)
        context.restoreGState()
    }

    // MARK: Styles

    enum Style {
        static let ink = NSColor.black
        static let secondaryInk = NSColor(white: 0.3, alpha: 1)

        static func title(_ text: String) -> NSAttributedString {
            NSAttributedString(string: text, attributes: [.font: NSFont.systemFont(ofSize: 24, weight: .bold), .foregroundColor: ink])
        }

        static func heading(_ text: String) -> NSAttributedString {
            NSAttributedString(string: text, attributes: [.font: NSFont.systemFont(ofSize: 16, weight: .semibold), .foregroundColor: ink])
        }

        static func body(_ text: String) -> NSAttributedString {
            let paragraph = NSMutableParagraphStyle()
            paragraph.paragraphSpacing = 4
            return NSAttributedString(string: text, attributes: [
                .font: NSFont.systemFont(ofSize: 11), .foregroundColor: ink, .paragraphStyle: paragraph,
            ])
        }

        static func note(_ text: String) -> NSAttributedString {
            let font = NSFontManager.shared.convert(NSFont.systemFont(ofSize: 11), toHaveTrait: .italicFontMask)
            return NSAttributedString(string: text, attributes: [.font: font, .foregroundColor: secondaryInk])
        }

        /// "Class: Open" and so on, one per line, leaving out empty values.
        static func fields(_ fields: [(String, String)]) -> NSAttributedString {
            let result = NSMutableAttributedString()
            for (label, value) in fields where !value.isEmpty {
                if result.length > 0 { result.append(NSAttributedString(string: "\n")) }
                result.append(NSAttributedString(string: label + ": ", attributes: [
                    .font: NSFont.systemFont(ofSize: 12, weight: .semibold), .foregroundColor: ink,
                ]))
                result.append(NSAttributedString(string: value, attributes: [.font: NSFont.systemFont(ofSize: 12), .foregroundColor: ink]))
            }
            return result
        }

        /// The caption, then each note box's text by number.
        static func caption(_ picture: EntrySheetContent.Picture) -> NSAttributedString {
            let result = NSMutableAttributedString()
            if !picture.caption.isEmpty {
                result.append(NSAttributedString(string: picture.caption, attributes: [
                    .font: NSFont.systemFont(ofSize: 10.5), .foregroundColor: ink,
                ]))
            }
            for note in picture.notes where !note.text.isEmpty {
                if result.length > 0 { result.append(NSAttributedString(string: "\n")) }
                result.append(NSAttributedString(string: "\(note.number). " + note.text, attributes: [
                    .font: NSFont.systemFont(ofSize: 9.5), .foregroundColor: secondaryInk,
                ]))
            }
            return result
        }
    }
}

private extension Array {
    nonisolated subscript(safe index: Int) -> Element? {
        indices.contains(index) ? self[index] : nil
    }
}
