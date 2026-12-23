import BenchBookModel
import SwiftUI

extension MarkupShape {
    /// Where the shape for new markups is remembered, for every image window.
    static let storageKey = "imageViewer.markupShape"
}

/// Draw, which marks a feature with a box or an oval, and the choice of
/// which. Picking a shape starts drawing with it.
struct MarkupDrawControls: View {
    @Binding var isDrawing: Bool
    var isDisabled: Bool
    /// "Draw a box on the selected image…" in the comparison window.
    var onSelectedImage = false

    @AppStorage(MarkupShape.storageKey) private var shape = MarkupShape.box

    var body: some View {
        Toggle(isOn: $isDrawing) {
            switch shape {
            case .box: Label("Draw Box", systemImage: "rectangle.dashed.badge.record")
            case .oval: Label("Draw Oval", systemImage: "circle.dashed")
            }
        }
        .toggleStyle(.button)
        .keyboardShortcut("d")
        .disabled(isDisabled)
        .help(help)

        Picker("Shape", selection: $shape) {
            ForEach(MarkupShape.allCases, id: \.self) { shape in
                Label(shape.displayName, systemImage: shape.systemImage).tag(shape)
            }
        }
        .pickerStyle(.segmented)
        .labelStyle(.iconOnly)
        .disabled(isDisabled)
        .help("Draw boxes or ovals. Hold Shift while drawing for a square or a circle.")
        .onChange(of: shape) { isDrawing = true }
    }

    private var help: LocalizedStringKey {
        switch (shape, onSelectedImage) {
        case (.box, false): "Draw a box around a feature, then describe it (⌘D)"
        case (.box, true): "Draw a box on the selected image, then describe it (⌘D)"
        case (.oval, false): "Draw an oval around a feature, then describe it (⌘D). Hold Shift for a circle."
        case (.oval, true): "Draw an oval on the selected image, then describe it (⌘D). Hold Shift for a circle."
        }
    }
}
