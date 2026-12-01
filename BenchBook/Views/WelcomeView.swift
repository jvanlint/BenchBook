import AppKit
import SwiftUI

/// Shown once, the first time BenchBook opens with an empty library, and from
/// Help › Welcome to BenchBook.
struct WelcomeView: View {
    @Environment(\.dismiss) private var dismiss

    var body: some View {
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

            Button("Continue") { dismiss() }
                .keyboardShortcut(.defaultAction)
                .controlSize(.large)
        }
        .padding(40)
        .frame(width: 540)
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
