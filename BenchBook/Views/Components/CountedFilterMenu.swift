import BenchBookModel
import SwiftUI

/// A toolbar menu choosing one value to filter by, such as a brand, with
/// how many records each has. Its label names the choice.
struct CountedFilterMenu: View {
    let title: LocalizedStringKey
    /// e.g. "All Brands", for no filter.
    let allTitle: LocalizedStringKey
    let options: [PaintFilterOption]
    @Binding var selection: String?

    var body: some View {
        Menu {
            Picker(title, selection: $selection) {
                Text(allTitle).tag(String?.none)
                Divider()
                ForEach(options) { option in
                    Text("\(option.name) (\(option.count))").tag(Optional(option.key))
                }
            }
            .pickerStyle(.inline)
        } label: {
            if let key = selection, let option = options.first(where: { $0.key == key }) {
                Text(option.name)
            } else {
                Text(allTitle)
            }
        }
        .accessibilityLabel(Text(title))
    }
}
