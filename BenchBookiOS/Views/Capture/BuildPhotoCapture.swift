import BenchBookModel
import BenchBookServices
import BenchBookUI
import PhotosUI
import SwiftData
import SwiftUI
import UIKit

/// Takes a build photo for a project, or picks one from the photo library
/// where there's no camera, then reviews it before it's saved: a note, the
/// stage, and whether it becomes the project photo.
struct BuildPhotoCapture: View {
    let project: Project

    @Environment(\.dismiss) private var dismiss
    @State private var captured: CapturedPhoto?

    var body: some View {
        Group {
            if let captured {
                PhotoReviewView(project: project, photo: captured) { another in
                    if another {
                        self.captured = nil
                    } else {
                        dismiss()
                    }
                }
            } else if CameraView.isAvailable {
                CameraView { image in
                    if let image, let photo = CapturedPhoto(image: image) {
                        captured = photo
                    } else {
                        dismiss()
                    }
                }
                .ignoresSafeArea()
            } else {
                LibraryPhotoPicker { photo in
                    if let photo { captured = photo } else { dismiss() }
                }
            }
        }
    }
}

/// A photo waiting to be saved, written to a temporary file.
struct CapturedPhoto: Identifiable {
    let id = UUID()
    let url: URL
    let image: UIImage

    init?(image: UIImage) {
        guard let data = image.jpegData(compressionQuality: 0.9) else { return nil }
        self.init(data: data, fileExtension: "jpg", image: image)
    }

    init?(data: Data, fileExtension: String, image: UIImage? = nil) {
        guard let image = image ?? UIImage(data: data) else { return nil }
        let folder = FileManager.default.temporaryDirectory.appending(path: "Captured", directoryHint: .isDirectory)
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let url = folder.appending(path: "Photo \(Date.now.formatted(.iso8601.dateSeparator(.dash).timeSeparator(.omitted))).\(fileExtension)")
        guard (try? data.write(to: url)) != nil else { return nil }
        self.url = url
        self.image = image
    }
}

/// The system camera, for still photos.
struct CameraView: UIViewControllerRepresentable {
    static var isAvailable: Bool { UIImagePickerController.isSourceTypeAvailable(.camera) }

    var finish: (UIImage?) -> Void

    func makeUIViewController(context: Context) -> UIImagePickerController {
        let picker = UIImagePickerController()
        picker.sourceType = .camera
        picker.cameraCaptureMode = .photo
        picker.delegate = context.coordinator
        return picker
    }

    func updateUIViewController(_ picker: UIImagePickerController, context: Context) {}

    func makeCoordinator() -> Coordinator { Coordinator(finish: finish) }

    final class Coordinator: NSObject, UIImagePickerControllerDelegate, UINavigationControllerDelegate {
        let finish: (UIImage?) -> Void

        init(finish: @escaping (UIImage?) -> Void) { self.finish = finish }

        func imagePickerController(_ picker: UIImagePickerController,
                                   didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]) {
            finish(info[.originalImage] as? UIImage)
        }

        func imagePickerControllerDidCancel(_ picker: UIImagePickerController) { finish(nil) }
    }
}

/// Picks one photo from the library, keeping its original file.
struct LibraryPhotoPicker: View {
    var finish: (CapturedPhoto?) -> Void

    @State private var item: PhotosPickerItem?
    @State private var isPresented = true
    @State private var isLoading = false

    var body: some View {
        ZStack {
            Color(.systemBackground).ignoresSafeArea()
            if isLoading { ProgressView() }
        }
        .photosPicker(isPresented: $isPresented, selection: $item, matching: .images, preferredItemEncoding: .current)
        .onChange(of: isPresented) { _, presented in
            if !presented && item == nil { finish(nil) }
        }
        .onChange(of: item) { _, item in
            guard let item else { return }
            isLoading = true
            Task {
                let data = try? await item.loadTransferable(type: Data.self)
                let type = item.supportedContentTypes.first
                finish(data.flatMap { CapturedPhoto(data: $0, fileExtension: type?.preferredFilenameExtension ?? "jpg") })
            }
        }
    }
}

/// Reviews a photo before it's saved to the project, as the Mac's photo
/// details: a note, the stage and the project photo.
struct PhotoReviewView: View {
    let project: Project
    let photo: CapturedPhoto
    /// Called with true to take another.
    var done: (Bool) -> Void

    @Environment(\.modelContext) private var modelContext
    @Environment(\.assetLibrary) private var assetLibrary
    @State private var note = ""
    @State private var stage = BuildPhotoStage.wip
    @State private var isProjectPhoto = false
    @State private var isSaving = false
    @State private var errorMessage: String?

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Image(uiImage: photo.image)
                        .resizable()
                        .scaledToFit()
                        .frame(maxHeight: 320)
                        .frame(maxWidth: .infinity)
                        .listRowInsets(EdgeInsets())
                }
                Section {
                    LabeledContent("Project", value: project.name)
                    TextField("Note", text: $note, prompt: Text("What's in the photo"), axis: .vertical)
                    Picker("Stage", selection: $stage) {
                        ForEach(BuildPhotoStage.allCases) { stage in
                            Label(stage.displayName, systemImage: stage.systemImage).tag(stage)
                        }
                    }
                    Toggle("Use as Project Photo", isOn: $isProjectPhoto)
                }
                Section {
                    Button("Save & Take Another") { save(another: true) }
                        .disabled(isSaving)
                }
            }
            .navigationTitle("Build Photo")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Discard", role: .destructive) {
                        try? FileManager.default.removeItem(at: photo.url)
                        done(false)
                    }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save", systemImage: "checkmark") { save(another: false) }
                        .disabled(isSaving)
                }
            }
            .alert("Couldn't Save the Photo", isPresented: Binding($errorMessage)) {
            } message: {
                Text(errorMessage ?? "")
            }
        }
    }

    private func save(another: Bool) {
        isSaving = true
        Task {
            defer { isSaving = false }
            let service = BuildPhotoService(context: modelContext, library: assetLibrary)
            let outcomes = await service.addPhotos([(url: photo.url, filename: nil)], to: project)
            try? FileManager.default.removeItem(at: photo.url)
            do {
                switch outcomes.first {
                case .added(let saved):
                    try service.update(saved, notes: note, takenAt: saved.takenAt, stage: stage,
                                       tagsText: "")
                    if isProjectPhoto { try service.setProjectPhoto(saved, for: project) }
                    done(another)
                case .duplicate:
                    done(another)
                case .failed(_, let error):
                    throw error
                case nil:
                    done(another)
                }
            } catch {
                errorMessage = error.localizedDescription
            }
        }
    }
}
