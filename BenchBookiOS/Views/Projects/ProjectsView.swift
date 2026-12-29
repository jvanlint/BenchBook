import BenchBookModel
import BenchBookServices
import BenchBookUI
import SwiftData
import SwiftUI

/// Every project, as cards: favourites first, outside the status filter,
/// then the projects with the chosen status. On iPad the chosen project
/// opens beside the list.
struct ProjectsView: View {
    @Query private var projects: [Project]
    @Environment(\.modelContext) private var modelContext

    @AppStorage("projects.status") private var statusRaw = ProjectStatus.inProgress.rawValue
    @State private var searchText = ""
    @State private var selection: Project.ID?
    @State private var isAddingProject = false
    @State private var errorMessage: String?

    private var status: ProjectStatus { ProjectStatus(rawValue: statusRaw) ?? .inProgress }

    private var matching: [Project] {
        let words = searchText.split(whereSeparator: \.isWhitespace).map(String.init)
        let sorted = ProjectSort.lastUpdated.sorted(projects)
        guard !words.isEmpty else { return sorted }
        return sorted.filter { project in
            let text = [project.name, project.subject, project.summary].joined(separator: " ")
            return words.allSatisfy { text.localizedStandardContains($0) }
        }
    }

    var body: some View {
        let matching = matching
        let favourites = matching.filter(\.isFavorite)
        let listed = matching.filter { !$0.isFavorite && $0.status == status }
        NavigationSplitView {
            List(selection: $selection) {
                Section {
                    Picker("Status", selection: $statusRaw) {
                        ForEach(ProjectStatus.allCases) { status in
                            Text(status.displayName).tag(status.rawValue)
                        }
                    }
                    .pickerStyle(.segmented)
                    .listRowBackground(Color.clear)
                    .listRowInsets(EdgeInsets())
                }
                if !favourites.isEmpty {
                    Section("Favourites") {
                        ForEach(favourites) { project in
                            card(project)
                        }
                    }
                }
                Section(status.displayName) {
                    ForEach(listed) { project in
                        card(project)
                    }
                    if listed.isEmpty {
                        Text(searchText.isEmpty ? "No projects are \(status.displayName.lowercased())." : "No matching projects.")
                            .foregroundStyle(.secondary)
                    }
                }
            }
            .navigationTitle("Projects")
            .searchable(text: $searchText, prompt: "Search projects")
            .toolbar {
                ToolbarItem(placement: .primaryAction) {
                    Button("New Project", systemImage: "plus") { isAddingProject = true }
                }
            }
            .overlay {
                if projects.isEmpty {
                    LibraryFillingView()
                }
            }
        } detail: {
            if let project = projects.first(where: { $0.id == selection }) {
                NavigationStack {
                    ProjectDetailView(project: project)
                }
                .id(project.id)
            } else {
                ContentUnavailableView("Choose a Project", systemImage: "book")
            }
        }
        .sheet(isPresented: $isAddingProject) {
            NewProjectView { project in
                statusRaw = project.status.rawValue
                selection = project.id
            }
        }
        .alert("Couldn't Change the Project", isPresented: Binding($errorMessage)) {
        } message: {
            Text(errorMessage ?? "")
        }
    }

    private func card(_ project: Project) -> some View {
        ProjectCard(project: project)
            .tag(project.id)
            .swipeActions(edge: .leading) {
                Button(project.isFavorite ? "Remove from Favourites" : "Add to Favourites",
                       systemImage: project.isFavorite ? "star.slash" : "star") {
                    do {
                        try ProjectService(context: modelContext).setFavorite(!project.isFavorite, for: project)
                    } catch {
                        errorMessage = error.localizedDescription
                    }
                }
                .tint(.orange)
            }
    }
}

/// One project: its photo, name, kit and how it stands.
struct ProjectCard: View {
    let project: Project

    var body: some View {
        HStack(spacing: 12) {
            AssetThumbnailImage(asset: project.projectPhoto?.asset ?? project.sortedBuildPhotos.last?.asset) {
                ZStack {
                    Color.secondary.opacity(0.15)
                    Text(String(project.name.prefix(1)))
                        .font(.title2.weight(.semibold))
                        .foregroundStyle(.secondary)
                }
            }
            .frame(width: 56, height: 56)
            .clipShape(.rect(cornerRadius: 8))

            VStack(alignment: .leading, spacing: 2) {
                Text(project.name)
                    .font(.headline)
                    .lineLimit(1)
                if !project.summary.isEmpty {
                    Text(project.summary)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                Text("\(project.status.displayName) · updated \(project.updatedAt, format: .relative(presentation: .named))")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
            if project.isFavorite {
                Image(systemName: "star.fill")
                    .foregroundStyle(.orange)
                    .accessibilityLabel("Favourite")
            }
        }
        .padding(.vertical, 4)
    }
}

/// Shown while the library is empty: on first launch, until iCloud brings
/// the Mac's projects.
struct LibraryFillingView: View {
    @Environment(\.syncMonitor) private var sync

    var body: some View {
        ContentUnavailableView {
            Label("Waiting for Your Library", systemImage: "icloud.and.arrow.down")
        } description: {
            switch sync?.status {
            case .notSignedIn:
                Text("Sign in to iCloud in Settings to see the projects from BenchBook on your Mac.")
            case .storageFull:
                Text("Your iCloud storage is full, so your library can't be brought down.")
            case .failed(let message):
                Text(message)
            default:
                Text("Projects from BenchBook on your Mac appear here once iCloud has brought them down. Turn on iCloud sync in BenchBook's Settings on the Mac if you haven't.")
            }
        } actions: {
            ProgressView()
        }
    }
}
