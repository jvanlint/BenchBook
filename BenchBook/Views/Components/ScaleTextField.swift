import BenchBookModel
import SwiftUI

/// A text field for a scale (#117): when it's left, or Return is pressed, a
/// bare number becomes "1:n" and "1/72" becomes "1:72", so what's shown is
/// what will be saved. `leading` tidies only a scale at the start of longer
/// text, such as "48, Tamiya F-16C".
struct ScaleTextField: View {
    let title: LocalizedStringKey
    @Binding var text: String
    let prompt: Text
    var leading = false

    @FocusState private var isFocused: Bool

    var body: some View {
        TextField(title, text: $text, prompt: prompt)
            .focused($isFocused)
            .onSubmit(tidy)
            .onChange(of: isFocused) { _, focused in
                if !focused { tidy() }
            }
    }

    private func tidy() {
        let tidied = leading ? ScaleText.normalizedLeading(text) : ScaleText.normalized(text)
        if tidied != text { text = tidied }
    }
}
