import BenchBookModel
import SwiftData
import SwiftUI

/// Root of a project's entry sheet window. The window's value is the
/// Project ID, so choosing Entry Sheet… again brings the same window forward.
struct EntrySheetWindow: View {
    static let id = "entry-sheet"

    @Binding var projectID: UUID?
    @Environment(\.modelContext) private var modelContext

    private var project: Project? {
        guard let projectID else { return nil }
        return try? modelContext.fetch(FetchDescriptor<Project>(predicate: #Predicate { $0.id == projectID })).first
    }

    var body: some View {
        if let project {
            EntrySheetView(project: project)
                .navigationTitle(String(localized: "\(project.name) — Entry Sheet"))
                .frame(minWidth: 720, minHeight: 520)
        } else {
            ContentUnavailableView(
                "Project Not Found",
                systemImage: "doc.badge.ellipsis",
                description: Text("This project may have been deleted.")
            )
            .frame(minWidth: 480, minHeight: 320)
        }
    }
}
