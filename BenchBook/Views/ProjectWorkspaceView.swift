import BenchBookCore
import BenchBookModel
import BenchBookServices
import PhotosUI
import SwiftData
import SwiftUI
import UniformTypeIdentifiers

enum WorkspaceSection: String, CaseIterable, Identifiable {
    case kits
    case references
    case paint
    case aftermarket
    case buildPhotos

    var id: Self { self }

    var title: LocalizedStringKey {
        switch self {
        case .kits: "Kits"
        case .references: "References"
        case .paint: "Paint"
        case .aftermarket: "Aftermarket"
        case .buildPhotos: "Build Photos"
        }
    }

    var keyEquivalent: KeyEquivalent {
        switch self {
        case .kits: "1"
        case .references: "2"
        case .paint: "3"
        case .aftermarket: "4"
        case .buildPhotos: "5"
        }
    }
}

struct ProjectWorkspaceView: View {
    let project: Project
    /// A Reference to scroll to and select, e.g. from search. Cleared once shown.
    @Binding var revealReferenceID: UUID?
    /// An aftermarket part to select, e.g. from search. Cleared once shown.
    @Binding var revealAftermarketID: UUID?
    /// A build photo to select, e.g. from search. Cleared once shown.
    @Binding var revealBuildPhotoID: UUID?

    @Environment(\.captureCoordinator) private var captureCoordinator
    @Environment(\.appearsActive) private var appearsActive
    @Environment(\.pasteRouter) private var pasteRouter
    @State private var pasteOwner = UUID()
    /// The section, filter and note editor; the menu bar reaches it too.
    @State private var workspace: WorkspaceModel
    @AppStorage(ChecklistPanel.isShownKey) private var showsChecklist = false
    @Environment(MainWindowModel.self) private var window: MainWindowModel?
    @State private var isDropTargeted = false
    @State private var isAddingPhotos = false
    @State private var isPickingPhotos = false
    @State private var pickedPhotos: [PhotosPickerItem] = []
    @State private var photoReport: AlertMessage?

    init(project: Project, revealReferenceID: Binding<UUID?>, revealAftermarketID: Binding<UUID?>, revealBuildPhotoID: Binding<UUID?>) {
        self.project = project
        _revealReferenceID = revealReferenceID
        _revealAftermarketID = revealAftermarketID
        _revealBuildPhotoID = revealBuildPhotoID
        _workspace = State(initialValue: WorkspaceModel(project: project))
    }

    @Environment(\.modelContext) private var modelContext
    @Environment(\.assetLibrary) private var assetLibrary
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        @Bindable var workspace = workspace
        workspaceContent
            .focusedSceneValue(workspace)
            .onChange(of: revealReferenceID, initial: true) { _, id in
                if id != nil { workspace.section = .references }
            }
            .onChange(of: revealAftermarketID, initial: true) { _, id in
                if id != nil { workspace.section = .aftermarket }
            }
            .onChange(of: revealBuildPhotoID, initial: true) { _, id in
                if id != nil { workspace.section = .buildPhotos }
            }
            .fileImporter(isPresented: $isAddingPhotos, allowedContentTypes: [.image], allowsMultipleSelection: true) { result in
                if case .success(let urls) = result {
                    addBuildPhotos(urls.map { ($0, $0.lastPathComponent) })
                }
            }
            .photosPicker(isPresented: $isPickingPhotos, selection: $pickedPhotos, matching: .images,
                          preferredItemEncoding: .current)
            .onChange(of: pickedPhotos) { _, items in
                guard !items.isEmpty else { return }
                pickedPhotos = []
                importPicked(items)
            }
            .messageAlert($photoReport)
            .sheet(item: $workspace.noteRequest) { request in
                NoteEditorView(request: request)
            }
    }

    /// A note pad with a plus; it's new in macOS 26, so earlier versions
    /// keep the pencil.
    private static var newNoteSymbol: String {
        if #available(macOS 26, *) { "text.pad.header.badge.plus" } else { "square.and.pencil" }
    }

    private func projectPhotoButton(_ photo: ProjectPhoto) -> some View {
        ProjectPhotoButton(photo: photo) {
            openWindow(id: ImageViewerWindow.id, value: photo.id)
        }
    }

    private var workspaceContent: some View {
        content
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .overlay {
                if isDropTargeted {
                    RoundedRectangle(cornerRadius: 10)
                        .strokeBorder(Color.accentColor, lineWidth: 3)
                        .padding(6)
                        .allowsHitTesting(false)
                }
            }
            .onDrop(of: CaptureDrop.types, isTargeted: $isDropTargeted) { providers in
                let providers = CaptureDrop.providers(fallback: providers)
                if workspace.section == .buildPhotos {
                    addBuildPhotos(from: providers)
                } else {
                    capture(providers)
                }
                return true
            }
            // ⌘V pastes into the project shown in the front window.
            .onChange(of: appearsActive, initial: true) { _, active in
                if active {
                    pasteRouter?.register(owner: pasteOwner) { providers in
                        if workspace.section == .buildPhotos {
                            addBuildPhotos(from: providers)
                        } else {
                            capture(providers)
                        }
                    }
                }
            }
            .onDisappear { pasteRouter?.unregister(owner: pasteOwner) }
            .navigationTitle(project.name)
            .navigationSubtitle(project.summary)
            // The checklist stays open across the tabs (#120).
            .inspector(isPresented: $showsChecklist) {
                ChecklistPanel(project: project)
                    .inspectorColumnWidth(min: 240, ideal: 280, max: 440)
            }
            .toolbar {
                if let photo = project.projectPhoto {
                    // Without its glass background, which would make the
                    // square photo look round.
                    if #available(macOS 26, *) {
                        ToolbarItem(placement: .navigation) {
                            projectPhotoButton(photo)
                        }
                        .sharedBackgroundVisibility(.hidden)
                    } else {
                        ToolbarItem(placement: .navigation) {
                            projectPhotoButton(photo)
                        }
                    }
                }
                ToolbarItem(placement: .principal) {
                    Picker("Section", selection: $workspace.section) {
                        ForEach(WorkspaceSection.allCases) { section in
                            Text(section.title).tag(section)
                        }
                    }
                    .pickerStyle(.segmented)
                    .fixedSize()
                    .help("Switch between Kits, References, Paint, Aftermarket and Build Photos")
                }
                ToolbarItemGroup(placement: .primaryAction) {
                    if workspace.section == .buildPhotos {
                        Button("Add Photos", systemImage: "photo.badge.plus") { isAddingPhotos = true }
                            .help("Add photos of this build from your files")
                        Button("Import from Photos", systemImage: "photo.stack") { isPickingPhotos = true }
                            .help("Choose photos of this build from your Photos library")
                        Button("Take Photo with iPhone", systemImage: "camera") { ContinuityCamera.showDeviceMenu() }
                            .help("Take a photo of this build with your iPhone or iPad camera")
                    } else {
                        Button("Add Files", systemImage: "plus.rectangle.on.rectangle", action: addFiles)
                            .help("Add images, PDFs or Markdown files to this project")
                        Button("New Note", systemImage: Self.newNoteSymbol, action: workspace.newNote)
                            .help("Write a note in this project's references")
                    }
                    // Only once there's a sheet; Project › Entry Sheet… starts one.
                    if project.entrySheet != nil {
                        Button("Entry Sheet", systemImage: "rosette") {
                            openWindow(id: EntrySheetWindow.id, value: project.id)
                        }
                        .help("Open this project's competition entry sheet")
                    }
                    Button("Edit Project", systemImage: "pencil") { window?.editorRequest = .edit(project) }
                        .help("Edit Project")
                    ChecklistToolbarButton(project: project, isShown: $showsChecklist)
                }
            }
    }

    @ViewBuilder
    private var content: some View {
        @Bindable var workspace = workspace
        switch workspace.section {
        case .kits:
            ProjectKitsView(project: project)
        case .references:
            ReferencesView(project: project, workspace: workspace, filter: $workspace.referenceFilter,
                           revealID: $revealReferenceID,
                           onAddFiles: addFiles, onNewNote: workspace.newNote)
        case .paint:
            ProjectPaintView(project: project)
        case .aftermarket:
            ProjectAftermarketView(project: project, revealID: $revealAftermarketID)
        case .buildPhotos:
            BuildPhotosView(project: project, revealID: $revealBuildPhotoID,
                            onAddPhotos: { isAddingPhotos = true },
                            onImportFromPhotos: { isPickingPhotos = true })
                // An iPhone or iPad photo becomes a build photo.
                .takesCameraPhotos { addBuildPhotos(from: $0) }
        }
    }

    private func addFiles() {
        workspace.referenceFilter = ReferenceFilter()
        window?.isAddingFiles = true
    }

    // MARK: Build photos

    /// Dropped or pasted images become build photos. Anything else is reported.
    private func addBuildPhotos(from providers: [NSItemProvider]) {
        let folder = FileManager.default.temporaryDirectory
            .appending(path: "BenchBook-BuildPhotos-\(UUID().uuidString)", directoryHint: .isDirectory)
        Task {
            try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            defer { try? FileManager.default.removeItem(at: folder) }
            let result = await ItemProviderReader(fileDirectory: folder, copiesFileURLs: true).read(providers)
            var files: [(URL, String?)] = []
            var skipped = result.skipped
            for item in result.items {
                switch item {
                case .file(let url, let filename, _): files.append((url, filename))
                case .link(let url, let title): skipped.append(title ?? url.absoluteString)
                case .text(let text, _, let title): skipped.append(title ?? String(text.prefix(40)))
                }
            }
            await add(files, skipped: skipped)
        }
    }

    private func addBuildPhotos(_ files: [(URL, String?)]) {
        Task { await add(files, skipped: []) }
    }

    /// Copies photos chosen in the Photos picker, as their original files.
    private func importPicked(_ items: [PhotosPickerItem]) {
        Task {
            var files: [(URL, String?)] = []
            var failed = 0
            for item in items {
                if let picked = try? await item.loadTransferable(type: PickedPhoto.self) {
                    files.append((picked.url, picked.url.lastPathComponent))
                } else {
                    failed += 1
                }
            }
            await add(files, skipped: [], unreadable: failed)
            for file in files { try? FileManager.default.removeItem(at: file.0.deletingLastPathComponent()) }
        }
    }

    private func add(_ files: [(URL, String?)], skipped: [String], unreadable: Int = 0) async {
        let service = BuildPhotoService(context: modelContext, library: assetLibrary)
        let outcomes = await service.addPhotos(files.map { (url: $0.0, filename: $0.1) }, to: project)
        var failures = skipped.map { String(localized: "“\($0)” isn't a photo.") }
        if unreadable > 0 {
            failures.append(String(localized: "\(unreadable) photos couldn't be read from Photos."))
        }
        var duplicates: [String] = []
        for outcome in outcomes {
            switch outcome {
            case .added: break
            case .duplicate(_, let filename): duplicates.append(filename)
            case .failed(_, let error): failures.append(error.localizedDescription)
            }
        }
        if !failures.isEmpty {
            photoReport = AlertMessage(
                title: failures.count == 1
                    ? String(localized: "A Photo Couldn't Be Added")
                    : String(localized: "\(failures.count) Photos Couldn't Be Added"),
                message: (failures + duplicates.map { String(localized: "“\($0)” is already in this project's build photos.") })
                    .joined(separator: "\n")
            )
        } else if !duplicates.isEmpty {
            photoReport = AlertMessage(
                title: String(localized: "Already in Build Photos"),
                message: duplicates.map { "“\($0)”" }.joined(separator: "\n")
            )
        }
    }

    /// Everything dropped or pasted becomes a Reference, so show all References.
    private func capture(_ providers: [NSItemProvider]) {
        workspace.showAllReferences()
        captureCoordinator?.capture(providers, into: project)
    }
}

/// A photo from the Photos picker, copied as its original file into a
/// temporary folder of its own.
nonisolated struct PickedPhoto: Transferable {
    let url: URL

    static var transferRepresentation: some TransferRepresentation {
        FileRepresentation(importedContentType: .image) { received in
            let folder = FileManager.default.temporaryDirectory
                .appending(path: "BenchBook-Picked-\(UUID().uuidString)", directoryHint: .isDirectory)
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            let destination = folder.appending(path: received.file.lastPathComponent, directoryHint: .notDirectory)
            try FileManager.default.copyItem(at: received.file, to: destination)
            return PickedPhoto(url: destination)
        }
    }
}

/// The project photo, small, in the window's title area. Opens it.
private struct ProjectPhotoButton: View {
    let photo: ProjectPhoto
    let action: () -> Void

    @Environment(\.thumbnailStore) private var thumbnailStore
    @State private var thumbnail: NSImage?

    var body: some View {
        Button(action: action) {
            Group {
                if let thumbnail {
                    Image(nsImage: thumbnail)
                        .resizable()
                        .scaledToFill()
                } else {
                    Image(systemName: "photo")
                        .foregroundStyle(.secondary)
                }
            }
            .frame(width: 28, height: 28)
            .clipShape(RoundedRectangle(cornerRadius: 6))
        }
        .buttonStyle(.plain)
        .help("Project photo. Click to open it.")
        .accessibilityLabel("Project photo")
        .task(id: photo.asset?.id) {
            if let thumbnailStore, let asset = photo.asset {
                thumbnail = await thumbnailStore.thumbnail(for: asset)
            }
        }
    }
}
