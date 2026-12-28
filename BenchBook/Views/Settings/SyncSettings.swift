import AppKit
import BenchBookServices
import BenchBookUI
import SwiftUI

/// Settings › iCloud: syncing the library between Macs (#112).
struct SyncSettings: View {
    @Environment(\.syncMonitor) private var monitor

    var body: some View {
        if let monitor {
            SyncSettingsForm(monitor: monitor)
        }
    }
}

private struct SyncSettingsForm: View {
    let monitor: SyncMonitor

    @AppStorage(PersistenceController.syncSettingKey) private var syncsWithICloud = false
    @State private var isChecking = false
    @State private var isConfirmingCombine = false
    @State private var isConfirmingReplace = false
    @State private var isConfirmingTurnOff = false
    @State private var errorMessage: String?

    /// The setting differs from what the open library does.
    private var needsRelaunch: Bool { syncsWithICloud != monitor.isSyncing }

    var body: some View {
        Form {
            Section {
                LabeledContent {
                    Toggle("Sync library with iCloud", isOn: Binding(
                        get: { syncsWithICloud },
                        set: { wanted in
                            if wanted { Task { await turnOn() } } else { turnOff() }
                        }
                    ))
                    .labelsHidden()
                    .toggleStyle(.switch)
                    .disabled(isChecking || !PersistenceController.canSync)
                } label: {
                    Text("Sync library with iCloud")
                    Text("Keeps your projects, kits, paints, notes, photos and PDFs the same on every Mac signed in to your iCloud account. Photos and PDFs count against your iCloud storage. BenchBook for Windows doesn't sync; move projects to it with Export Project.")
                }
                if isChecking {
                    HStack {
                        ProgressView().controlSize(.small)
                        Text("Checking iCloud…").foregroundStyle(.secondary)
                    }
                }
                if needsRelaunch {
                    LabeledContent {
                        Button("Relaunch Now") { relaunch() }
                    } label: {
                        Text(syncsWithICloud ? "Relaunch BenchBook to start syncing." : "Relaunch BenchBook to stop syncing.")
                    }
                }
            } header: {
                Text("iCloud")
            } footer: {
                if !PersistenceController.usesDefaultLibrary {
                    if PersistenceController.canSync {
                        // Only debug runs open another library, so this is never seen in a release.
                        Text(verbatim: "This is a test library, opened with -BenchBookAllowsSync. Its iCloud setting is its own, not the real library's.")
                            .foregroundStyle(.secondary)
                    } else {
                        Text("This library can't sync. Only BenchBook's own library syncs with iCloud.")
                            .foregroundStyle(.secondary)
                    }
                }
            }

            if monitor.isSyncing || monitor.fileProgress != nil {
                Section("Status") {
                    if monitor.isSyncing {
                        LabeledContent("iCloud", value: statusText)
                    }
                    if let progress = monitor.fileProgress {
                        ProgressView(value: Double(progress.done), total: Double(max(progress.total, 1))) {
                            Text(monitor.isWritingBack
                                 ? "Copying photos and PDFs back from iCloud: \(progress.done) of \(progress.total)"
                                 : "Preparing photos and PDFs for iCloud: \(progress.done) of \(progress.total)")
                        }
                    }
                    if monitor.isSyncing {
                        Text("Changes from your other Macs may take a minute to appear.")
                            .foregroundStyle(.secondary)
                    }
                }
            }
        }
        .formStyle(.grouped)
        .alert("Combine Libraries?", isPresented: $isConfirmingCombine) {
            Button("Combine") { syncsWithICloud = true }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("iCloud already holds a BenchBook library from another Mac. Its projects will be added to this Mac's, and this Mac's to it. Paints and tags on both are merged; projects with the same name are kept as two. You may want to back up first.")
        }
        .alert("Replace the Library in iCloud?", isPresented: $isConfirmingReplace) {
            Button("Replace", role: .destructive) { Task { await replace() } }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("This Mac's library was restored from a backup. To sync it, the library in iCloud is replaced with this one, and your other Macs get this library too. Anything that's only in iCloud or on your other Macs is lost.")
        }
        .alert("Turn Off iCloud Sync?", isPresented: $isConfirmingTurnOff) {
            Button("Turn Off") { syncsWithICloud = false }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("After BenchBook relaunches, this Mac keeps its library and copies every photo and PDF back from iCloud, then stops syncing. Your other Macs and iCloud keep their copy.")
        }
        .errorAlert(message: $errorMessage)
    }

    private var statusText: String {
        switch monitor.status {
        case .off: String(localized: "Off")
        case .starting, .syncing: String(localized: "Syncing…")
        case .upToDate(let date):
            String(localized: "Last synced \(date.formatted(.relative(presentation: .named)))")
        case .notSignedIn: String(localized: "Not signed in to iCloud. Sign in in System Settings.")
        case .storageFull: String(localized: "iCloud storage is full. Changes will sync when there's room.")
        case .failed(let reason): String(localized: "Couldn't sync: \(reason)")
        }
    }

    private func turnOn() async {
        isChecking = true
        defer { isChecking = false }
        switch await monitor.checkBeforeTurningOn() {
        case .ready: syncsWithICloud = true
        case .combine: isConfirmingCombine = true
        case .replace: isConfirmingReplace = true
        case .notSignedIn:
            errorMessage = String(localized: "This Mac isn't signed in to iCloud. Sign in in System Settings, then try again.")
        case .failed(let reason):
            errorMessage = String(localized: "BenchBook couldn't reach iCloud. \(reason)")
        }
    }

    /// Deletes iCloud's library, then turns sync on: after the relaunch the
    /// restored library is uploaded in its place.
    private func replace() async {
        isChecking = true
        defer { isChecking = false }
        do {
            try await monitor.replaceICloudLibrary()
            syncsWithICloud = true
        } catch {
            errorMessage = String(localized: "BenchBook couldn't replace the library in iCloud, so sync is still off. \(error.localizedDescription)")
        }
    }

    private func turnOff() {
        // Turning off before a relaunch started syncing needs no copying.
        guard monitor.isSyncing else {
            syncsWithICloud = false
            return
        }
        guard monitor.hasRoomToTurnOff() else {
            let needed = monitor.bytesToTurnOff().formatted(.byteCount(style: .file))
            errorMessage = String(localized: "There isn't enough free space on this Mac to copy your photos and PDFs back from iCloud. Turning sync off needs \(needed). Free some space, then try again.")
            return
        }
        isConfirmingTurnOff = true
    }

    private func relaunch() {
        LibraryRestore.relaunch { error in
            errorMessage = String(localized: "BenchBook couldn't relaunch. Quit and reopen it. \(error.localizedDescription)")
        }
    }
}
