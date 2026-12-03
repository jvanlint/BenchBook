import AppKit
import SwiftData
import SwiftUI
import TipKit
import UniformTypeIdentifiers

/// Shown once, the first time BenchBook opens with an empty library, and from
/// Help › Welcome to BenchBook: what BenchBook is for, then paint lists and
/// Scalemates import to fill the library, then what it now holds.
struct WelcomeView: View {
    private enum Step: Int {
        case welcome, paints, scalemates, ready
    }

    private enum ImportKind {
        case kits, paints
    }

    /// What an import did, shown in its row.
    private struct ImportResult {
        /// "Added 37 Kits", "14 Paints Marked Owned, 3 Added".
        var title: String
        /// The file chosen, so the user can see which one it was.
        var fileName: String
        /// The full summary, as the Kits or Paints screen shows it.
        var details: String
    }

    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext

    @State private var step = Step.welcome
    @State private var paintChoice = PaintListChoice()
    /// What the file dialog is choosing a file for. Kept after the dialog
    /// closes, since the chosen file arrives after that.
    @State private var importKind = ImportKind.kits
    @State private var isChoosingFile = false
    @State private var kitsResult: ImportResult?
    @State private var paintsResult: ImportResult?
    @State private var alert: (title: String, message: String)?

    var body: some View {
        VStack(spacing: 0) {
            Group {
                switch step {
                case .welcome: welcome
                case .paints: paints
                case .scalemates: scalemates
                case .ready: ready
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)

            buttons
        }
        .padding(32)
        .frame(width: 580, height: 640)
        .fileImporter(
            isPresented: $isChoosingFile,
            allowedContentTypes: [.commaSeparatedText, .plainText]
        ) { result in
            if case .success(let url) = result { importScalemates(importKind, from: url) }
        }
        .alert(alert?.title ?? "", isPresented: Binding(get: { alert != nil }, set: { if !$0 { alert = nil } })) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(alert?.message ?? "")
        }
    }

    // MARK: Steps

    private var welcome: some View {
        VStack(spacing: 28) {
            VStack(spacing: 12) {
                Image(nsImage: NSApplication.shared.applicationIconImage)
                    .resizable()
                    .frame(width: 96, height: 96)
                    .accessibilityHidden(true)
                Text("Welcome to BenchBook")
                    .font(.largeTitle.bold())
            }

            VStack(alignment: .leading, spacing: 20) {
                row("hammer", "A Project for Each Build",
                    "Keep a build's references, paint, aftermarket parts and build photos together, from first research to the finished model.")
                row("shippingbox", "Your Stash and Paint Rack",
                    "Catalogue the kits you own and the paints you have. Paints a project needs that you don't own go on the Shopping List.")
                row("square.and.arrow.down.on.square", "Research from Anywhere",
                    "Drag in images, PDFs and links, or save pages from Safari and the Share menu. Draw boxes on images to note what matters.")
                row("arrow.left.arrow.right", "Projects That Travel",
                    "Export a project and open it in BenchBook on another Mac or on Windows.")
            }
        }
    }

    private var paints: some View {
        VStack(alignment: .leading, spacing: 16) {
            heading("Which Paints Do You Use?",
                    "Tick the ranges on your paint rack. BenchBook adds their paints to your catalogue, with codes, names, colour standards and swatches.")
            PaintListChooser(choice: paintChoice)
        }
        .onAppear {
            // Seen here, so the Paints screen needn't offer it again.
            PaintListsTip().invalidate(reason: .actionPerformed)
        }
    }

    private var scalemates: some View {
        VStack(alignment: .leading, spacing: 24) {
            heading("Already on Scalemates?",
                    "If you keep your stash on Scalemates, export it there as a CSV file and import it here. Kits go into your Kits catalogue. Paints are marked as owned, and added if they're new.")
            importRow("shippingbox", "Kits", result: kitsResult, button: "Import Kits…") { chooseFile(for: .kits) }
            Divider()
            importRow("paintpalette", "Paints", result: paintsResult, button: "Import Paints…") { chooseFile(for: .paints) }
            Spacer()
        }
    }

    private var ready: some View {
        VStack(spacing: 20) {
            Image(systemName: "checkmark.circle")
                .font(.system(size: 56))
                .foregroundStyle(.tint)
                .accessibilityHidden(true)
            Text("You're Ready")
                .font(.largeTitle.bold())
            let counts = libraryCounts
            if counts.isEmpty {
                Text("Your library is empty.")
                    .font(.title3)
            } else {
                VStack(spacing: 4) {
                    Text("Your library has")
                        .foregroundStyle(.secondary)
                    ForEach(counts, id: \.self) { Text($0).font(.title3) }
                }
            }
            Text("Start a project for your next build, or browse your kits and paints in the sidebar.")
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    // MARK: Buttons

    private var buttons: some View {
        HStack {
            if step != .welcome {
                Button("Back") { go(-1) }
                    .disabled(paintChoice.isAdding)
            }
            Spacer()
            switch step {
            case .welcome:
                primary("Continue") { go(1) }
            case .paints:
                Button("Skip") { go(1) }
                    .disabled(paintChoice.isAdding)
                if paintChoice.isAdding {
                    ProgressView().controlSize(.small)
                    primary("Adding Paints…") {}
                        .disabled(true)
                } else {
                    primary(paintChoice.addTitle) { addPaints() }
                        .disabled(paintChoice.chosenRanges.isEmpty)
                }
            case .scalemates:
                primary("Continue") { go(1) }
            case .ready:
                primary("Start Using BenchBook") { dismiss() }
            }
        }
        .controlSize(.large)
        .padding(.top, 20)
    }

    private func primary(_ title: String, action: @escaping () -> Void) -> some View {
        Button(title, action: action)
            .keyboardShortcut(.defaultAction)
    }

    private func go(_ offset: Int) {
        step = Step(rawValue: step.rawValue + offset) ?? step
    }

    // MARK: Actions

    private func addPaints() {
        Task {
            do {
                try await paintChoice.add(to: modelContext)
                go(1)
            } catch {
                alert = (String(localized: "Couldn't Add Paints"), PaintListChoice.reason(error))
            }
        }
    }

    private func chooseFile(for kind: ImportKind) {
        importKind = kind
        isChoosingFile = true
    }

    private func importScalemates(_ kind: ImportKind, from url: URL) {
        do {
            let text = try readText(at: url)
            switch kind {
            case .kits:
                let summary = try KitCSVImporter(context: modelContext).importCSV(text)
                let details = KitCatalogueView.importMessage(summary)
                kitsResult = ImportResult(
                    title: KitCatalogueView.importTitle(summary),
                    fileName: url.lastPathComponent,
                    details: details.isEmpty ? KitCatalogueView.importTitle(summary) : details
                )
            case .paints:
                let summary = try ScalematesPaintImporter(context: modelContext).importCSV(text)
                let owned = String(AttributedString(localized: "^[\(summary.markedOwned + summary.added) Paint](inflect: true) Marked Owned").inflected().characters)
                paintsResult = ImportResult(
                    title: summary.added > 0 ? String(localized: "\(owned), \(summary.added) Added") : owned,
                    fileName: url.lastPathComponent,
                    details: PaintCatalogueView.message(for: summary)
                )
            }
        } catch {
            alert = kind == .kits
                ? (String(localized: "Couldn't Import Kits"), error.localizedDescription)
                : (String(localized: "Couldn't Import Paints"), error.localizedDescription)
        }
    }

    private func readText(at url: URL) throws -> String {
        let accessing = url.startAccessingSecurityScopedResource()
        defer { if accessing { url.stopAccessingSecurityScopedResource() } }
        let data = try Data(contentsOf: url)
        guard let text = String(data: data, encoding: .utf8) ?? String(data: data, encoding: .macOSRoman) else {
            throw KitCSVImporter.ImportError.empty
        }
        return text
    }

    /// "1,021 paints, 14 owned" and "37 kits", leaving out what's zero.
    private var libraryCounts: [String] {
        let paints = ((try? modelContext.fetch(FetchDescriptor<Paint>())) ?? []).filter { !$0.isMix }
        let owned = paints.filter(\.isOwned).count
        let kits = (try? modelContext.fetchCount(FetchDescriptor<Kit>())) ?? 0
        var counts: [String] = []
        if !paints.isEmpty {
            let total = String(AttributedString(localized: "^[\(paints.count) paint](inflect: true)").inflected().characters)
            counts.append(owned > 0 ? String(localized: "\(total), \(owned) owned") : total)
        }
        if kits > 0 {
            counts.append(String(AttributedString(localized: "^[\(kits) kit](inflect: true)").inflected().characters))
        }
        return counts
    }

    // MARK: Pieces

    private func heading(_ title: LocalizedStringKey, _ text: LocalizedStringKey) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title)
                .font(.title.bold())
            Text(text)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func importRow(_ symbol: String, _ title: LocalizedStringKey, result: ImportResult?, button: LocalizedStringKey,
                           action: @escaping () -> Void) -> some View {
        HStack(alignment: .center, spacing: 16) {
            Group {
                if result == nil {
                    Image(systemName: symbol).foregroundStyle(.tint)
                } else {
                    Image(systemName: "checkmark.circle.fill").foregroundStyle(.green)
                }
            }
            .font(.title)
            .frame(width: 40)
            .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .font(.headline)
                if let result {
                    Text(result.title)
                    Text("From “\(result.fileName)”")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .truncationMode(.middle)
                } else {
                    Text("Not imported")
                        .foregroundStyle(.secondary)
                }
            }
            .accessibilityElement(children: .combine)
            Spacer()
            if let result {
                Button("Details…") { alert = (result.title, result.details) }
                Button("Import Again…", action: action)
            } else {
                Button(button, action: action)
            }
        }
    }

    private func row(_ symbol: String, _ title: LocalizedStringKey, _ text: LocalizedStringKey) -> some View {
        HStack(alignment: .top, spacing: 16) {
            Image(systemName: symbol)
                .font(.title)
                .foregroundStyle(.tint)
                .frame(width: 40)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .font(.headline)
                Text(text)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .accessibilityElement(children: .combine)
    }
}

#Preview {
    WelcomeView()
}
