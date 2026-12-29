import BenchBookModel
import BenchBookServices
import BenchBookUI
import SwiftData
import SwiftUI

/// iCloud's state, what's in the library, and the app's version.
struct SettingsView: View {
    @Environment(\.syncMonitor) private var sync
    @Query private var projects: [Project]
    @Query private var kits: [Kit]
    @Query private var paints: [Paint]
    @Query private var parts: [AftermarketItem]

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    LabeledContent {
                        Text(statusText)
                            .multilineTextAlignment(.trailing)
                    } label: {
                        Label("iCloud Sync", systemImage: statusImage)
                    }
                    if let progress = sync?.fileProgress {
                        ProgressView(value: Double(progress.done), total: Double(max(progress.total, 1))) {
                            Text("Photos and PDFs: \(progress.done) of \(progress.total)")
                                .font(.footnote)
                        }
                    }
                } footer: {
                    Text("BenchBook on iPhone and iPad shares the library from BenchBook on your Mac through iCloud. Changes made on either appear on the other.")
                }
                Section("Library") {
                    LabeledContent("Projects", value: projects.count, format: .number)
                    LabeledContent("Kits", value: kits.count, format: .number)
                    LabeledContent("Paints", value: paints.count, format: .number)
                    LabeledContent("Aftermarket Parts", value: parts.count, format: .number)
                }
                Section {
                    LabeledContent("Version", value: Self.version)
                }
            }
            .navigationTitle("Settings")
        }
    }

    private var statusText: String {
        switch sync?.status {
        case .upToDate(let date): String(localized: "Up to date, \(date.formatted(.relative(presentation: .named)))")
        case .syncing, .starting: String(localized: "Syncing…")
        case .notSignedIn: String(localized: "Not signed in to iCloud")
        case .storageFull: String(localized: "iCloud storage is full")
        case .failed(let message): message
        case .off, nil: String(localized: "Off")
        }
    }

    private var statusImage: String {
        switch sync?.status {
        case .upToDate: "checkmark.icloud"
        case .syncing, .starting: "arrow.triangle.2.circlepath.icloud"
        case .notSignedIn, .off, nil: "icloud.slash"
        case .storageFull, .failed: "exclamationmark.icloud"
        }
    }

    private static var version: String {
        let info = Bundle.main.infoDictionary
        let short = info?["CFBundleShortVersionString"] as? String ?? ""
        let build = info?["CFBundleVersion"] as? String ?? ""
        return build.isEmpty ? short : "\(short) (\(build))"
    }
}
