import AppKit
import BenchBookCore
import BenchBookUI
import PDFKit
import SwiftUI

/// Prints a note as its preview shows it (#131), with the print panel's
/// usual choices, Save as PDF among them.
enum NotesPrinting {
    static func print(notes: String, title: String, subtitle: String?) {
        let info = NSPrintInfo.shared.copy() as! NSPrintInfo
        let margins = EdgeInsets(top: info.topMargin, leading: info.leftMargin,
                                 bottom: info.bottomMargin, trailing: info.rightMargin)
        guard let data = MarkdownNotesPrintout.pdf(notes: notes, title: title, subtitle: subtitle,
                                                   paperSize: info.paperSize, margins: margins),
              let document = PDFDocument(data: data),
              let operation = document.printOperation(for: info, scalingMode: .pageScaleNone, autoRotate: false)
        else {
            NSSound.beep()
            return
        }
        operation.jobTitle = title
        if let window = NSApp.keyWindow {
            operation.runModal(for: window, delegate: nil, didRun: nil, contextInfo: nil)
        } else {
            operation.run()
        }
    }
}

/// Print… (⌘P) beside the notes editor's buttons: prints the note as the
/// preview shows it.
struct NotesPrintButton: View {
    let notes: String
    let title: String
    let subtitle: String?

    var body: some View {
        Button("Print…", systemImage: "printer") {
            NotesPrinting.print(notes: notes, title: title, subtitle: subtitle)
        }
        .labelStyle(.iconOnly)
        .keyboardShortcut("p", modifiers: .command)
        .help("Print the note as the preview shows it")
        .disabled(notes.trimmedOrNil == nil)
    }
}

/// Tells how far down the text view beside it is scrolled, from 0 at the top
/// to 1 at the bottom. SwiftUI doesn't say how far a TextEditor is
/// scrolled, so this finds the AppKit scroll view under it.
struct TextEditorScrollReader: NSViewRepresentable {
    let onScroll: (CGFloat) -> Void

    func makeNSView(context: Context) -> ReaderView {
        let view = ReaderView()
        view.onScroll = onScroll
        return view
    }

    func updateNSView(_ view: ReaderView, context: Context) {
        view.onScroll = onScroll
        view.attach()
    }

    final class ReaderView: NSView {
        var onScroll: ((CGFloat) -> Void)?
        private weak var scrollView: NSScrollView?
        nonisolated(unsafe) private var observer: NSObjectProtocol?

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            // The text view may not be in place yet.
            DispatchQueue.main.async { [weak self] in self?.attach() }
        }

        func attach() {
            guard scrollView == nil, window != nil, let found = nearestTextScrollView() else { return }
            scrollView = found
            found.contentView.postsBoundsChangedNotifications = true
            observer = NotificationCenter.default.addObserver(
                forName: NSView.boundsDidChangeNotification, object: found.contentView, queue: .main
            ) { [weak self] _ in
                MainActor.assumeIsolated { self?.report() }
            }
        }

        private func report() {
            guard let scrollView, let document = scrollView.documentView else { return }
            let range = document.frame.height - scrollView.contentView.bounds.height
            onScroll?(range > 0 ? min(max(scrollView.contentView.bounds.minY / range, 0), 1) : 0)
        }

        /// The closest scroll view round a text view, looking out from here.
        private func nearestTextScrollView() -> NSScrollView? {
            var ancestor = superview
            while let current = ancestor {
                if let found = Self.textScrollView(in: current) { return found }
                ancestor = current.superview
            }
            return nil
        }

        private static func textScrollView(in view: NSView) -> NSScrollView? {
            if let scroll = view as? NSScrollView, scroll.documentView is NSTextView { return scroll }
            for child in view.subviews {
                if let found = textScrollView(in: child) { return found }
            }
            return nil
        }

        deinit {
            if let observer { NotificationCenter.default.removeObserver(observer) }
        }
    }
}
