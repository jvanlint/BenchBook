import BenchBookModel
import BenchBookServices
import BenchBookUI
import PDFKit
import SwiftData
import SwiftUI
import UniformTypeIdentifiers

/// Root of a PDF viewer window. The window's value is the Reference ID,
/// so previous/next simply changes it.
struct PDFViewerWindow: View {
    static let id = "pdf-viewer"

    @Binding var referenceID: UUID?
    @Environment(\.modelContext) private var modelContext
    @Environment(\.libraryChanges) private var libraryChanges

    private var reference: Reference? {
        guard let referenceID else { return nil }
        return try? modelContext.fetch(FetchDescriptor<Reference>(predicate: #Predicate { $0.id == referenceID })).first
    }

    var body: some View {
        // Looks again after each save, so a deleted PDF shows as not found.
        let _ = libraryChanges?.generation
        if let reference, reference.kind == .pdf {
            PDFViewer(reference: reference) { referenceID = $0 }
                .id(reference.id)
        } else {
            ContentUnavailableView(
                "PDF Not Found",
                systemImage: "doc.badge.ellipsis",
                description: Text("This PDF may have been deleted.")
            )
            .frame(minWidth: 480, minHeight: 320)
        }
    }
}
