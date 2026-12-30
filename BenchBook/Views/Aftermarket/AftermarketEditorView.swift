import BenchBookCore
import BenchBookModel
import BenchBookServices
import BenchBookUI
import SwiftData
import SwiftUI
import UniformTypeIdentifiers

/// Adds or edits an aftermarket part in the catalogue (#119): a kit's
/// fields, plus type, material and what it fits. Nothing is saved until Save.
struct AftermarketEditorView: View {
    enum Request: Identifiable {
        case new
        case edit(AftermarketItem)

        var id: String {
            switch self {
            case .new: "new"
            case .edit(let item): item.id.uuidString
            }
        }
    }

    let request: Request
    /// A new part is added to this project as well as the catalogue, and
    /// starts out fitting its first kit.
    var project: Project?
    /// Called with the part once it's saved, e.g. to select it.
    var onSave: (AftermarketItem) -> Void = { _ in }

    @Environment(\.modelContext) private var modelContext
    @Environment(\.assetLibrary) private var assetLibrary
    @Environment(\.thumbnailStore) private var thumbnailStore
    @Environment(\.dismiss) private var dismiss

    @State private var draft: AftermarketDraft
    /// Set once a new item is first saved, so retrying after an error
    /// doesn't add it twice.
    @State private var savedItem: AftermarketItem?
    @State private var imageChange = PictureChange.unchanged
    @State private var preview: NSImage?
    @State private var isFetchingImage = false
    @State private var isSaving = false
    @State private var errorMessage: String?
    /// Dropped and downloaded pictures wait here until Save.
    @State private var workFolder = FileManager.default.temporaryDirectory
        .appending(path: "BenchBook-Aftermarket-\(UUID().uuidString)", directoryHint: .isDirectory)

    init(request: Request, project: Project? = nil, onSave: @escaping (AftermarketItem) -> Void = { _ in }) {
        self.request = request
        self.project = project
        self.onSave = onSave
        switch request {
        case .new:
            _draft = State(initialValue: project.map(AftermarketDraft.init(project:)) ?? AftermarketDraft())
        case .edit(let item):
            _draft = State(initialValue: AftermarketDraft(item: item))
            _savedItem = State(initialValue: item)
        }
    }

    private var service: AftermarketService {
        AftermarketService(context: modelContext, library: assetLibrary)
    }

    private var isNew: Bool {
        if case .new = request { true } else { false }
    }

    var body: some View {
        Form {
            Section {
                TextField("Brand", text: $draft.manufacturer, prompt: Text("e.g. Eduard"))
                TextField("Name", text: $draft.productName, prompt: Text("e.g. F-16C seatbelts STEEL"))
                ScaleTextField(title: "Scale", text: $draft.scale, prompt: Text("e.g. 48 or 1:48"))
                TextField("Number", text: $draft.productNumber, prompt: Text("Optional"))
            }

            Section {
                Picker("Type", selection: $draft.type) {
                    ForEach(AftermarketType.allCases) { type in
                        Text(type.displayName).tag(type)
                    }
                }
                Picker("Material", selection: $draft.material) {
                    Text("None").tag(AftermarketMaterial?.none)
                    Divider()
                    ForEach(AftermarketMaterial.allCases) { material in
                        Text(material.displayName).tag(Optional(material))
                    }
                }
                .disabled(draft.type.isDecals)
                TextField("Fits", text: $draft.fits, prompt: Text("e.g. Tamiya F-16C"))
            } footer: {
                if draft.type.isDecals {
                    Text("Decals have no material.")
                        .foregroundStyle(.secondary)
                }
            }

            Section {
                Toggle("Owned", isOn: $draft.isOwned)
                Picker("Status", selection: $draft.status) {
                    ForEach(KitStatus.allCases) { status in
                        Text(status.displayName).tag(status)
                            .help(status.longName)
                    }
                }
                .disabled(!draft.isOwned)
                LabeledContent("Rating") {
                    StarRatingControl(stars: $draft.stars)
                }
            } footer: {
                if !draft.isOwned {
                    Text("Parts you don't own yet have no status.")
                        .foregroundStyle(.secondary)
                }
            }

            Section {
                TextField("Product Page", text: $draft.productURL, prompt: Text("https://…"))
                    .textContentType(.URL)
            } footer: {
                if !draft.hasValidURL {
                    Text("Enter a web address, such as hannants.co.uk/product/…")
                        .foregroundStyle(.red)
                }
            }

            Section {
                TextField("Price Paid", text: $draft.pricePaid, prompt: Text(KitPrice.display(Decimal(string: "18.50")!)))
                Toggle("For Sale", isOn: $draft.isForSale)
                TextField("Sale Price", text: $draft.salePrice, prompt: Text("Optional"))
                    .disabled(!draft.isForSale)
            } footer: {
                if !draft.hasValidPricePaid || !draft.hasValidSalePrice {
                    Text("Enter prices as numbers, such as 18.50.")
                        .foregroundStyle(.red)
                }
            }

            Section("Picture") {
                imageWell
            }

            Section("Notes") {
                MarkdownNotesField(notes: $draft.notes,
                                   title: draft.productName.trimmedOrNil ?? String(localized: "New Part"),
                                   subtitle: "Part Notes")
            }
        }
        .formStyle(.grouped)
        .frame(width: 480)
        .navigationTitle(isNew ? "New Part" : "Edit Part")
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button("Cancel") { dismiss() }
            }
            ToolbarItem(placement: .confirmationAction) {
                Button("Save", action: save)
                    .disabled(!draft.isValid || isSaving || isFetchingImage)
            }
        }
        .task {
            if let asset = savedItem?.imageAsset {
                preview = await thumbnailStore?.thumbnail(for: asset)
            }
        }
        .onDisappear {
            try? FileManager.default.removeItem(at: workFolder)
        }
        .errorAlert("Couldn't Save Part", message: $errorMessage)
    }

    // MARK: Picture

    private var imageWell: some View {
        PictureWell(
            change: $imageChange,
            preview: $preview,
            isFetching: $isFetchingImage,
            hasStoredPicture: savedItem?.imageAsset != nil,
            pageURL: draft.parsedURL,
            workFolder: workFolder,
            accessibilityLabel: "Picture of the part",
            onLinkDropped: { url in
                // A dropped link fills in the product page if it's empty.
                guard draft.productURL.trimmedOrNil == nil else { return false }
                draft.productURL = url.absoluteString
                return true
            },
            onError: { errorMessage = $0 }
        )
    }

    // MARK: Saving

    private func save() {
        isSaving = true
        Task {
            defer { isSaving = false }
            do {
                let item: AftermarketItem
                if let savedItem {
                    try service.update(savedItem, from: draft)
                    item = savedItem
                } else {
                    item = try service.create(from: draft, in: project)
                    savedItem = item
                }
                switch imageChange {
                case .unchanged: break
                case .removed: try service.removeImage(from: item)
                case .file(let url): try await service.setImage(from: url, on: item)
                }
                imageChange = .unchanged
                onSave(item)
                dismiss()
            } catch {
                errorMessage = error.localizedDescription
            }
        }
    }
}

/// An aftermarket part's picture, or a box icon when it has none.
struct AftermarketThumbnail: View {
    let item: AftermarketItem
    var size: CGFloat = 36

    @Environment(\.thumbnailStore) private var thumbnailStore
    @State private var image: NSImage?

    var body: some View {
        ZStack {
            if let image {
                Image(nsImage: image)
                    .resizable()
                    .scaledToFill()
            } else {
                Image(systemName: "shippingbox")
                    .foregroundStyle(.secondary)
            }
        }
        .frame(width: size, height: size)
        .background(.quaternary.opacity(0.6))
        .clipShape(RoundedRectangle(cornerRadius: 5))
        .accessibilityHidden(true)
        .task(id: item.imageAsset?.id) {
            if let asset = item.imageAsset {
                image = await thumbnailStore?.thumbnail(for: asset)
            } else {
                image = nil
            }
        }
    }
}
