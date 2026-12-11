import BenchBookModel
import Foundation
import SwiftData
import TipKit

/// What a new user sees: the welcome sheet once, starting points while the
/// library is empty, and tips as features become useful.
enum Onboarding {
    /// Set once the welcome has been offered, shown or not.
    nonisolated static let welcomeOfferedKey = "onboarding.welcomeOffered"

    /// Decides once, the first time it's asked: a new, empty library is
    /// welcomed; a library that already has anything in it never is.
    nonisolated static func takeWelcome(libraryIsEmpty: Bool, defaults: UserDefaults = .standard) -> Bool {
        guard !defaults.bool(forKey: welcomeOfferedKey) else { return false }
        defaults.set(true, forKey: welcomeOfferedKey)
        return libraryIsEmpty
    }

    /// No projects, kits or paints. Tags only exist on things, so they don't count.
    static func libraryIsEmpty(_ context: ModelContext) -> Bool {
        (try? context.fetchCount(FetchDescriptor<Project>())) == 0
            && (try? context.fetchCount(FetchDescriptor<Kit>())) == 0
            && (try? context.fetchCount(FetchDescriptor<Paint>())) == 0
    }

    /// Whether the welcome and tips should stay out of the way: unit tests,
    /// and the debug store used for the spec's screenshots.
    nonisolated static var isQuiet: Bool {
        #if DEBUG
        ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil
            || UserDefaults.standard.string(forKey: "BenchBookStoreName") == "Screenshots"
        #else
        false
        #endif
    }

    /// Starts TipKit. Debug builds launched with `-BenchBookResetOnboarding YES`
    /// show the welcome and every tip again.
    static func start() {
        #if DEBUG
        if UserDefaults.standard.bool(forKey: "BenchBookResetOnboarding") {
            UserDefaults.standard.removeObject(forKey: welcomeOfferedKey)
            try? Tips.resetDatastore()
        }
        #endif
        if isQuiet {
            Tips.hideAllTipsForTesting()
        }
        // Each tip shows as soon as it's relevant; the References tips
        // queue behind each other through their rules.
        try? Tips.configure([.displayFrequency(.immediate)])
    }
}

// MARK: - Tips

/// The references in the project being shown, for the References tips.
enum ReferenceTipState {
    @Parameter static var referenceCount: Int = 0
    /// True only when the Safari extension is known to be off and can be turned on.
    @Parameter static var safariExtensionIsOff: Bool = false
    /// Set once the tip before has been closed, so the References tips come one at a time.
    @Parameter static var addResearchTipDone: Bool = false
    @Parameter static var safariTipDone: Bool = false
}

struct AddResearchTip: Tip {
    var title: Text { Text("Add Research from Anywhere") }
    var message: Text? {
        Text("Drag images, PDFs or links onto any project in the sidebar to add them there, even when it isn't the one you're looking at.")
    }
    var image: Image? { Image(systemName: "tray.and.arrow.down") }
    var rules: [Rule] {
        #Rule(ReferenceTipState.$referenceCount) { $0 >= 1 }
    }
}

struct SafariExtensionTip: Tip {
    static let openSettingsAction = "openSafariSettings"

    var title: Text { Text("Save Pages from Safari") }
    var message: Text? {
        Text("Turn on the BenchBook extension in Safari to save pages, images and PDFs to a project from the toolbar or the right-click menu.")
    }
    var image: Image? { Image(systemName: "safari") }
    var actions: [Action] {
        Action(id: Self.openSettingsAction) { Text("Open Safari Settings") }
    }
    var rules: [Rule] {
        #Rule(ReferenceTipState.$referenceCount) { $0 >= 1 }
        #Rule(ReferenceTipState.$safariExtensionIsOff) { $0 }
        #Rule(ReferenceTipState.$addResearchTipDone) { $0 }
    }
}

struct TagReferencesTip: Tip {
    var title: Text { Text("Tag Your References") }
    var message: Text? {
        Text("Tags find references across all your projects. Drag references onto a tag in the sidebar, or choose Edit Tags (⌃⌘T).")
    }
    var image: Image? { Image(systemName: "tag") }
    var rules: [Rule] {
        #Rule(ReferenceTipState.$referenceCount) { $0 >= 3 }
        #Rule(ReferenceTipState.$addResearchTipDone) { $0 }
        // After the Safari tip, unless that one isn't going to show.
        #Rule(ReferenceTipState.$safariTipDone) { $0 }
    }
}

struct DrawBoxTip: Tip {
    var title: Text { Text("Describe What You See") }
    var message: Text? {
        Text("Draw a box around a feature, such as a panel line or a weathering pattern, then write a note about it.")
    }
    var image: Image? { Image(systemName: "rectangle.dashed.badge.record") }
}

/// For people who never saw the welcome's paint step, such as those who
/// used BenchBook before it had one.
struct PaintListsTip: Tip {
    static let addAction = "addPaintLists"

    var title: Text { Text("Start with a Paint List") }
    var message: Text? {
        Text("Add the ranges you use from BenchBook's paint lists, with codes, names, colour standards and swatches.")
    }
    var image: Image? { Image(systemName: "paintpalette") }
    var actions: [Action] {
        Action(id: Self.addAction) { Text("Add Paint Lists…") }
    }
}

struct ShoppingListTip: Tip {
    var title: Text { Text("Paints to Buy") }
    var message: Text? {
        Text("Paints this project needs that you don't own go on the Shopping List in the sidebar.")
    }
    var image: Image? { Image(systemName: "cart") }
}
