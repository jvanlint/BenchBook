import BenchBookCore
import BenchBookModel
import BenchBookServices
import SwiftData
import SwiftUI

/// A video's moments in its details: each opens the video at that time, and
/// can be added, edited and deleted. Changes save straight away, apart from
/// the details sheet's own Save.
struct VideoMomentsSection: View {
    let reference: Reference
    let source: URL

    @Environment(\.modelContext) private var modelContext
    @Environment(\.openURL) private var openURL
    @State private var editing: MomentEditorView.Request?
    @State private var pendingDeletion: VideoMoment?
    @State private var errorMessage: String?

    var body: some View {
        Section {
            let chapters = VideoMomentService.newChapters(for: reference).count
            if chapters > 0 {
                HStack(alignment: .firstTextBaseline) {
                    Text("The description lists \(chapters) chapters that aren't moments yet.",
                         comment: "Above a button that adds them as the video's moments")
                        .foregroundStyle(.secondary)
                    Spacer()
                    Button("Add as Moments", action: addChapters)
                        .controlSize(.small)
                        .help("Add a moment, with its title, for each chapter in the description")
                }
            } else if reference.videoMoments.isEmpty {
                Text("Add a moment for each part of the video you'll want again, such as where the cockpit is painted.")
                    .foregroundStyle(.secondary)
            }
            ForEach(reference.sortedVideoMoments) { moment in
                row(moment)
            }
        } header: {
            HStack {
                Text("Moments")
                Spacer()
                Button("Add Moment…") { editing = .new(reference) }
                    .controlSize(.small)
                    .help("Add a moment at a time in the video")
            }
        }
        .sheet(item: $editing) { request in
            MomentEditorView(request: request)
        }
        .confirmationDialog(
            "Delete the moment at \(pendingDeletion.map { VideoLink.format(seconds: $0.offsetSeconds) } ?? "")?",
            isPresented: Binding(get: { pendingDeletion != nil }, set: { if !$0 { pendingDeletion = nil } })
        ) {
            Button("Delete", role: .destructive) {
                if let pendingDeletion { delete(pendingDeletion) }
            }
        } message: {
            Text("Its title and note are deleted too. This can't be undone.")
        }
        .errorAlert(message: $errorMessage)
    }

    private func row(_ moment: VideoMoment) -> some View {
        let time = VideoLink.format(seconds: moment.offsetSeconds)
        return HStack(alignment: .firstTextBaseline, spacing: 12) {
            Button(time) { openURL(VideoLink.playbackURL(for: source, at: moment.offsetSeconds)) }
                .buttonStyle(.link)
                .monospacedDigit()
                .help("Open the video at \(time)")
            VStack(alignment: .leading, spacing: 2) {
                if let title = moment.title {
                    Text(title)
                }
                if let note = moment.note {
                    Text(note)
                        .foregroundStyle(.secondary)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            Menu {
                actions(for: moment)
            } label: {
                Label("Moment Actions", systemImage: "ellipsis.circle")
                    .labelStyle(.iconOnly)
            }
            .menuStyle(.borderlessButton)
            .menuIndicator(.hidden)
            .fixedSize()
            .help("Edit or delete this moment")
        }
        .contextMenu { actions(for: moment) }
        .accessibilityElement(children: .combine)
        .accessibilityActions { actions(for: moment) }
    }

    @ViewBuilder
    private func actions(for moment: VideoMoment) -> some View {
        Button("Edit Moment…") { editing = .edit(moment) }
        Button("Delete Moment…", role: .destructive) { pendingDeletion = moment }
    }

    private func addChapters() {
        do {
            try VideoMomentService(context: modelContext).addChapters(to: reference)
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func delete(_ moment: VideoMoment) {
        do {
            try VideoMomentService(context: modelContext).delete(moment)
        } catch {
            errorMessage = error.localizedDescription
        }
        pendingDeletion = nil
    }
}

/// Adds a moment to a video, or edits one. Nothing is saved until Save.
struct MomentEditorView: View {
    enum Request: Identifiable {
        case new(Reference)
        case edit(VideoMoment)

        var id: String {
            switch self {
            case .new(let video): "new-\(video.id)"
            case .edit(let moment): moment.id.uuidString
            }
        }
    }

    let request: Request

    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss
    @State private var time: String
    @State private var title: String
    @State private var note: String
    @State private var errorMessage: String?

    init(request: Request) {
        self.request = request
        if case .edit(let moment) = request {
            _time = State(initialValue: VideoLink.format(seconds: moment.offsetSeconds))
            _title = State(initialValue: moment.title ?? "")
            _note = State(initialValue: moment.note ?? "")
        } else {
            _time = State(initialValue: "")
            _title = State(initialValue: "")
            _note = State(initialValue: "")
        }
    }

    private var isNew: Bool {
        if case .new = request { true } else { false }
    }

    var body: some View {
        Form {
            Section {
                TextField("Time", text: $time, prompt: Text(verbatim: "1:23"))
                TextField("Title", text: $title, prompt: Text("Optional"))
            } header: {
                Text(isNew ? "New Moment" : "Edit Moment")
                    .font(.headline)
            } footer: {
                if let errorMessage {
                    Text(errorMessage)
                        .foregroundStyle(.red)
                } else {
                    Text("Minutes and seconds, such as 12:34, or hours too, such as 1:02:03.")
                        .foregroundStyle(.secondary)
                }
            }
            Section("Note") {
                TextField("Note", text: $note, prompt: Text("Optional"), axis: .vertical)
                    .labelsHidden()
                    .lineLimit(3...6)
            }
        }
        .formStyle(.grouped)
        .frame(minWidth: 380, idealWidth: 420)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button("Cancel") { dismiss() }
            }
            ToolbarItem(placement: .confirmationAction) {
                Button(isNew ? "Add" : "Save", action: save)
                    .disabled(time.trimmedOrNil == nil)
            }
        }
    }

    private func save() {
        let service = VideoMomentService(context: modelContext)
        do {
            switch request {
            case .new(let video): try service.add(to: video, time: time, title: title, note: note)
            case .edit(let moment): try service.update(moment, time: time, title: title, note: note)
            }
            dismiss()
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}
