# BenchBook

A native macOS app for gathering and using scale-modelling research, organised by build Project.

Current release: **1.8.0**. Download the disk image from [Releases](https://github.com/jvanlint/BenchBook/releases/latest) or the [website](https://jvanlint.github.io/BenchBook-Site/), open it and drag BenchBook to Applications. New to it? The [tutorial](https://jvanlint.github.io/BenchBook-Site/tutorial.html) follows one model from setting up your kits and paints to the show table.

Questions, problems or ideas: email [support@deadfrogstudios.com](mailto:support@deadfrogstudios.com) or choose Help › Send Feedback… in BenchBook. No GitHub account needed.

There's also a Windows version, [BenchBook for Windows](https://github.com/jvanlint/BenchBook-Windows), built from the shared spec in [`spec/`](spec/README.md). Report Windows problems in [its own issues](https://github.com/jvanlint/BenchBook-Windows/issues).

## Current scope

What BenchBook 1.8 does:

- Project sidebar, sorted by name, date created or last updated, with a Favourites section for the projects you star, a create/edit sheet (name required), and a Kits / References / Paint / Aftermarket / Build Photos workspace with a status bar for each tab's counts and, on References and Build Photos, a thumbnail size slider.
- Project status (Researching, In Progress, Paused, Completed), shown as a coloured tag beside each project in the sidebar with its project photo, and a sidebar filter for one status or all projects.
- Project deletion from the sidebar or the Project menu. It removes the project's references, image notes, PDF markups, paint list, aftermarket parts and their stored files; catalogue paints and tags are kept.
- References: images (JPEG, PNG, WebP, HEIC, AVIF), PDFs, Markdown files, webpage links (with the page's preview image, site name and description), video links (YouTube timestamps become moments; YouTube and Vimeo links get their poster, title, channel, length, publish date and description; a YouTube playlist link lists its videos to add, each as its own video link), highlighted text snippets, and notes you write yourself (New Note, ⇧⌘N).
- Capture by dragging onto the window or a sidebar project, pasting (⌘V), Add Files (⌘O), or the macOS Share menu (**BenchBook**), with optional tags and a note.
- Safari extension: right-click › Save Page, Save Image or Save Selection to BenchBook saves straight to the last project (on YouTube and Vimeo, Save Moment saves where the video is playing as a moment on it), and a notice in the page says what happened, with Change… to pick another project or add tags and a note. The toolbar button does the same with a panel first. Turn it on in Safari › Settings › Extensions (Safari 18.4 or later).
- A gallery of tiles (preview, title, type, tags) with type and tag filters. Images and PDFs open in their own viewer windows; other files open in Quick Look (Space previews anything); links open in the browser.
- Select several references by ⌘-clicking, ⇧-clicking a range, ⌘A, or dragging a selection rectangle across empty space, as in Finder (hold ⇧ to add to the selection or ⌘ to flip tiles in and out; Esc cancels; the gallery scrolls when you drag to its top or bottom edge).
- Move or copy references to another project: right-click › Move to Project or Copy to Project, or drag tiles onto a project in the sidebar (hold Option to copy). Copies keep their tags, image notes, PDF markups and video moments, and share the stored file instead of duplicating it.
- Kits: a library-wide catalogue with one entry per kit (brand, scale, number, status, rating, prices, picture), Scalemates stash import and CSV export. Each kit can belong to one project, and its status follows the project's.
- Paints: a library-wide catalogue (add, edit, owned, ready-made paint lists from the website, CSV import and export, Scalemates stash import, filter by brand, range, type and ownership), colour standards (FS 595, RAL, RLM, BS 381C and others) with match and type, custom mixes with a recipe of catalogue paints in parts, a shopping list of paints and kits to buy that exports as text, and a per-project paint list with what each paint is used for, notes and what still needs buying.
- Build Photos: your own photos of the build, marked WIP or Completed, with notes, tags and box notes, one chosen as the project photo (an image reference can be the project photo too), export with location data removed, and Move to References (right-click) for a photo that turns out to be reference material, keeping its notes, box notes and tags.
- Entry sheet (Project › Entry Sheet…, in its own window): a PDF to hand in with the model at a competition, with a cover (model, kits, class, category, entry number and an optional entrant's name), the work done (filled in from the aftermarket parts in use) with chosen build photos, and colour scheme references with their box notes. The kit's paper instructions go in separately.
- iPhone camera: Take Photo with iPhone (or File › Import from iPhone or iPad) takes a photo straight into Build Photos, or into the picture of a kit or aftermarket part (Continuity Camera).
- Aftermarket: each project's decals, resin, photo-etch and other parts, with type, material, status, scale or fit, product page, picture and notes.
- Image notes: zoom and pan a photo, draw boxes around features, and attach a numbered note to each. The original image is never changed.
- PDF markup: read a PDF with page thumbnails, zoom and find, and add numbered notes, highlights and arrows in six colours. Export Marked-Up Copy… saves a separate PDF with them drawn in. The original PDF is never changed.
- Compare images side by side: select two to four images and choose Open Side by Side (or press Return). Each image zooms on its own; the Notes and Info panel follows the image you last clicked. Switch between a row and a grid, double-click an image to fill the window, and drag images in from any project's gallery to add or replace one.
- Export and import a project as a `.benchbookproject` file, a standard ZIP that BenchBook for Windows reads and writes too.
- Getting started: a welcome sheet for a new library that introduces entry sheets and Send Feedback and offers paint lists and Scalemates import of kits and paints (Help › Welcome to BenchBook shows it again), New Project, Add Kits and Add Paints while the library is empty, and tips that appear once each as features become useful.
- Help › Send Feedback… starts an email to support@deadfrogstudios.com with the BenchBook and macOS versions filled in.
- In English, French, German, Italian, Japanese, Simplified Chinese and Spanish, following the language chosen in System Settings.
- iCloud sync between Macs, off at first (Settings › iCloud): the whole library, photos and PDFs included, through the private database of your own iCloud account. Windows doesn't sync; projects move between Mac and Windows as project files.
- Backup and restore of the whole library, Delete Library (with Back Up and Delete) in Settings › Library, and updates through Sparkle.
- Local SwiftData persistence, with originals copied byte-for-byte into an app-managed file library.

Planned: paints read from instruction sheets (#32) and the Chromium extension (#8).

## Requirements

| | |
|---|---|
| Deployment target | **macOS 15.0** |
| Built with | Xcode 27, Swift 6 language mode, default MainActor isolation |
| Dependencies | [Sparkle](https://sparkle-project.org) 2 (Swift Package Manager), for updates |

Why macOS 15: everything used now (SwiftData, `VersionedSchema`, `ContentUnavailableView`, `NavigationSplitView`, `@Entry`) also runs on macOS 14. macOS 15 adds SwiftData's `#Index` and `#Unique` macros, which may be useful for reference queries and identity rules, and includes SwiftData fixes released after its first version. Lowering the target to 14.0 later is possible, as long as those macros aren't adopted.

## Layout

```text
BenchBook/
  App/        App entry point, menu commands, LibraryEnvironment (shared services)
  Models/     AppKit drawing for model types (markup colours, swatch colours)
  Services/   The Mac-only parts of services: thumbnails, the entry sheet PDF,
              the feedback email, relaunching to finish a restore
  Views/      Sidebar, workspace, references gallery, editors,
              ImageViewer/ (viewer and comparison windows, zoomable canvas, notes panel),
              PDFViewer/ (viewer window, markup canvas and panel, export)
Packages/BenchBookKit/  Code shared with the extensions and a future iPhone and iPad app (#81), with no AppKit:
              BenchBookCore holds the library and project file records, ZIP reading and writing,
              the capture inbox, results and Safari messages, web page and video details, and logging;
              BenchBookModel holds the SwiftData schemas (V1, the 1.0 baseline, to V8), the migration
              plan and the records' display helpers;
              BenchBookServices holds everything that reads and changes the library: the record
              services, search, imports and exports, project files, backup and restore, store setup,
              capture imports, link previews, image suggestions and settings
BenchBookShare/  The Share extension (share sheet UI)
BenchBookSafari/ The Safari extension's native part, which answers the web code's messages
WebExtension/    The Safari extension's web code: menus, notice, toolbar panel, downloads
BenchBookTests/  Swift Testing tests of the app: views, windows, AppKit and anything
                 else that needs it (the shared code's are in Packages/BenchBookKit/Tests)
WebExtensionTests/ Node tests for the web code and its translations (not in any target)
spec/            The shared spec for the Mac and Windows apps: behaviour, screens,
                 library format, fixtures, and changes for Windows to catch up on
```

Rules:

- Views edit a `ProjectDraft` and hand it to `ProjectService`. The service validates the draft, normalises blank optional text to `nil`, updates `updatedAt` and saves explicitly.
- Every capture path goes through `ReferenceImporter`. It checks file contents (not names), copies the original byte-for-byte into the asset library, then saves the Reference. Within a Project, an identical file is reported as already saved instead of being added twice.
- The Share and Safari extensions never write to the library. Each leaves an envelope (files plus JSON) in the App Group inbox, and `CaptureCoordinator` imports it when BenchBook is running. The extension starts BenchBook in the background after sending. For Safari envelopes, BenchBook writes a result to `Results/` in the App Group, which the Safari extension waits for (up to 5 seconds) to show in the page. The App Group also holds the Project list, the active Project and tag names.
- `SafariCaptureService` (in `BenchBookCore`) checks every message from the Safari extension before anything is written. Files arrive in base64 chunks into a staging folder, so large PDFs don't need one huge message.
- Schemas are versioned (`BenchBookSchemaV1` to `BenchBookSchemaV8`, `BenchBookMigrationPlan`). `BenchBookSchemaV1` is the model 1.0 shipped with; `BenchBookSchemaV8` is the current one, which adds entry sheets (#56). Add a new schema and stage for each model change; never edit one that has shipped.
- Image notes and PDF markups are both `Markup` records. An image's are notes only, with boxes in fractions of the image from its top-left corner; a PDF's are in page points from the bottom left.
- Code in `Packages/BenchBookKit` builds for macOS and iOS, so it can't use AppKit; CI builds it for iOS on every push. Anything another module uses is `public`, including an explicit `public init` for structs, since Swift's own memberwise initialiser is never public, and `Sendable` on value types, which public types don't get on their own. Its text is looked up in its own module, with `bundle: #bundle` on every `String(localized:)`.
- If the store fails to open, the app shows an error and leaves the store alone. It never deletes or resets it.

Storage, inside `~/Library/Containers/com.jasonvanlint.BenchBook/Data/Library/Application Support/`:

- `BenchBook.store`: the SwiftData store.
- `Library/Originals/<asset-id>.<ext>`: saved files.
- `Library/Thumbnails/<asset-id>.png`: generated previews, safe to delete.
- `Library/Posters/<reference-id>.jpg`: video posters and webpage previews, safe to delete (Refresh Video Details or Refresh Page Preview fetches them again).

The App Group (`952LYY5FW2.com.jasonvanlint.BenchBook`) holds the capture inbox, results for the Safari extension, and the shared Project list and tag names.

### Entitlements

Every part is sandboxed and asks only for what it uses:

| Entitlement | App | Share | Safari | Why |
|---|---|---|---|---|
| `app-sandbox` | ✓ | ✓ | ✓ | Required, and limits each part to its own container. |
| `application-groups` | ✓ | ✓ | ✓ | The extensions leave captures in the shared inbox and read the Project list; the app imports them and writes Safari's results. |
| `network.client` | ✓ | | | Webpage previews and video details. The extensions never go online themselves: Safari downloads files through the browser. |
| `files.user-selected.read-write` | ✓ | | | Files you open or drop, importing and exporting CSV, and backups. |
| `temporary-exception.mach-lookup.global-name` | ✓ | | | Only `…BenchBook-spks` and `…BenchBook-spki`: Sparkle's installer helper, which replaces the app outside the sandbox. |

Nothing else: no camera or microphone (the iPhone camera comes through Continuity Camera), no contacts, location, Apple Events or downloads folder. The hardened runtime is on with no exceptions. Sparkle's `-spks` service also needs `SUEnableInstallerLauncherService` in the app's Info.plist; the `-spki` one is how the installer reports progress back to the app. To see what a build actually has: `codesign -d --entitlements - BenchBook.app` (and each `.appex` in `Contents/PlugIns`); a debug build also shows `get-task-allow`, which lets Xcode attach its debugger.

### Privacy manifests

The app, both extensions and each module of the shared package have a `PrivacyInfo.xcprivacy`. None tracks or collects anything: the library stays on the Mac. They declare the APIs Apple asks for a reason for:

| API | Reason | Where | Why |
|---|---|---|---|
| User defaults | `CA92.1` | App, BenchBookServices | Settings and window positions, read only by the app. |
| User defaults | `1C8F.1` | App, extensions, BenchBookCore | The App Group's defaults: the Project list and tag names the extensions show. |
| File timestamps | `C617.1` | App, extensions, BenchBookCore | Ordering captures in the App Group's inbox and clearing old ones, and old results for Safari. |

The extensions and the app declare what the package code linked into them uses, as well as their own. A new use of one of [these APIs](https://developer.apple.com/documentation/bundleresources/describing-use-of-required-reason-api) needs a line in the manifests of the module and of every target that links it. Sparkle has no manifest of its own; it isn't needed outside the App Store and won't be in the iPhone and iPad app. To check: Product › Archive, then Generate Privacy Report in the Organizer.

### Safety rules

- Link previews read at most 1 MB of a page, 10 MB of an image and 5 MB of a YouTube or Vimeo page, stopping as they go (`WebLoader`). Redirects, preview images, icons and video posters must be public web addresses, so a page can't point BenchBook at something on the local network. A name that resolves to a local address isn't caught; the sandbox still applies.
- Incoming files are checked by content, not name, and capped at 200 MB (`FileInspector`). The capture inbox ignores links and names that climb out of their folder.
- Restore extracts only plain files and folders and checks every file against the manifest, whose paths must stay inside the backup.
- Logs never show file names or paths: error messages are logged as private.

## Settings

BenchBook › Settings… (⌘,):

- **General:** turn off automatic fetching of webpage previews and video details, the only network access BenchBook makes on its own apart from update checks. Refresh on a link still fetches when asked; turning it back on catches up on links saved meanwhile.
- **Updates** (also on General): check for updates automatically, and Check Now.
- **Image viewer and projects** (also on General): open images at Fit to Window or Actual Size; whether note boxes show when an image opens (⌘B still toggles them for that image); and the status new projects start with.
- **Library:** where the library is stored (Show in Finder), how much space saved files, thumbnails and previews use, Clean Up Now (removes files nothing uses, as at launch) and Clear Thumbnails (they're made again when shown).
- **Backup:** Back Up Library… and Restore from Backup… (see below).

## Updates

BenchBook › Check for Updates… uses [Sparkle](https://sparkle-project.org) (`App/AppUpdater.swift`). It reads the feed at `https://jvanlint.github.io/BenchBook-Site/appcast.xml`, kept in the website repository. On the second launch Sparkle asks whether to check automatically, once a day; Settings › General changes that later.

- Every update shows Sparkle's window with the release notes first. Nothing downloads or installs on its own (`SUAllowsAutomaticUpdates` is off).
- The zip and the feed are both signed with an EdDSA key, and Sparkle checks the zip before unpacking it (`SUVerifyUpdateBeforeExtraction`, `SURequireSignedFeed`). The public key is `SUPublicEDKey` in `BenchBook/Info.plist`; the private key is in the release Mac's login keychain only. Losing it means no copy can be updated again, so keep a backup (`generate_keys -x`).
- A check sends only BenchBook's version, in the User-Agent. System profiling is off.
- The app is sandboxed, so Sparkle installs through its Installer XPC service (`SUEnableInstallerLauncherService`). BenchBook already has `network.client`, so the Downloader service isn't used.
- Unit tests don't start the updater. `UpdateSettingsTests` checks the Info.plist settings.

Releasing: `release.sh` makes two files, each signed and notarised: `BenchBook-X.Y.Z.dmg` for people downloading BenchBook (the app and an Applications link to drag it onto) and `BenchBook-X.Y.Z.zip` for Sparkle, which installs updates from the zip. The disk image is made with [dmgbuild](https://github.com/dmgbuild/dmgbuild): `scripts/dmg/background.swift` draws its window background and `scripts/dmg/settings.py` lays out the window. `release.sh --publish` attaches both to a draft release, signs the zip and adds it to `website/appcast.xml` without pushing it. `release.sh --go-live vX.Y.Z` publishes the draft release, checks the zip downloads, then pushes the appcast, which is when copies are offered the update.

## Backup and restore

**Back Up Library…** (Settings › Backup) saves the whole library as one `.benchbookbackup` file: a consistent copy of the database, taken even while BenchBook is open, plus every original file and video poster. A checksum is recorded for each file. Thumbnails are left out, because they're made again when shown. The file is an Apple Archive, so it needs nothing beyond macOS.

**Restore from Backup…** unpacks the backup beside the library and checks every file against its checksum. It refuses a backup with anything changed, missing or extra, or with links. It also confirms this BenchBook can open the backup's database; one from an older version is upgraded as usual. Only then does it ask to replace the library. BenchBook then quits and reopens, and swaps the libraries before the new one opens.

The library you had is moved to a folder beside it, named like `BenchBook Before Restore 2026-11-10 15.30.12`, and listed in Settings › Backup to show in Finder or move to the Trash. If any step of the swap fails, every move is undone and the current library is left as it was.

## Exporting and importing a project

**Project › Export Project…** (or right-click a project) saves one project as a `.benchbookproject` file: its references, notes, tags, build photos, paint list, aftermarket parts, kits and every file they use. Kit prices and paint ownership are left out unless you tick "Include kit prices and paint ownership", so a file is safe to share. The file is a standard ZIP (stored, not compressed) holding `manifest.json`, `library.json` and the files, the same layout the Windows app reads and writes; see [spec/library-format.md](spec/library-format.md#project-file).

**File › Import Project…** adds the project to your library without replacing anything: paints already in your catalogue and tags you already have are used as they are, and a kit another project is building stays there. If the project is already in your library, you choose **Replace** (back to the file's version) or **Keep Both** (a copy named "… Copy"). Each file is checked first, and it all imports in one go or not at all. Choose several files to import them together: one that can't be imported is skipped without undoing the others, and when a project is already there you can also Skip it, or tick "Do this for the rest" to be asked only once.

## Using the Share menu

1. Run BenchBook once from Xcode so macOS registers the extension.
2. If BenchBook doesn't appear in a Share menu, turn it on in System Settings → General → Login Items & Extensions → Sharing.
3. In Safari, use File → Share or the toolbar Share button for a page, or select text and Control-click → Share. In Chrome, use File → Share. In Finder, select files and Share.

## Keyboard

| Shortcut | Action |
|---|---|
| ⌘N | New Project |
| ⌘O | Add files to the selected Project |
| ⇧⌘N | New Note in the selected Project |
| ⌘V | Paste images, files, links or text into the selected Project |
| Return | Open the selected reference (several selected images open side by side) |
| Space | Quick Look the selected reference |
| ⌫ | Delete the selected reference (asks first) |
| ⌘I | Edit selected Project |
| ⌘F | Search every project |
| ⌃⌘T | Edit Tags… for the selected references |
| ⌘1 to ⌘5 | Kits / References / Paint / Aftermarket / Build Photos |
| ⌥⌘E | Entry sheet for the selected project |
| ⌃⌘S | Show or hide sidebar |

In the image viewer:

| Shortcut | Action |
|---|---|
| ⌘D | Draw Box (Esc cancels) |
| ⌘B | Show or hide boxes |
| ⌫ | Delete the selected box (asks first) |
| ⌘= / ⌘− | Zoom in / out (or pinch, a mouse scroll wheel, or ⌘-scroll) |
| ⌘9 / ⌘0 | Zoom to Fit (or middle-click) / Actual Size |
| ⌘[ / ⌘] | Previous / next image (when comparing, in the selected image's place) |
| ⌥⌘I | Show or hide the Notes and Info panel |

When comparing images, the toolbar's zoom, Draw Box and ⌘[ / ⌘] act on the selected image, outlined in the accent colour; click another image to select it.

In the PDF viewer:

| Shortcut | Action |
|---|---|
| ⌘F | Find in the PDF |
| ⌘G / ⇧⌘G | Next / previous match |
| ⌥⌘↓ / ⌥⌘↑ | Next / previous page |
| ⌘= / ⌘− | Zoom in / out |
| ⌘9 / ⌘0 | Zoom to Fit / Actual Size |
| ⌘B | Show or hide markups |
| ⌫ | Delete the selected markup (asks first) |
| Esc | Back to Select, and deselect |
| ⇧⌘E | Export Marked-Up Copy… |
| ⌘[ / ⌘] | Previous / next PDF in the project |
| ⌥⌘I | Show or hide the Markups panel |

## PDF markup

Double-click a PDF to open it in its own window, with page thumbnails in the sidebar.

- **Tools:** choose Note, Highlight or Arrow in the toolbar, with its colour beside it. Click to place a note and type straight away; drag to draw a highlight (hold ⇧ for a straight line) or an arrow. Choose Select to move markups by dragging them.
- **Markups panel:** every markup, numbered and grouped by page, with its text. Highlights and arrows can have text too ("Paint XF-1 here"). Edit text in the panel, or right-click a markup on the page or in the panel to change its colour or delete it.
- **Export:** Export Marked-Up Copy… (in the toolbar, or right-click a PDF in the gallery or search results) saves a new PDF with the markups drawn on each page. Notes show their text on the page; numbered highlights and arrows with text are listed on a Markup Notes page at the end.
- Markups are saved in the library, not in the PDF, and are searchable.

## Paints

Library › Paints is one catalogue shared by every project. Each paint has a brand, range, code, name, type (such as lacquer or water-based acrylic), swatch colour, notes and whether you own it. A paint can also follow a colour standard: a system such as FS 595, RAL, RLM or BS 381C, a code such as 36270, and how closely it matches (no, closest or exact match).

- **Filtering:** the Brand, Range and Type menus in the toolbar show one brand, range or type, with a count for each. Range lists only the chosen brand's ranges. They combine with Owned Only, and the subtitle shows how many paints match. Brands and ranges that differ only in case or spacing count as one.
- **Custom mixes:** Add Mix makes a paint you mix yourself, with a recipe of catalogue paints and how many parts of each (e.g. 3 parts XF-2, 1 part XF-19). A mix counts as owned when you own every paint in its recipe, and a project using it puts the paints you're missing on the Shopping List, "for" the mix. Changes for one project, such as lightening it for a faded finish, go in the Notes column of the project's Paint tab. Mixes aren't included in the paint CSV.
- **Owned:** tick the Owned box in the table, or select several paints and right-click › Mark as Owned or Mark as Not Owned.
- **Shopping List:** Library › Shopping List shows the paints you don't own that a project needs, grouped by brand, with the projects (and what for) under each. Completed projects aren't included. The sidebar shows how many there are. Tick a paint to mark it owned and take it off the list, or right-click › Show in Paints. Export Shopping List… saves it as a plain-text checklist.
- **Editing:** Add Paint adds one paint; double-click a paint to edit it. Delete (or right-click) removes paints, except those still used in a project.
- **Project paint lists:** a project's Paint tab (⌘3) lists the catalogue paints the build needs, with what each one is used for. The header counts paints still to buy (ones you don't own). Removing a paint from a project keeps it in the catalogue.

## Importing and exporting paints

Paints → Import ▸ Add Paint Lists… downloads BenchBook's ready-made lists from the website and adds the ranges you tick (Tamiya Acrylic XF, Mr. Color and so on), with codes, names, types, colour standards and swatches. Paints already in your catalogue are left exactly as they are, and new ones aren't owned. The lists and their manifest, `paint-lists.json`, live in the website repository; its `tools/paint-lists.py` checks them and rebuilds the manifest. A Debug build can read another manifest with `-BenchBookPaintListsURL <url>`.

Paints → Import ▸ Import CSV… reads a CSV file whose first row names the columns. Brand and Code are required; Range, Name, Standard and Standard Code, Match, Type, Colour (`#RRGGBB`), Owned (`yes`, `x`, `1`…) and Notes are optional. A standard can also be one column of text such as `FS 36270` (`FS/RLM`, or `Standard` without a `Standard Code` column), or separate `FS`, `RLM`, `BS`, `RAL` or `ANA` columns; a bare number there gets its prefix (`36270` in an `FS` column becomes `FS 36270`). A row for a paint already in the catalogue (same brand, range and code) updates it, but only from cells with something in them: blank cells and missing columns leave its values unchanged, so a file with just Brand, Range, Code and Owned updates ownership and nothing else. Owned needs an explicit `no`, `false` or `0` to un-own a paint.

Paints → Import ▸ Import from Scalemates… reads a Scalemates paint stash export and marks those paints as owned. A paint already in the catalogue (same brand and code, whatever its range) is only marked owned; any other is added, owned, with its brand and range split from Scalemates' company name ("Vallejo Model Air" → Vallejo, Model Air), its colour, type, and finish, size and Scalemates link in the notes. Owned paints that aren't in the file stay owned.

```csv
Brand,Range,Code,Name,Standard,Standard Code,Match,Type,Colour,Owned
Tamiya,Acrylic XF,XF-54,Dark Sea Grey,BS 381C,640,Closest match,Alcohol-compatible acrylic,#5B6066,yes
Mr. Color,Lacquer,C307,Gray,FS 595,36320,Exact match,Lacquer,#6E7377,
Gunze,Aqueous,H-417,RLM76 Light Blue,RLM,76,,,,
```

Paints → Export CSV… saves the whole catalogue (except mixes) in this format, sorted by brand, range and code, so another BenchBook can import it. Ownership and notes are personal, so they're only included if you tick them in the export sheet.

## Translation

BenchBook is in English, French, German, Italian, Japanese, Simplified Chinese and Spanish. The French follows Apple's conventions: « » quotes, a non-breaking space before ? ! : ; and %, and the same names for things throughout (maquette for kit, photo de montage for build photo, accessoires for aftermarket parts, fiche d'inscription for entry sheet). The other five were translated with the French as a reference and haven't yet been read by a native speaker (#88); each follows Apple's style for its language (du in German, tu in Italian and Spanish, “ ” quotes and full-width punctuation in Japanese and Chinese, „ “ in German). To try a language, choose it as the app's language in the scheme's Run options, or launch with, for example, `-AppleLanguages '(de)'`. The app, both extensions and each module of the shared package have a String Catalog (`Localizable.xcstrings`) listing every string the user sees, which Xcode keeps up to date as you build. If it doesn't, or after editing outside Xcode, build the BenchBook scheme and run:

```sh
.github/scripts/sync-string-catalogs.sh
```

CI fails if a catalog is out of date.

The Safari extension's web code can't use String Catalogs. Its text is in `WebExtension/_locales/<language>/messages.json`, read with `text("name")` in the scripts (`browser.i18n.getMessage`) and `__MSG_name__` in the manifest; each message has a description for translators. The project copies `_locales` as a folder (Apply Once to Folder), so the languages' files don't collide. Simplified Chinese is `zh_CN` there, as web extensions name their folders. `node --test 'WebExtensionTests/*.test.js'` checks that every message the code uses is in each language, that each language has the same ones with the same placeholders, and each language's quotation marks and punctuation. Browsers have no plural rules, so write those messages to read correctly for any count.

When writing text:

- Write whole sentences, with the numbers and names inside them, rather than joining pieces, so a translator can reorder them. Join lists with `.formatted(.list(type: .and))`.
- Write a count as its plural, such as `"\(count) paints"`, and give the catalog entry English forms for one and other (Vary by Plural in Xcode). Many languages have more forms; translators add them. A singular that reads differently, such as "Delete Paint…" for one and "Delete 3 Paints…" for more, can stay a choice in code.
- Add a `comment:` where a translator couldn't tell what a string or its placeholders mean, or write it in the catalog for SwiftUI labels that can't take one. Turn off Xcode's automatic comment generation: its guesses are often wrong, and CI fails on them.
- Text that's stored in the library or written to files the Windows app reads, such as the kit line added to notes and the CSV columns, isn't localised at all, and neither is punctuation shown on its own (`Text(verbatim:)`).

## Testing

```sh
xcodebuild -project BenchBook.xcodeproj -scheme BenchBook -destination 'platform=macOS' test
cd Packages/BenchBookKit && xcodebuild -scheme BenchBookKit-Package -destination 'platform=macOS' test
node --test 'WebExtensionTests/*.test.js'
```

The first runs the app's tests, inside the app. The second runs the shared package's tests, which are most of them: the data model, the services, file formats and capture. They run outside the app and its sandbox, so they must never touch real user folders. `PersistenceController` keeps the store in memory while tests run, and every test that writes uses its own temporary folder. In Xcode, choose the BenchBookKit-Package scheme to run them.

The package's performance tests (tagged `performance`) build a large made-up library in a temporary folder: 50 projects, 5,000 references, 1,000 build photos, 2,000 paints and 300 kits, with small real files. They time search, the paint catalogue, the shopping list, imports, backup, project transfer and an upgrade from 1.0, and fail only if one becomes about ten times slower than on an Apple silicon Mac. Each time is printed and attached to the test results. To open that library in the app, for Instruments, write it out:

```sh
cd Packages/BenchBookKit && TEST_RUNNER_BENCHBOOK_LARGE_LIBRARY=~/Desktop/Large xcodebuild test -scheme BenchBookKit-Package -destination 'platform=macOS' -only-testing:BenchBookKitTests/LargeLibraryExport
```

Copy `Large.store` and `Large Library` into BenchBook's Application Support folder (`~/Library/Containers/com.jasonvanlint.BenchBook/Data/Library/Application Support`), then launch a Debug build with `-BenchBookStoreName Large`.

To check the shared package still builds for iPhone and iPad (CI does this too):

```sh
cd Packages/BenchBookKit && xcodebuild build -scheme BenchBookKit-Package -destination 'generic/platform=iOS'
```

To try the Safari extension from a Debug build, turn on Safari › Settings › Advanced › Show features for web developers, then Develop › Allow Unsigned Extensions (Safari turns this off again when it quits), and tick BenchBook in Safari › Settings › Extensions. Notarised release builds don't need this on Safari 18.4 or later.

To try the app without touching your real library, launch a Debug build with a separate store. This also keeps it out of Share-extension handoff:

```sh
open BenchBook.app --args -BenchBookStoreName BenchBookScratch
```

To see the welcome sheet and the tips again, add `-BenchBookResetOnboarding YES` (Debug builds only). The welcome appears only if that store is empty.

## Project status

Each project is Researching, In Progress, Paused or Completed. New projects start as Researching unless Settings › General chooses another status; projects from before statuses existed are Researching.

- Set it in the project editor, or right-click a project in the sidebar › Status.
- Each sidebar row shows its status as a small symbol.
- The filter button in the Projects header shows one status or All Projects, with a count for each. The choice is remembered.

## Apple Intelligence suggestions

On macOS 27 with Apple Intelligence turned on, an image's details sheet has **Suggest Title and Note**. The on-device model looks at the image, plus any text Vision reads in it (serials, codes, box art), and fills in the title and note for you to review; it can also suggest tags from your existing tags, which you add with a click. Nothing is saved until Save, and Undo Suggestion puts back what was there.

Settings › General › Apple Intelligence can also suggest titles and notes for new images automatically (off by default). That only fills a title or note that's empty, never text you wrote, and doesn't add tags.

Everything runs on the Mac (`SystemLanguageModel`); images aren't sent anywhere. Suggestions describe what's visible and can get specifics such as the variant, unit or serial wrong, so check them. On earlier macOS versions the feature isn't shown; `FoundationModels` is weak-linked, so the app still runs on macOS 15.

## Tags

Tags are shared by every project.

- **Sidebar:** the Tags section lists the ten most used tags (Show More lists all). Click one to see everything with that tag across all projects; typing in the search field narrows it.
- **Tagging:** select tiles in the References grid (⌘-click, ⇧-click, ⌘A), then drag them onto a sidebar tag, or drag a tag onto a tile (dropping on a selected tile tags the whole selection). Right-click › Tags toggles a tag on the selection, and Project › Edit Tags… (⌃⌘T) adds and removes tags by typing.
- **Managing:** Library › Tags lists every tag with its use count and projects. Rename (renaming to an existing name merges the two), set a colour, merge several, delete, or remove unused tags.

In-app drags use private types declared in `BenchBook/Info.plist` (`com.jasonvanlint.benchbook.tag`, `com.jasonvanlint.benchbook.references`), so a dragged tag is never captured as text.

## Aftermarket

Each project's Aftermarket tab (⌘4) lists the parts for that build: name, manufacturer, product number, type, material, scale or the kit it fits, status, product page, an optional picture and notes. Decals are one of the types, not a separate system, and there's no library-wide stash.

- Types (what the part is): Decals, Masks, Wheels, Tracks, Guns and barrels, Ordnance, Cockpit and interior, Seats, Engine, Exhaust, Undercarriage, Figures, Detail set, Conversion, Other.
- Materials (what it's made of): Resin, Photo-etch, 3D printed, Metal, Brass, Plastic, Rubber or vinyl, Other, or none. So resin wheels are Wheels and Resin. Libraries from earlier versions keep their parts: a part that was Resin, Photo-etch, 3D printed or Metal parts becomes Other with that material.
- Statuses: Considering, Ordered, In stash, Using, Used, Not using. The table sorts by status by default, and the header counts parts still being considered or on order. Change a status from the table's menu, or for several parts at once by right-clicking.
- Add Part… opens the editor; double-click a part to edit it. A new part starts with the project's scale.
- A picture can be chosen, dropped (including an image dragged from a browser), or downloaded with Use Image from Product Page, which takes the image the page shows in link previews. Pictures are copied into the library like other originals; they aren't References.
- Deleting a part (Delete key, or right-click) removes its picture too. Parts are included in search.

## Search

The search field in the main window's toolbar (Edit › Find…, ⌘F) searches every project at once: project details, paints (including their colour standards), aftermarket parts, and references' titles, text, notes, tags, file names, links, video channels, descriptions and moments, the notes on boxes drawn on images, and the text of PDF markups. Every word must match, ignoring case, accents and punctuation ("f16" finds "F-16"). Typing part of a tag name suggests it as a token, which limits results to references with that tag. Results are grouped by project; a matching image box, PDF markup or video moment has its own row that opens the image zoomed to the box, the PDF at the markup, or the video at that time. Right-click for Show in Project or Show in Paints.

Searchable text is prepared in memory (`SearchIndex`), and after each save only the records it changed are prepared again. Records can only be read on the main actor, so the first search prepares them a few milliseconds at a time and the window keeps responding. Matching and sorting work on plain values off the main actor, and each keystroke cancels the search before it; the last results stay on screen until the new ones are ready. Text inside PDFs and Markdown files, and text in images, isn't searched yet.

## Webpage previews

After a webpage link is saved, BenchBook reads the page's header for the details sites publish for link previews (Open Graph and Twitter card tags): a preview image, title, site name and description. If there's no preview image it uses the site's icon, shown at its own size; with neither, the tile keeps the globe icon. Only the HTML is read, never the page's scripts, and images are scaled down to 960 pixels before they're stored. Requests identify themselves as BenchBook; sites that refuse automated requests (some forums, Scalemates) simply get no preview. A typed title is kept; a missing title, a bare link or a host name is replaced. Like video details, previews are fetched in the background, retried at launch after network failures, and can be fetched again with Refresh Page Preview (right-click) or Refresh in the details sheet. Site names and descriptions are searchable.

## Video details

After a YouTube or Vimeo link is saved, BenchBook fetches its poster image, title, channel, length, publish date and description from the sites' public pages (oEmbed, plus the YouTube watch page). No account or API key is needed, and the video itself is never downloaded. Saving never waits for this: links saved while offline get their details the next time BenchBook launches, and right-clicking a video offers Refresh Video Details. A title the user typed is kept; a browser page title such as "… - YouTube" is replaced. Video details and webpage previews are the only network access the app makes on its own (`com.apple.security.network.client`), and Settings can turn them off.

## Logs and reporting a problem

To report a problem or suggest something, choose Help › Send Feedback… or email [support@deadfrogstudios.com](mailto:support@deadfrogstudios.com). If you use GitHub, [issues](https://github.com/jvanlint/BenchBook/issues) work too.

BenchBook writes what it does to the macOS log: each backup, verify, restore, library deletion, upgrade, project export and import, CSV import, paint list download, capture from the Share menu or Safari, link preview and update check, with when it started, how long it took, and the error code if it failed. Counts, versions and error codes are visible to anyone reading the log. File names, project names, addresses, notes and error messages are marked private, so macOS shows them as `<private>`.

To send a log with a problem report, run this in Terminal soon after the problem happens, then attach `BenchBook.log` from the desktop:

```sh
log show --last 1h --info --predicate 'subsystem BEGINSWITH "com.jasonvanlint.BenchBook"' > ~/Desktop/BenchBook.log
```

Change `1h` to cover when it happened, such as `1d`. Restores and library deletions finish at the next launch, so cover both launches. The same entries are in the Console app: start streaming, search for `com.jasonvanlint.BenchBook`, then reproduce the problem. Avoid `sudo log collect` unless asked: it gathers every app's log.

| Category | What it covers |
|---|---|
| `backup`, `restore` | Backing up, verifying, preparing and finishing a restore |
| `library` | Deleting the library, and a library that won't open |
| `migration` | The copy before an upgrade, each upgrade step, and opening the library |
| `transfer` | Project export and import |
| `import` | Kit and paint CSVs, Scalemates paints and paint lists |
| `capture` | Drops and the capture inbox, with each capture's id |
| `extension` | The Share and Safari extensions (subsystems `.Share` and `.Safari`), with the same capture id |
| `network` | Link previews and video details |
| `updates` | Sparkle's update checks |

Backup, restore, import and upgrade steps are also signpost intervals, so Instruments' os_signpost track can time them.

If BenchBook crashes, macOS saves a report in `~/Library/Logs/DiagnosticReports` (Console › Crash Reports) named `BenchBook-<date>.ips`; attach that too.

## Licence

BenchBook is released under the [MIT Licence](LICENSE).
