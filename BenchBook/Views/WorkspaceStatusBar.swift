import BenchBookModel
import BenchBookServices
import BenchBookUI
import SwiftUI

/// The slim bar along the bottom of a project's workspace (#105), as in
/// Finder and Photos. On the left, what the tab shows, in quiet text; while
/// link previews are being fetched for the project, that instead. On
/// References and Build Photos, a tile size slider on the right.
///
/// Only information goes here. Add buttons, filters and sorting stay at the
/// top, and anything that needs an answer stays an alert.
struct WorkspaceStatusBar<Summary: View>: View {
    let project: Project
    var tileSize: Binding<Double>?
    @ViewBuilder let summary: () -> Summary

    @Environment(\.linkInfoService) private var linkInfo

    /// This project's references whose details are being fetched now.
    private var fetchingCount: Int {
        guard let linkInfo, !linkInfo.inProgress.isEmpty else { return 0 }
        return project.references.count { linkInfo.inProgress.contains($0.id) }
    }

    var body: some View {
        HStack(spacing: 6) {
            if fetchingCount > 0 {
                ProgressView()
                    .controlSize(.mini)
                Text("Fetching \(fetchingCount) previews…")
            } else {
                summary()
            }
            Spacer(minLength: 12)
            if let tileSize {
                TileSizeSlider(size: tileSize)
            }
        }
        .font(.subheadline)
        .foregroundStyle(.secondary)
        .lineLimit(1)
        .monospacedDigit()
        .padding(.horizontal, 12)
        .frame(maxWidth: .infinity)
        .frame(height: 28)
        // Only behind the bar itself, not stretched into the space above.
        .background(.bar, ignoresSafeAreaEdges: [])
        .overlay(alignment: .top) { Divider() }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Status")
    }
}

extension WorkspaceStatusBar where Summary == Text {
    /// A summary made of parts, such as "25 references · 3 selected".
    init(project: Project, tileSize: Binding<Double>? = nil, parts: [String]) {
        self.init(project: project, tileSize: tileSize) {
            Text(verbatim: parts.joined(separator: " · "))
        }
    }
}

/// "3 selected", or nothing for no selection: a part of a status line.
func selectedPart(_ count: Int) -> [String] {
    count > 0 ? [String(localized: "\(count) selected")] : []
}

/// The width of gallery tiles, from the status bar's slider. Each gallery
/// keeps its own, per Mac, as Photos and Finder do.
enum GalleryTileSize {
    static let range: ClosedRange<Double> = 140...240
    static let standard: Double = 180
    /// Each column grows up to this much wider than the chosen size, to
    /// fill the row.
    static let stretch = 1.45

    static func columns(_ size: Double) -> [GridItem] {
        [GridItem(.adaptive(minimum: size, maximum: size * stretch), spacing: 16)]
    }

    /// The preview's height in a tile of this size: 140 at the standard size.
    static func previewHeight(_ size: Double) -> Double {
        (size * 140 / standard).rounded()
    }
}

extension EnvironmentValues {
    /// The chosen gallery tile width, for tiles to size their preview.
    @Entry var galleryTileSize: Double = GalleryTileSize.standard
}

/// Small and large photo symbols either side of a slider, as in Photos.
private struct TileSizeSlider: View {
    @Binding var size: Double

    var body: some View {
        Slider(value: $size, in: GalleryTileSize.range) {
            Text("Thumbnail Size")
        } minimumValueLabel: {
            Image(systemName: "photo")
                .imageScale(.small)
        } maximumValueLabel: {
            Image(systemName: "photo")
                .imageScale(.medium)
        }
        .labelsHidden()
        .controlSize(.mini)
        .frame(width: 120)
        .help("Thumbnail Size")
    }
}
