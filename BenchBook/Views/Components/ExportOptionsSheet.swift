import SwiftUI

/// Chooses what an export includes before the Save dialog: a few toggles,
/// a note on what's saved, and Cancel and Export… buttons. Show it in a
/// `NavigationStack`, which gives it its title bar.
struct ExportOptionsSheet<Options, Toggles: View, Footer: View>: View {
    let title: String
    var width: CGFloat = 420
    @ViewBuilder let toggles: (Binding<Options>) -> Toggles
    let footer: Footer
    /// Called with the choices once the sheet has closed itself.
    let onExport: (Options) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var options: Options

    init(
        _ title: String, options: Options, width: CGFloat = 420,
        @ViewBuilder toggles: @escaping (Binding<Options>) -> Toggles,
        @ViewBuilder footer: () -> Footer, onExport: @escaping (Options) -> Void
    ) {
        self.title = title
        self.width = width
        self.toggles = toggles
        self.footer = footer()
        self.onExport = onExport
        _options = State(initialValue: options)
    }

    var body: some View {
        Form {
            Section {
                toggles($options)
            } footer: {
                footer
                    .foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
        .frame(width: width)
        .navigationTitle(title)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button("Cancel") { dismiss() }
            }
            ToolbarItem(placement: .confirmationAction) {
                Button("Export…") {
                    let chosen = options
                    dismiss()
                    onExport(chosen)
                }
            }
        }
    }
}
