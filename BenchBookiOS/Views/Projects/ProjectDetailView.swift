import BenchBookCore
import BenchBookModel
import BenchBookServices
import BenchBookUI
import PhotosUI
import SwiftData
import SwiftUI

/// One project: its photo, the bench actions, recent build photos, and a
/// row for each part of the project, as the Mac's tabs.
struct ProjectDetailView: View {
    let project: Project

    @Environment(\.modelContext) private var modelContext
    @Environment(\.libraryChanges) private var changes
    @State private var isAddingNote = false
    @State private var isTakingPhoto = false
    @State private var errorMessage: String?

    var body: some View {
        _ = changes?.generation
        let photos = project.sortedBuildPhotos
        return List {
            Section {
                header
                    .listRowInsets(EdgeInsets())
                actions
                    .listRowBackground(Color.clear)
                    .listRowInsets(EdgeInsets(top: 8, leading: 0, bottom: 8, trailing: 0))
            }
            if !photos.isEmpty {
                Section {
                    ScrollView(.horizontal) {
                        LazyHStack(spacing: 8) {
                            ForEach(photos.suffix(12).reversed()) { photo in
                                NavigationLink(value: ImageRoute.buildPhoto(photo.id)) {
                                    AssetThumbnailImage(asset: photo.asset)
                                        .frame(width: 88, height: 88)
                                        .clipShape(.rect(cornerRadius: 8))
                                }
                            }
                        }
                    }
                    .scrollIndicators(.hidden)
                } header: {
                    HStack {
                        Text("Recent Photos")
                        Spacer()
                        NavigationLink("See All") { BuildLogView(project: project) }
                            .font(.subheadline)
                            .textCase(nil)
                    }
                }
            }
            Section {
                row("Build Log", "camera.fill", .blue, detail: "\(photos.count)") { BuildLogView(project: project) }
                row("Checklist", "checkmark", .indigo, detail: checklistDetail) { ChecklistView(project: project) }
                row("Kits", "shippingbox.fill", .gray, detail: "\(project.kits.count)") { ProjectKitsView(project: project) }
                row("Paints", "paintpalette.fill", .orange, detail: paintsDetail) { ProjectPaintsView(project: project) }
                row("Aftermarket", "bolt.fill", .purple, detail: aftermarketDetail) { ProjectAftermarketView(project: project) }
                row("References", "photo.on.rectangle", .green, detail: "\(project.references.count)") {
                    ReferencesView(project: project)
                }
            }
            if let notes = project.notes?.trimmedOrNil {
                Section("Notes") {
                    MarkdownNotesView(notes)
                        .padding(.vertical, 4)
                }
            }
        }
        .navigationTitle(project.name)
        .navigationBarTitleDisplayMode(.inline)
        .navigationDestination(for: ImageRoute.self) { route in
            ImageRouteView(route: route)
        }
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Menu("More", systemImage: "ellipsis") {
                    Picker("Status", selection: Binding(get: { project.status }, set: setStatus)) {
                        ForEach(ProjectStatus.allCases) { status in
                            Text(status.displayName).tag(status)
                        }
                    }
                    Button(project.isFavorite ? "Remove from Favourites" : "Add to Favourites",
                           systemImage: project.isFavorite ? "star.slash" : "star") {
                        perform { try ProjectService(context: modelContext).setFavorite(!project.isFavorite, for: project) }
                    }
                }
            }
        }
        .sheet(isPresented: $isAddingNote) {
            NoteEditorView(project: project, note: nil)
        }
        .fullScreenCover(isPresented: $isTakingPhoto) {
            BuildPhotoCapture(project: project)
        }
        .alert("Couldn't Change the Project", isPresented: Binding($errorMessage)) {
        } message: {
            Text(errorMessage ?? "")
        }
    }

    private var header: some View {
        ZStack(alignment: .bottomLeading) {
            AssetThumbnailImage(asset: project.projectPhoto?.asset ?? project.sortedBuildPhotos.last?.asset) {
                LinearGradient(colors: [.gray.opacity(0.5), .gray.opacity(0.2)], startPoint: .top, endPoint: .bottom)
            }
            .frame(height: 220)
            .frame(maxWidth: .infinity)
            .clipped()
            LinearGradient(colors: [.clear, .black.opacity(0.6)], startPoint: .center, endPoint: .bottom)
            VStack(alignment: .leading, spacing: 2) {
                Text(project.name)
                    .font(.title.bold())
                Text([project.summary, project.status.displayName].filter { !$0.isEmpty }.joined(separator: " · "))
                    .font(.subheadline)
            }
            .foregroundStyle(.white)
            .padding()
        }
        .frame(height: 220)
    }

    private var actions: some View {
        HStack(spacing: 8) {
            actionButton("Add Photo", "camera.fill", prominent: true) { isTakingPhoto = true }
            actionButton("Add Note", "square.and.pencil") { isAddingNote = true }
            NavigationLink {
                ChecklistView(project: project)
            } label: {
                actionLabel("Checklist", "checklist")
            }
            .buttonStyle(.bordered)
        }
    }

    private func actionButton(_ title: LocalizedStringKey, _ image: String, prominent: Bool = false,
                              action: @escaping () -> Void) -> some View {
        Button(action: action) {
            actionLabel(title, image)
        }
        .buttonStyle(prominent ? AnyPrimitiveButtonStyle(.borderedProminent) : AnyPrimitiveButtonStyle(.bordered))
    }

    private func actionLabel(_ title: LocalizedStringKey, _ image: String) -> some View {
        VStack(spacing: 4) {
            Image(systemName: image)
                .font(.title3)
            Text(title)
                .font(.caption)
        }
        .frame(maxWidth: .infinity, minHeight: 48)
    }

    private func row<Destination: View>(_ title: LocalizedStringKey, _ image: String, _ color: Color, detail: String,
                                        @ViewBuilder destination: @escaping () -> Destination) -> some View {
        NavigationLink {
            destination()
        } label: {
            LabeledContent {
                Text(detail)
            } label: {
                Label {
                    Text(title)
                } icon: {
                    Image(systemName: image)
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(.white)
                        .frame(width: 28, height: 28)
                        .background(color, in: .rect(cornerRadius: 7))
                }
            }
        }
    }

    private var checklistDetail: String {
        let open = project.openChecklistCount
        return open == 0 ? "" : String(localized: "\(open) to do")
    }

    private var paintsDetail: String {
        let rows = project.paintRequirements
        let toBuy = Set(rows.compactMap(\.selectedPaint).filter { !$0.isOwned && !$0.isMix }.map(\.id)).count
        return toBuy == 0 ? "\(rows.count)" : String(localized: "\(rows.count) · \(toBuy) to buy")
    }

    private var aftermarketDetail: String {
        let parts = project.aftermarketItems
        let needed = parts.filter { !$0.isOwned && $0.isNeeded }.count
        return needed == 0 ? "\(parts.count)" : String(localized: "\(parts.count) · \(needed) needed")
    }

    private func setStatus(_ status: ProjectStatus) {
        perform { try ProjectService(context: modelContext).setStatus(status, for: project) }
    }

    private func perform(_ work: () throws -> Void) {
        do {
            try work()
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}

/// A button style chosen at run time.
struct AnyPrimitiveButtonStyle: PrimitiveButtonStyle {
    private let make: (Configuration) -> AnyView

    init(_ style: some PrimitiveButtonStyle) {
        make = { AnyView(style.makeBody(configuration: $0)) }
    }

    func makeBody(configuration: Configuration) -> some View {
        make(configuration)
    }
}
