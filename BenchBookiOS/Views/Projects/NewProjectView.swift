import BenchBookModel
import BenchBookServices
import SwiftData
import SwiftUI

/// A new project: its name, what it shows and where it stands.
struct NewProjectView: View {
    var onCreate: (Project) -> Void

    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss
    @State private var draft = ProjectDraft()
    @State private var errorMessage: String?

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Name", text: $draft.name, prompt: Text("Mosquito FB Mk.VI"))
                    TextField("Subject", text: $draft.subject, prompt: Text("What the model shows"))
                }
                Section {
                    Picker("Status", selection: $draft.status) {
                        ForEach(ProjectStatus.allCases) { status in
                            Text(status.displayName).tag(status)
                        }
                    }
                }
            }
            .navigationTitle("New Project")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel", role: .cancel) { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Create", systemImage: "checkmark") { create() }
                        .disabled(!draft.hasValidName)
                }
            }
            .alert("Couldn't Create the Project", isPresented: Binding($errorMessage)) {
            } message: {
                Text(errorMessage ?? "")
            }
        }
    }

    private func create() {
        do {
            let project = try ProjectService(context: modelContext).createProject(from: draft)
            onCreate(project)
            dismiss()
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}
