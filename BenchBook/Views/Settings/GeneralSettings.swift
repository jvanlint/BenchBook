import AppKit
import BenchBookModel
import BenchBookServices
import SwiftUI

/// Settings › General.
struct GeneralSettings: View {
    @AppStorage(AppSettings.fetchesLinkDetailsKey) private var fetchesLinkDetails = true
    @AppStorage(AppSettings.opensImagesAtActualSizeKey) private var opensImagesAtActualSize = false
    @AppStorage(AppSettings.showsNoteBoxesKey) private var showsNoteBoxes = true
    @AppStorage(AppSettings.newProjectStatusKey) private var newProjectStatus = ProjectStatus.researching
    @AppStorage(AppSettings.suggestsImageDetailsKey) private var suggestsImageDetails = false
    @Environment(\.linkInfoService) private var linkInfoService
    @Environment(\.imageSuggestionService) private var imageSuggestions
    @State private var safari = SafariExtension()
    @Bindable private var updater = AppUpdater.shared

    var body: some View {
        Form {
            Section {
                Toggle("Fetch webpage previews and video details automatically", isOn: $fetchesLinkDetails)
            } header: {
                Text("Links")
            } footer: {
                Text("After you save a webpage or a YouTube or Vimeo link, BenchBook reads the page for its preview image, title and description, or the video's poster, channel and length. Apart from checking for updates, this is the only time BenchBook goes online on its own. When it's off, use Refresh on a link to fetch its details.")
                    .foregroundStyle(.secondary)
            }

            if let imageSuggestions, imageSuggestions.availability().isOffered {
                let reason = imageSuggestions.availability().reason
                Section {
                    Toggle("Suggest titles and notes for new images", isOn: $suggestsImageDetails)
                        .disabled(reason != nil)
                } header: {
                    Text("Apple Intelligence")
                } footer: {
                    Text(reason ?? String(localized: "Describes each new image on this Mac and fills in a title or note you haven't written. Images never leave your Mac. Suggestions can be wrong, so check details such as the variant or serial. In an image's details, Suggest Title and Note works whether this is on or off."))
                        .foregroundStyle(.secondary)
                }
            }

            Section {
                Toggle("Check for updates automatically", isOn: $updater.automaticallyChecksForUpdates)
                Button("Check Now") { updater.checkForUpdates() }
                    .disabled(!updater.canCheckForUpdates)
            } header: {
                Text("Updates")
            } footer: {
                Text("BenchBook looks for a new version once a day and shows you what's new before anything is installed. The check sends only BenchBook's version number.")
                    .foregroundStyle(.secondary)
            }

            Section("Image Viewer") {
                Picker("Open images at", selection: $opensImagesAtActualSize) {
                    Text("Fit to Window").tag(false)
                    Text("Actual Size").tag(true)
                }
                Toggle("Show note boxes when an image opens", isOn: $showsNoteBoxes)
            }

            Section("Projects") {
                Picker("Status for new projects", selection: $newProjectStatus) {
                    ForEach(ProjectStatus.allCases) { status in
                        Label(status.displayName, systemImage: status.systemImage).tag(status)
                    }
                }
            }

            Section {
                LabeledContent("Safari extension") {
                    switch safari.state {
                    case .on: Text("On")
                    case .off: Text("Off")
                    case .unknown: Text("Unknown")
                    }
                }
                Button("Open Safari Extension Settings…") { safari.openSafariSettings() }
            } header: {
                Text("Safari")
            } footer: {
                Group {
                    if let version = safari.outdatedSafariVersion {
                        Text("This Mac has Safari \(version). The extension needs Safari \(SafariExtension.minimumSafariVersion) or later, which comes with macOS 15.4 and later.")
                    } else {
                        Text("Save pages, images, PDFs and highlighted text to a project from Safari's right-click menu or toolbar. Turn the extension on in Safari's settings, and allow it on the websites you save from.")
                    }
                }
                .foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
        .task {
            await safari.refresh()
            // Catch the change after the user turns the extension on in Safari.
            for await _ in NotificationCenter.default.notifications(named: NSApplication.didBecomeActiveNotification) {
                await safari.refresh()
            }
        }
        .onChange(of: fetchesLinkDetails) { _, isOn in
            // Catch up on links saved while it was off.
            if isOn { linkInfoService?.fetchMissing() }
        }
    }
}
