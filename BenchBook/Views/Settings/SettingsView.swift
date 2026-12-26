import BenchBookServices
import SwiftUI

/// BenchBook › Settings… (⌘,).
struct SettingsView: View {
    var body: some View {
        TabView {
            // Grouped forms don't size the window themselves, so each tab
            // asks for the height its content needs.
            Tab("General", systemImage: "gearshape") {
                GeneralSettings()
                    .frame(height: 680)
            }
            Tab("Library", systemImage: "externaldrive") {
                LibrarySettings()
                    .frame(height: 720)
            }
            Tab("Backup", systemImage: "externaldrive.badge.timemachine") {
                BackupSettings()
                    .frame(height: 520)
            }
            if PersistenceController.offersSync {
                Tab("iCloud", systemImage: "icloud") {
                    SyncSettings()
                        .frame(height: 420)
                }
            }
        }
        .frame(width: 520)
    }
}
