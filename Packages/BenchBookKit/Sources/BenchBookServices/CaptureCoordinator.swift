import BenchBookCore
import BenchBookModel
import Foundation
import OSLog
import Observation
import SwiftData

/// A YouTube playlist link pasted or dropped into a project, waiting for the
/// user to choose which of its videos to add.
public struct PlaylistRequest: Identifiable {
    public let id = UUID()
    public let playlistID: String
    /// The link as captured, to save as a webpage if the playlist can't be read.
    public let url: URL
    public let project: Project

    public init(playlistID: String, url: URL, project: Project) {
        self.playlistID = playlistID
        self.url = url
        self.project = project
    }
}

/// Runs captures from the window (drops, paste, file panel) and imports
/// envelopes the Share and Safari extensions leave in the App Group inbox.
/// Safari waits for a result, which is written to the App Group.
@Observable
public final class CaptureCoordinator {
    /// Set when a capture had duplicates or failures; cleared by the alert.
    public var report: AlertMessage?
    /// Playlist links from the window, oldest first. The first is shown.
    public var playlistRequests: [PlaylistRequest] = []
    /// Increments after each import, so views can react (e.g. select References).
    public private(set) var importCount = 0
    /// Fetches details for newly saved video links.
    @ObservationIgnored public var linkInfo: LinkInfoService?
    @ObservationIgnored public var imageSuggestions: ImageSuggestionService?

    private let context: ModelContext
    private let library: AssetLibrary
    private let inbox: CaptureInboxStore?
    private let results: CaptureResultStore?
    private var inboxWatcher: DispatchSourceFileSystemObject?
    /// The inbox import running now, if any.
    private var inboxImport: Task<Void, Never>?
    private var needsAnotherInboxPass = false

    public init(context: ModelContext, library: AssetLibrary, inbox: CaptureInboxStore?, results: CaptureResultStore? = nil) {
        self.context = context
        self.library = library
        self.inbox = inbox
        self.results = results
    }

    private var importer: ReferenceImporter {
        ReferenceImporter(context: context, library: library)
    }

    // MARK: - Window captures

    /// Imports dragged or pasted items into `project`.
    public func capture(_ providers: [NSItemProvider], into project: Project) {
        let folder = FileManager.default.temporaryDirectory
            .appending(path: "BenchBook-Capture-\(UUID().uuidString)", directoryHint: .isDirectory)
        Task {
            try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            defer { try? FileManager.default.removeItem(at: folder) }

            let reader = ItemProviderReader(fileDirectory: folder, copiesFileURLs: false)
            let result = await reader.read(providers)
            var items: [CapturedItem] = []
            for item in result.items {
                if case .link(let url, _) = item, VideoPlaylist.isPlaylistLink(url),
                   let id = VideoPlaylist.playlistID(in: url) {
                    playlistRequests.append(PlaylistRequest(playlistID: id, url: url, project: project))
                } else {
                    items.append(item)
                }
            }
            guard !items.isEmpty || !result.skipped.isEmpty else { return }
            let outcomes = await importer.importItems(items, into: project)
            finish(outcomes, skipped: result.skipped)
        }
    }

    /// Adds the chosen videos from a playlist, each as its own video link,
    /// then fetches their details as for any new link.
    public func addPlaylistVideos(_ videos: [VideoPlaylist.Video], into project: Project) async {
        let items = videos.map { CapturedItem.link(url: $0.watchURL, title: $0.title) }
        finish(await importer.importItems(items, into: project), skipped: [])
    }

    /// Saves a playlist link as a webpage, as before playlists were read.
    public func savePlaylistLink(_ request: PlaylistRequest) async {
        finish(await importer.importItems([.link(url: request.url, title: nil)], into: request.project), skipped: [])
    }

    /// Imports files chosen in the open panel into `project`.
    public func capture(fileURLs: [URL], into project: Project) {
        let items = fileURLs.map { CapturedItem.file(url: $0, originalFilename: $0.lastPathComponent, resourceURL: nil) }
        Task {
            let outcomes = await importer.importItems(items, into: project)
            finish(outcomes, skipped: [])
        }
    }

    // MARK: - Share extension inbox

    /// Starts importing waiting envelopes and watching for new ones.
    public func startInbox() {
        guard let inbox, inboxWatcher == nil else { return }
        try? FileManager.default.createDirectory(at: inbox.inboxURL, withIntermediateDirectories: true)
        inbox.removeStaleStagingFolders()
        results?.removeStale()

        let descriptor = open(inbox.inboxURL.path, O_EVTONLY)
        if descriptor >= 0 {
            let source = DispatchSource.makeFileSystemObjectSource(fileDescriptor: descriptor, eventMask: .write, queue: .main)
            source.setEventHandler { [weak self] in
                MainActor.assumeIsolated { _ = self?.processInbox() }
            }
            source.setCancelHandler { close(descriptor) }
            source.resume()
            inboxWatcher = source
        }
        processInbox()
    }

    /// Imports every complete envelope. Safe to call repeatedly: while an
    /// import is running, it makes another pass and returns that import.
    @discardableResult
    public func processInbox() -> Task<Void, Never>? {
        guard inbox != nil else { return nil }
        if let inboxImport {
            needsAnotherInboxPass = true
            return inboxImport
        }
        let task = Task {
            repeat {
                needsAnotherInboxPass = false
                await importPendingEnvelopes()
            } while needsAnotherInboxPass
            inboxImport = nil
        }
        inboxImport = task
        return task
    }

    private func importPendingEnvelopes() async {
        guard let inbox else { return }
        var outcomes: [CaptureOutcome] = []
        var addedFromSafari: [Reference] = []
        var importedAny = false

        for folder in inbox.pendingFolders() {
            guard let envelope = try? inbox.readEnvelope(in: folder),
                  envelope.version <= CaptureEnvelope.currentVersion
            else {
                // Not readable yet, or from a newer version; leave it for later.
                Logger.capture.notice("Inbox: left a capture for later (not readable yet, or from a newer version)")
                continue
            }
            let operation = LoggedOperation("Import capture", .capture)
            let envelopeOutcomes = await importEnvelope(envelope, in: folder)
            operation.finish(Self.describe(envelope, envelopeOutcomes))
            // Every item is now a durable Reference, a duplicate or a reported failure.
            try? FileManager.default.removeItem(at: folder)
            importedAny = true

            if envelope.source == .safari {
                // Safari shows the result itself, so only failures also need an
                // alert here. What it added still needs its details fetched.
                outcomes += envelopeOutcomes.filter {
                    if case .failed = $0 { true } else { false }
                }
                addedFromSafari += Self.added(envelopeOutcomes)
            } else {
                outcomes += envelopeOutcomes
            }
        }
        if importedAny {
            finish(outcomes, skipped: [], alsoAdded: addedFromSafari)
        }
    }

    /// The envelope's id and source, and what became of its items, for the log.
    private static func describe(_ envelope: CaptureEnvelope, _ outcomes: [CaptureOutcome]) -> String {
        var added = 0, duplicates = 0, moments = 0, failures: [String] = []
        for outcome in outcomes {
            switch outcome {
            case .added: added += 1
            case .duplicate: duplicates += 1
            case .moment(_, _, let isNew): if isNew { moments += 1 } else { duplicates += 1 }
            case .failed(_, let error):
                let nsError = error as NSError
                failures.append("\(nsError.domain) \(nsError.code)")
            }
        }
        let kind = envelope.amends == nil ? "\(envelope.items.count) items" : "amending \(envelope.amends?.count ?? 0) references"
        return "\(envelope.id.uuidString) from \(envelope.source?.rawValue ?? "an older version"), \(kind): \(added) added, " +
            "\(moments) moments added, \(duplicates) duplicates, \(failures.count) failed \(failures.joined(separator: ", "))"
    }

    /// Imports or amends one envelope and, for Safari, writes its result.
    private func importEnvelope(_ envelope: CaptureEnvelope, in folder: URL) async -> [CaptureOutcome] {
        let projectID = envelope.projectID
        let project = try? context.fetch(FetchDescriptor<Project>(predicate: #Predicate { $0.id == projectID })).first

        if let referenceIDs = envelope.amends {
            writeResult(amend(referenceIDs, in: project, tags: envelope.tags, note: envelope.note), for: envelope, project: project)
            return []
        }

        let items = envelope.capturedItems(in: folder)
        guard let project else {
            let outcomes: [CaptureOutcome] = items.compactMap { $0 }.map { .failed(item: $0, error: CaptureError.projectNotFound) }
            writeResult(.failure(CaptureError.projectNotFound), for: envelope, project: nil)
            return outcomes
        }
        var outcomes: [CaptureOutcome] = []
        for item in items {
            if let item {
                outcomes += await importer.importItems([item], into: project, tags: envelope.tags, note: envelope.note,
                                                       pageURL: envelope.pageURL)
            }
        }
        writeResult(.success(outcomes), for: envelope, project: project)
        return outcomes
    }

    /// Change… in Safari: moves just-saved References to `project`, then adds
    /// the tags and note to those now in it. A Reference whose file the
    /// project already has stays where it was, as a duplicate.
    private func amend(_ referenceIDs: [UUID], in project: Project?, tags: [String], note: String?) -> Result<[CaptureOutcome], Error> {
        guard let project else { return .failure(CaptureError.projectNotFound) }
        do {
            let references = try context.fetch(FetchDescriptor<Reference>(predicate: #Predicate { referenceIDs.contains($0.id) }))
            guard !references.isEmpty else { return .failure(CaptureError.referenceNotFound) }
            let transfer = try ReferenceTransfer(context: context, library: library).transfer(references, to: project, mode: .move)
            let changed = references.filter { $0.project?.id == project.id }
            let service = ReferenceService(context: context, library: library)
            for reference in changed {
                try service.setTags(reference.tags.map(\.name) + tags, on: reference)
                if let note = note?.trimmedOrNil {
                    reference.note = [reference.note?.trimmedOrNil, note].compactMap { $0 }.joined(separator: "\n\n")
                }
                reference.updatedAt = .now
            }
            context.touchEditedProjects()
            try context.save()
            importCount += 1
            let duplicates: [CaptureOutcome] = transfer.duplicates.map { reference in
                reference.sourcePageURL.map { .duplicate(existing: reference, item: .link(url: $0, title: nil)) }
                    ?? .duplicate(existing: reference, item: .text(reference.displayTitle, sourceURL: nil, title: nil))
            }
            return .success(changed.map(CaptureOutcome.added) + duplicates)
        } catch {
            context.rollbackKeepingTyping()
            LoggedOperation("Amend capture", .capture).fail(error)
            return .failure(error)
        }
    }

    private func writeResult(_ outcome: Result<[CaptureOutcome], Error>, for envelope: CaptureEnvelope, project: Project?) {
        guard envelope.source == .safari, let results else { return }
        var result = CaptureResult(envelopeID: envelope.id, status: .failed, projectName: project?.name)
        switch outcome {
        case .failure(let error):
            result.message = error.localizedDescription
        case .success(let outcomes):
            for outcome in outcomes {
                switch outcome {
                case .added(let reference):
                    result.status = .saved
                    result.referenceIDs.append(reference.id)
                    if reference.kind == .webpage, let url = reference.sourcePageURL, VideoPlaylist.isPlaylistLink(url) {
                        result.message = Self.playlistLinkMessage
                    }
                case .duplicate:
                    if result.status != .saved { result.status = .duplicate }
                case .moment(let video, let seconds, let isNew):
                    // No reference ids: Change… would move the whole video.
                    if isNew {
                        result.status = .saved
                    } else if result.status != .saved {
                        result.status = .duplicate
                    }
                    result.message = Self.momentMessage(video: video, seconds: seconds, isNew: isNew)
                case .failed(_, let error):
                    if result.referenceIDs.isEmpty, result.status == .failed {
                        result.message = error.localizedDescription
                    }
                }
            }
            if outcomes.isEmpty { result.message = CaptureError.nothingToSave.localizedDescription }
        }
        try? results.write(result)
    }

    // MARK: - Reporting

    static var playlistLinkMessage: String {
        String(localized: "Saved the playlist’s link. To add its videos, right-click it in BenchBook and choose Add Videos from Playlist.",
               bundle: #bundle, comment: "Shown in Safari after saving a link to a YouTube playlist")
    }

    /// "Added a moment at 12:34 to “Title”." or "“Title” already has a moment at 12:34."
    static func momentMessage(video: Reference, seconds: Double, isNew: Bool) -> String {
        let time = VideoLink.format(seconds: seconds)
        return isNew
            ? String(localized: "Added a moment at \(time) to “\(video.displayTitle)”.", bundle: #bundle,
                     comment: "After saving a timestamped link to a video already in the project. The time is like 12:34.")
            : String(localized: "“\(video.displayTitle)” already has a moment at \(time).", bundle: #bundle,
                     comment: "After saving a timestamped link to a video already in the project. The time is like 12:34.")
    }

    private static func added(_ outcomes: [CaptureOutcome]) -> [Reference] {
        outcomes.compactMap { outcome in
            if case .added(let reference) = outcome { reference } else { nil }
        }
    }

    /// Fetches link details and suggests descriptions for what was added,
    /// then reports. `alsoAdded` are References added without a report here,
    /// as from Safari, which shows its own.
    private func finish(_ outcomes: [CaptureOutcome], skipped: [String], alsoAdded: [Reference] = []) {
        importCount += 1
        let added = Self.added(outcomes) + alsoAdded
        linkInfo?.fetch(added)
        imageSuggestions?.suggestForNewImages(added)

        var duplicates: [String] = []
        var moments: [String] = []
        var newMoments = 0
        var failures: [String] = skipped.map { String(localized: "“\($0)” isn't a type BenchBook can save.", bundle: #bundle) }
        for outcome in outcomes {
            switch outcome {
            case .added: break
            case .duplicate(let existing, _): duplicates.append(existing.displayTitle)
            case .moment(let video, let seconds, let isNew):
                moments.append(Self.momentMessage(video: video, seconds: seconds, isNew: isNew))
                if isNew { newMoments += 1 }
            case .failed(_, let error): failures.append(error.localizedDescription)
            }
        }
        let duplicateLines = duplicates.map { String(localized: "“\($0)” is already saved to this project.", bundle: #bundle) }

        if !failures.isEmpty {
            report = AlertMessage(
                title: failures.count == 1
                    ? String(localized: "An Item Couldn't Be Added", bundle: #bundle)
                    : String(localized: "\(failures.count) Items Couldn't Be Added", bundle: #bundle),
                message: (failures + moments + duplicateLines).joined(separator: "\n")
            )
        } else if !moments.isEmpty {
            report = AlertMessage(
                title: newMoments == 0
                    ? String(localized: "Already Saved to This Project", bundle: #bundle)
                    : String(localized: "Added \(newMoments) Moments", bundle: #bundle,
                             comment: "Alert title after saving timestamped links to videos already in the project"),
                message: (moments + duplicateLines).joined(separator: "\n")
            )
        } else if !duplicates.isEmpty {
            report = AlertMessage(
                title: String(localized: "Already Saved to This Project", bundle: #bundle),
                message: duplicates.map { "“\($0)”" }.joined(separator: "\n")
            )
        }
    }
}
