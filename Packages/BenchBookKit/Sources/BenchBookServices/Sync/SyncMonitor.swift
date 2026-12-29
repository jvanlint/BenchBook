import BenchBookCore
import BenchBookModel
import CloudKit
import CoreData
import Observation
import OSLog
import SwiftData
#if canImport(AppKit)
import AppKit
#elseif canImport(UIKit)
import UIKit
#endif

/// iCloud sync for the open library (#112): the work at launch, what
/// CloudKit reports, and turning sync on and off in Settings.
///
/// While the library syncs: at launch it removes old files from the
/// Originals cache, merges duplicates and puts any file whose bytes aren't
/// in the store yet into it; when changes from another Mac have been saved,
/// it tells the library's observers and merges duplicates again. With sync
/// off, it writes back any bytes left in the store from when it synced.
/// Shared by the Mac app and the iPhone and iPad app, which always syncs.
@Observable
public final class SyncMonitor {
    public enum Status: Equatable {
        case off
        case starting
        case syncing
        case upToDate(Date)
        case notSignedIn
        case storageFull
        case failed(String)
    }

    /// Whether the open library syncs. Fixed until the next launch.
    public let isSyncing: Bool
    public private(set) var status: Status
    /// "Preparing photos and PDFs for iCloud: 120 of 840", or writing them
    /// back after sync was turned off.
    public private(set) var fileProgress: (done: Int, total: Int)?
    /// The step `fileProgress` counts.
    public private(set) var isWritingBack = false

    @ObservationIgnored private let container: ModelContainer
    @ObservationIgnored private let library: AssetLibrary
    /// Added on the main actor and read only in `deinit`.
    @ObservationIgnored private nonisolated(unsafe) var tokens: [NSObjectProtocol] = []
    @ObservationIgnored private var arrival: Task<Void, Never>?

    public init(container: ModelContainer, library: AssetLibrary, isSyncing: Bool) {
        self.container = container
        self.library = library
        self.isSyncing = isSyncing
        status = isSyncing ? .starting : .off
    }

    deinit {
        for token in tokens { NotificationCenter.default.removeObserver(token) }
    }

    /// Call once the library is open.
    public func start() {
        guard isSyncing else {
            Task { await writeBackIfNeeded() }
            return
        }
        // Syncing now, so a restore has nothing left to replace (#113).
        if let location = PersistenceController.location {
            ICloudReplace.setRestored(false, location)
        }
        // Without this, changes from other devices only arrive when
        // BenchBook next asks, not as they happen (Phase 0, #110).
        #if canImport(AppKit)
        NSApplication.shared.registerForRemoteNotifications()
        #elseif canImport(UIKit)
        UIApplication.shared.registerForRemoteNotifications()
        #endif
        let center = NotificationCenter.default
        tokens.append(center.addObserver(forName: NSPersistentCloudKitContainer.eventChangedNotification,
                                         object: nil, queue: .main) { [weak self] note in
            let event = note.userInfo?[NSPersistentCloudKitContainer.eventNotificationUserInfoKey]
                as? NSPersistentCloudKitContainer.Event
            let sendable = UncheckedSendable(event)
            MainActor.assumeIsolated { if let event = sendable.value { self?.handle(event) } }
        })
        tokens.append(center.addObserver(forName: .CKAccountChanged, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { _ = Task { await self?.checkAccount() } }
        })
        Task {
            await checkAccount()
            do {
                // Nothing is open yet, so no file the cache removes is in use.
                try OriginalsCache(container: container, library: library).trim()
            } catch {
                LoggedOperation("Trim the originals cache", .sync).fail(error)
            }
            mergeDuplicates()
            await fill()
        }
    }

    // MARK: CloudKit's reports

    private func handle(_ event: NSPersistentCloudKitContainer.Event) {
        let kind = switch event.type {
        case .setup: "setup"
        case .import: "import"
        case .export: "export"
        @unknown default: "event"
        }
        guard let end = event.endDate else {
            if status != .notSignedIn { status = .syncing }
            return
        }
        if let error = event.error {
            let code = (error as? CKError)?.code
            Logger.sync.error("iCloud \(kind, privacy: .public) failed: \((error as NSError).domain, privacy: .public) \((error as NSError).code, privacy: .public)")
            status = switch code {
            case .quotaExceeded: .storageFull
            case .notAuthenticated: .notSignedIn
            default: .failed(error.localizedDescription)
            }
            return
        }
        Logger.sync.info("iCloud \(kind, privacy: .public) finished")
        status = .upToDate(end)
        if event.type == .import { changesArrived() }
    }

    /// Changes from another Mac have been saved into the library. They come
    /// in bursts, so wait for a quiet moment, then tell every view and merge
    /// any duplicates they made.
    private func changesArrived() {
        arrival?.cancel()
        arrival = Task {
            try? await Task.sleep(for: .seconds(1))
            guard !Task.isCancelled else { return }
            NotificationCenter.default.post(name: LibrarySaveObserver.remoteChanges, object: container)
            mergeDuplicates()
        }
    }

    private func checkAccount() async {
        let account = try? await CKContainer(identifier: PersistenceController.iCloudContainerID).accountStatus()
        if account != .available {
            status = .notSignedIn
        } else if status == .notSignedIn {
            status = .syncing
        }
    }

    private func mergeDuplicates() {
        do {
            try SyncDuplicates(context: container.mainContext).mergeAll()
        } catch {
            LoggedOperation("Merge duplicates from iCloud", .sync).fail(error)
        }
    }

    // MARK: Files

    private func fill() async {
        let bytes = AssetBytes(container: container, library: library)
        guard let pending = try? bytes.assetsToFill(), !pending.isEmpty else { return }
        isWritingBack = false
        do {
            _ = try await bytes.fill { [weak self] done, total in self?.fileProgress = (done, total) }
        } catch {
            status = .failed(error.localizedDescription)
        }
        fileProgress = nil
    }

    private func writeBackIfNeeded() async {
        let bytes = AssetBytes(container: container, library: library)
        guard let pending = try? bytes.assetsToWriteBack(), !pending.isEmpty else { return }
        isWritingBack = true
        do {
            _ = try await bytes.writeBack { [weak self] done, total in self?.fileProgress = (done, total) }
        } catch {
            LoggedOperation("Write files back after sync", .sync).fail(error)
        }
        fileProgress = nil
        isWritingBack = false
    }

    // MARK: Turning sync on and off

    public enum TurnOnCheck: Equatable {
        case ready
        /// This Mac has projects and iCloud already holds a library.
        case combine
        /// This Mac's library was restored from a backup and iCloud already
        /// holds a library: iCloud's must be replaced, or it would bring back
        /// what the restore undid (#113).
        case replace
        case notSignedIn
        case failed(String)
    }

    /// Before turning sync on: is there an iCloud account, and does it
    /// already hold a library this Mac's would be combined with?
    public func checkBeforeTurningOn() async -> TurnOnCheck {
        let cloud = CKContainer(identifier: PersistenceController.iCloudContainerID)
        do {
            guard try await cloud.accountStatus() == .available else { return .notSignedIn }
            let zones = try await cloud.privateCloudDatabase.allRecordZones()
            let iCloudHasLibrary = zones.contains { $0.zoneID.zoneName == ICloudReplace.zoneName }
            guard iCloudHasLibrary else { return .ready }
            if let location = PersistenceController.location, ICloudReplace.wasRestored(location) {
                return .replace
            }
            let hasProjects = (try? container.mainContext.fetchCount(FetchDescriptor<Project>())) ?? 0 > 0
            return hasProjects ? .combine : .ready
        } catch {
            Logger.sync.error("Couldn't check iCloud: \((error as NSError).domain, privacy: .public) \((error as NSError).code, privacy: .public)")
            return .failed(error.localizedDescription)
        }
    }

    /// Deletes the library in iCloud, so this Mac's restored library takes
    /// its place once sync is on.
    public func replaceICloudLibrary() async throws {
        try await ICloudReplace.deleteICloudLibrary()
    }

    /// Before turning sync off: whether the disk has room for the files
    /// that are only in the store.
    public func hasRoomToTurnOff() -> Bool {
        (try? AssetBytes(container: container, library: library).hasRoomToWriteBack()) ?? true
    }

    /// The disk space turning sync off needs, for the message when there's
    /// no room.
    public func bytesToTurnOff() -> Int64 {
        (try? AssetBytes(container: container, library: library).bytesToWriteBack()) ?? 0
    }
}
