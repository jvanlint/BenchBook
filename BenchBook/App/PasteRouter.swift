import AppKit
import UniformTypeIdentifiers

/// Handles Edit → Paste (⌘V) for References.
///
/// AppKit sends Paste to the focused view first, so text fields keep normal
/// pasting. When nothing focused handles it, which is the case for the
/// sidebar, the grid and empty space, it reaches the app delegate and then
/// this router. That works no matter where SwiftUI's focus is.
final class PasteRouter {

    /// Types that can become References; mirrors drag and drop.
    static let supportedTypes: [UTType] = [.fileURL, .image, .pdf, .url, .plainText]

    private var owner: UUID?
    private var handler: (([NSItemProvider]) -> Void)?

    /// Makes `handler` the paste destination. The workspace in the front
    /// window registers itself; the most recent registration wins.
    func register(owner: UUID, handler: @escaping ([NSItemProvider]) -> Void) {
        self.owner = owner
        self.handler = handler
    }

    /// Clears the destination, but only if `owner` still holds it.
    func unregister(owner: UUID) {
        guard self.owner == owner else { return }
        self.owner = nil
        handler = nil
    }

    /// Whether Paste has somewhere to go and something it can take.
    func canPaste(from pasteboard: NSPasteboard = .general) -> Bool {
        handler != nil && Self.hasSupportedContent(pasteboard)
    }

    func paste(from pasteboard: NSPasteboard = .general) {
        guard let handler else { return }
        let providers = Self.providers(from: pasteboard)
        if !providers.isEmpty {
            handler(providers)
        }
    }

    static func hasSupportedContent(_ pasteboard: NSPasteboard) -> Bool {
        pasteboard.canReadItem(withDataConformingToTypes: supportedTypes.map(\.identifier))
    }

    /// One provider per pasteboard item, offering the item's supported types.
    /// The data is copied now, so later clipboard changes don't affect it.
    ///
    /// Only supported types are read. Reading others can block: Safari's
    /// file-promise types wait for a file it only writes once the promise is
    /// received, which happens after this, so the drop would never finish.
    static func providers(from pasteboard: NSPasteboard) -> [NSItemProvider] {
        (pasteboard.pasteboardItems ?? []).compactMap { item in
            let provider = NSItemProvider()
            var registered = false
            for type in item.types {
                guard let utType = UTType(type.rawValue),
                      supportedTypes.contains(where: { utType.conforms(to: $0) }),
                      let data = item.data(forType: type)
                else { continue }
                provider.registerDataRepresentation(forTypeIdentifier: type.rawValue, visibility: .all) { completion in
                    completion(data, nil)
                    return nil
                }
                registered = true
            }
            return registered ? provider : nil
        }
    }
}

/// Receives Paste when no focused view handles it.
final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuItemValidation {
    /// The open library's router, set when its window appears.
    var pasteRouter: PasteRouter?

    @objc func paste(_ sender: Any?) {
        pasteRouter?.paste()
    }

    func validateMenuItem(_ menuItem: NSMenuItem) -> Bool {
        if menuItem.action == #selector(paste(_:)) {
            return pasteRouter?.canPaste() ?? false
        }
        return true
    }
}
