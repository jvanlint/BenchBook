import BenchBookModel
import Foundation

/// Preferences set in BenchBook › Settings.
public nonisolated enum AppSettings {
    /// Whether webpage previews and video details are fetched automatically.
    public static let fetchesLinkDetailsKey = "fetchesLinkDetails"

    /// On unless turned off in Settings.
    public static func fetchesLinkDetails(in defaults: UserDefaults = .standard) -> Bool {
        defaults.object(forKey: fetchesLinkDetailsKey) as? Bool ?? true
    }

    /// Whether images open at actual size rather than fitted to the window.
    public static let opensImagesAtActualSizeKey = "imageViewer.opensAtActualSize"

    public static func opensImagesAtActualSize(in defaults: UserDefaults = .standard) -> Bool {
        defaults.bool(forKey: opensImagesAtActualSizeKey)
    }

    /// Whether an image's note boxes are shown when it opens. The same key
    /// the viewer used to remember its last choice, so that carries over.
    public static let showsNoteBoxesKey = "imageViewer.showsBoxes"

    public static func showsNoteBoxes(in defaults: UserDefaults = .standard) -> Bool {
        defaults.object(forKey: showsNoteBoxesKey) as? Bool ?? true
    }

    /// When the library was last backed up, as seconds since 1970; 0 if never.
    public static let lastBackupKey = "lastBackupDate"

    public static func lastBackup(in defaults: UserDefaults = .standard) -> Date? {
        let seconds = defaults.double(forKey: lastBackupKey)
        return seconds > 0 ? Date(timeIntervalSince1970: seconds) : nil
    }

    /// Whether Apple Intelligence suggests titles and notes for new images.
    public static let suggestsImageDetailsKey = "suggestsImageDetails"

    /// Off unless turned on in Settings.
    public static func suggestsImageDetails(in defaults: UserDefaults = .standard) -> Bool {
        defaults.bool(forKey: suggestsImageDetailsKey)
    }

    /// The status new projects start with, as a `ProjectStatus` raw value.
    public static let newProjectStatusKey = "newProjectStatus"

    public static func newProjectStatus(in defaults: UserDefaults = .standard) -> ProjectStatus {
        defaults.string(forKey: newProjectStatusKey).flatMap(ProjectStatus.init(rawValue:)) ?? .researching
    }

    /// Whether the library syncs with iCloud (#109). Off unless turned on in
    /// Settings, and read once at launch: changing it takes a relaunch.
    /// A debug run's test library (`-BenchBookStoreName`) has its own
    /// setting, so turning it on there never starts the real library syncing.
    public static let syncsWithICloudKey = "syncWithICloud"

    public static func syncsWithICloudKey(forStore storeName: String?) -> String {
        storeName.map { "\(syncsWithICloudKey).\($0)" } ?? syncsWithICloudKey
    }
}
