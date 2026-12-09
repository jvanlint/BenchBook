import SwiftUI

/// A number in a grey pill, like the counts in Mail's sidebar. Its colours
/// follow the row, so it stays readable in a selected sidebar row.
struct CountBadge: View {
    let count: Int

    var body: some View {
        Text(count, format: .number)
            .font(.caption.weight(.medium))
            .monospacedDigit()
            .foregroundStyle(.secondary)
            .padding(.horizontal, 7)
            .padding(.vertical, 1)
            .background(.quaternary, in: Capsule())
    }
}

#Preview {
    VStack(alignment: .leading) {
        CountBadge(count: 4)
        CountBadge(count: 128)
    }
    .padding()
}
