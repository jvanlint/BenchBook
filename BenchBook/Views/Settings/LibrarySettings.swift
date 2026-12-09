import AppKit
import SwiftUI

/// Settings › Library: where the library is, the space it uses, clean-up,
/// and deleting it.
struct LibrarySettings: View {
    @Environment(\.assetLibrary) private var assetLibrary
    @Environment(\.libraryMaintenance) private var maintenance

    var body: some View {
        if let maintenance {
            LibrarySettingsForm(model: maintenance, libraryRoot: assetLibrary.rootURL)
        }
    }
}

private struct LibrarySettingsForm: View {
    let model: LibraryMaintenanceModel
    let libraryRoot: URL

    /// What will be deleted, while the warning is shown.
    @State private var deletionWarning: String?
    @State private var isConfirmingWithoutBackup = false

    var body: some View {
        @Bindable var model = model
        Form {
            Section("Location") {
                LabeledContent("Library") {
                    Text(libraryFolderPath)
                        .textSelection(.enabled)
                        .lineLimit(2)
                        .truncationMode(.middle)
                        .multilineTextAlignment(.trailing)
                }
                HStack {
                    Spacer()
                    Button("Show in Finder") {
                        NSWorkspace.shared.activateFileViewerSelecting([libraryRoot])
                    }
                }
            }

            Section("Space Used") {
                if let usage = model.usage {
                    sizeRow("Saved files", usage.originals)
                    sizeRow("Thumbnails", usage.thumbnails)
                    sizeRow("Posters and previews", usage.posters)
                    sizeRow("Total", usage.total)
                        .fontWeight(.semibold)
                } else {
                    ProgressView()
                        .controlSize(.small)
                        .frame(maxWidth: .infinity)
                }
            }

            Section {
                LabeledContent {
                    Button("Clean Up Now") { Task { await model.cleanUp() } }
                } label: {
                    Text("Remove unused files")
                    Text("Deletes saved files and previews that nothing uses any more, such as leftovers from an interrupted import. BenchBook also does this at launch.")
                }
                LabeledContent {
                    Button("Clear Thumbnails") { Task { await model.clearThumbnails() } }
                } label: {
                    Text("Clear thumbnails")
                    Text("Deletes the gallery's thumbnails. Each is made again from its file when it's next shown.")
                }
            } header: {
                Text("Maintenance")
            } footer: {
                if let status = model.maintenanceStatus {
                    Text(status)
                        .foregroundStyle(.secondary)
                }
            }

            Section("Delete Library") {
                LabeledContent {
                    Button("Delete Library…", role: .destructive) {
                        deletionWarning = model.deletionSummary
                    }
                    .disabled(model.location == nil || model.deletionStep != nil)
                } label: {
                    Text("Delete this library")
                    Text("Removes every project, kit, paint, tag and saved file, then reopens BenchBook with a new, empty library. You can back it up first.")
                }
                if let step = model.deletionStep {
                    if let fraction = model.backupFraction {
                        ProgressView(value: fraction) { Text(step) }
                    } else {
                        HStack {
                            ProgressView()
                                .controlSize(.small)
                            Text(step)
                                .foregroundStyle(.secondary)
                        }
                    }
                }
            }
        }
        .formStyle(.grouped)
        .task { await model.measure() }
        .confirmationDialog(
            "Delete Your Library?",
            isPresented: Binding(get: { deletionWarning != nil }, set: { if !$0 { deletionWarning = nil } }),
            presenting: deletionWarning
        ) { _ in
            Button("Back Up and Delete…") {
                guard let destination = BackupPanels.chooseDestination() else { return }
                Task { await model.backUpAndDelete(to: destination) }
            }
            .keyboardShortcut(.defaultAction)
            Button("Delete Without Backup", role: .destructive) { isConfirmingWithoutBackup = true }
            Button("Cancel", role: .cancel) {}
        } message: { summary in
            Text(summary)
        }
        .alert("Delete Without a Backup?", isPresented: $isConfirmingWithoutBackup) {
            Button("Delete Library", role: .destructive) { model.deleteAndReopen() }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text(model.withoutBackupMessage)
        }
        .maintenanceErrorAlert($model.errorMessage)
    }

    /// The folder holding the store and the file library, without a trailing slash.
    private var libraryFolderPath: String {
        let path = libraryRoot.deletingLastPathComponent().path(percentEncoded: false)
        return path.hasSuffix("/") ? String(path.dropLast()) : path
    }

    private func sizeRow(_ title: LocalizedStringKey, _ bytes: Int64) -> some View {
        LabeledContent(title) {
            Text(bytes, format: .byteCount(style: .file))
                .monospacedDigit()
        }
    }
}

extension View {
    /// "Something Went Wrong", while `message` is set.
    func maintenanceErrorAlert(_ message: Binding<String?>) -> some View {
        alert(
            "Something Went Wrong",
            isPresented: Binding(get: { message.wrappedValue != nil }, set: { if !$0 { message.wrappedValue = nil } })
        ) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(message.wrappedValue ?? "")
        }
    }
}
