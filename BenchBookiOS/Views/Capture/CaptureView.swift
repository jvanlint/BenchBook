import BenchBookModel
import BenchBookServices
import BenchBookUI
import SwiftData
import SwiftUI

/// Quick capture at the bench: pick the project, then take a photo or
/// write a note.
struct CaptureView: View {
    @Query private var projects: [Project]
    @AppStorage("capture.project") private var projectIDText = ""
    @State private var isTakingPhoto = false
    @State private var isWritingNote = false

    private var active: [Project] {
        ProjectSort.lastUpdated.sorted(projects).filter { $0.status != .completed }
    }

    private var project: Project? {
        projects.first { $0.id.uuidString == projectIDText } ?? active.first
    }

    var body: some View {
        NavigationStack {
            List {
                Section("Project") {
                    if active.isEmpty {
                        Text("No projects yet.")
                            .foregroundStyle(.secondary)
                    }
                    ForEach(active) { item in
                        Button {
                            projectIDText = item.id.uuidString
                        } label: {
                            HStack {
                                ProjectCard(project: item)
                                Image(systemName: "checkmark")
                                    .opacity(item.id == project?.id ? 1 : 0)
                                    .foregroundStyle(.tint)
                            }
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            .navigationTitle("Capture")
            .safeAreaInset(edge: .bottom) {
                HStack(spacing: 12) {
                    Button {
                        isWritingNote = true
                    } label: {
                        Label("Note", systemImage: "square.and.pencil")
                            .frame(maxWidth: .infinity, minHeight: 44)
                    }
                    .buttonStyle(.bordered)
                    Button {
                        isTakingPhoto = true
                    } label: {
                        Label("Build Photo", systemImage: "camera.fill")
                            .frame(maxWidth: .infinity, minHeight: 44)
                    }
                    .buttonStyle(.borderedProminent)
                }
                .disabled(project == nil)
                .padding()
                .background(.bar)
            }
            .fullScreenCover(isPresented: $isTakingPhoto) {
                if let project { BuildPhotoCapture(project: project) }
            }
            .sheet(isPresented: $isWritingNote) {
                if let project { NoteEditorView(project: project, note: nil) }
            }
        }
    }
}
