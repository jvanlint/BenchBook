import AppKit
import BenchBookServices
import SwiftUI

/// Settings › Backup: back up the library to one file, and restore one.
struct BackupSettings: View {
    @Environment(\.libraryMaintenance) private var maintenance

    var body: some View {
        if let maintenance {
            BackupSettingsForm(model: maintenance)
        }
    }
}

private struct BackupSettingsForm: View {
    let model: LibraryMaintenanceModel

    @State private var libraryToTrash: URL?
    @AppStorage(PersistenceController.syncSettingKey) private var syncsWithICloud = false

    /// A restore would replace the library on every Mac, so it waits until
    /// sync is off (#112).
    private var syncBlocksRestore: Bool { (syncsWithICloud && PersistenceController.canSync) || PersistenceController.isSyncing }

    var body: some View {
        @Bindable var model = model
        Form {
            Section {
                LabeledContent {
                    Button("Back Up Library…") {
                        guard let destination = BackupPanels.chooseDestination() else { return }
                        Task { await model.backUp(to: destination) }
                    }
                    .disabled(model.isBusy || model.location == nil)
                } label: {
                    Text("Back up your library")
                    Text("Saves every project, reference, note, paint and original file into one file. Keep it on another drive or in cloud storage.")
                }
                if let fraction = model.backupFraction {
                    ProgressView(value: fraction) {
                        Text("Backing up…")
                    }
                }
            } header: {
                Text("Back Up")
            } footer: {
                Text(model.backupStatus ?? model.lastBackupText)
                    .foregroundStyle(.secondary)
            }

            Section("Restore") {
                LabeledContent {
                    Button("Restore from Backup…") {
                        guard let archive = BackupPanels.chooseBackup() else { return }
                        Task { await model.prepareRestore(from: archive) }
                    }
                    .disabled(model.isBusy || model.location == nil || syncBlocksRestore)
                } label: {
                    Text("Restore a backup")
                    Text("Replaces this library with the backup. BenchBook checks the backup first, then quits and reopens to finish. The library you have now is kept.")
                    if syncBlocksRestore {
                        Text("Turn off iCloud sync in the iCloud tab to restore a backup.")
                    }
                }
                if model.isCheckingBackup {
                    HStack {
                        ProgressView()
                            .controlSize(.small)
                        Text("Checking the backup…")
                            .foregroundStyle(.secondary)
                    }
                }
            }

            if !model.previousLibraries.isEmpty {
                Section {
                    ForEach(model.previousLibraries, id: \.self) { url in
                        LabeledContent(url.lastPathComponent) {
                            Button("Show in Finder") { NSWorkspace.shared.activateFileViewerSelecting([url]) }
                            Button("Move to Trash…") { libraryToTrash = url }
                        }
                    }
                } header: {
                    Text("Kept from Before a Restore")
                } footer: {
                    Text("Each is the whole library as it was before a restore. Keep it until you're sure the restore has everything.")
                        .foregroundStyle(.secondary)
                }
            }
        }
        .formStyle(.grouped)
        .onAppear { model.listPreviousLibraries() }
        .confirmationDialog(
            model.restoreTitle,
            isPresented: .presenting(model.restoreCandidate, dismiss: model.cancelRestore),
            presenting: model.restoreCandidate
        ) { _ in
            Button("Restore and Reopen") { model.confirmRestore() }
            Button("Cancel", role: .cancel) { model.cancelRestore() }
        } message: { manifest in
            Text(model.restoreMessage(for: manifest))
        }
        .confirmationDialog(
            "Move “\(libraryToTrash?.lastPathComponent ?? "")” to the Trash?",
            isPresented: $libraryToTrash.isPresent(),
            presenting: libraryToTrash
        ) { url in
            Button("Move to Trash", role: .destructive) { model.trash(url) }
        } message: { _ in
            Text("It's no longer needed once you're sure the restored library has everything.")
        }
        .errorAlert(message: $model.errorMessage)
    }
}

/// The Save and Open panels for backups.
enum BackupPanels {
    /// Asks where to save a backup; nil if the user cancels.
    static func chooseDestination() -> URL? {
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.benchBookBackup]
        panel.nameFieldStringValue = String(localized: "BenchBook Backup \(Date.now.formatted(.iso8601.year().month().day()))", comment: "Suggested file name for a backup. The argument is today's date.")
        panel.canCreateDirectories = true
        guard panel.runModal() == .OK else { return nil }
        return panel.url
    }

    /// Asks for a backup to restore; nil if the user cancels.
    static func chooseBackup() -> URL? {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.benchBookBackup]
        panel.allowsMultipleSelection = false
        guard panel.runModal() == .OK else { return nil }
        return panel.url
    }
}
