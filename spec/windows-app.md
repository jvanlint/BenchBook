# BenchBook for Windows

## Goal

A native Windows app that does what BenchBook for Mac does, looks and behaves
like a Windows app, and imports and exports the same project files so projects
can move between the two. Each app backs up its own library in its own format.

It follows the same principles as the Mac app:

- Saving something takes seconds and creates no homework. Tags and notes are
  optional.
- References are a visual gallery, not a table.
- The user's files are kept byte-for-byte and never changed.
- Everything stays on the user's PC. No account, no telemetry, no cloud.
- System fonts, colours, icons and standard controls.

Out of scope for the first release: sync between devices, Apple Intelligence
suggestions, and running on anything but Windows. The Mac's iCloud sync
(#109) is Mac-only and isn't planned for Windows; Mac schema 10.0.0, which
prepares for it, changes nothing in project files or format 2 backups.

## Platform

- Windows 11, and Windows 10 22H2 while Microsoft supports it.
- x64 and Arm64.
- Packaged as MSIX, so it has the package identity that the Share target and
  file associations need.

## Technology

| Part | Choice | Why |
|---|---|---|
| Language | C# 13 on .NET 9 (or the current LTS at the start) | Microsoft's main stack for native apps |
| UI | WinUI 3 (Windows App SDK) | Microsoft's current native toolkit, with Fluent design and Mica |
| App structure | MVVM with CommunityToolkit.Mvvm | Microsoft-maintained; keeps logic testable without UI |
| Store | SQLite through Microsoft.Data.Sqlite | Microsoft-maintained; a single file that's easy to back up |
| JSON | System.Text.Json | Built in |
| ZIP | System.IO.Compression | Built in, with ZIP64 support |
| Hashing | System.Security.Cryptography.SHA256 | Built in |
| HTTP | HttpClient | Built in |
| Images | WinUI `Image` and Windows Imaging Component | Built in. JPEG, PNG and WebP decode out of the box. |
| PDF viewing and find | **To decide** (see [Decisions](#decisions-to-make)) | `Windows.Data.Pdf` renders pages but can't find text |
| PDF export | **To decide** | Needs a library that can draw over existing pages |
| Markdown | **To decide** | WinUI has no Markdown view |
| Tests | xUnit | |

Each library marked "to decide" is a new dependency, so it's agreed before work
starts.

### Store

The Windows app keeps its own SQLite store, with ordinary tables that mirror
the tables in [library-format.md](library-format.md): one table per record type,
`TEXT` ids, ISO 8601 dates and foreign keys with the delete rules in
[behaviour.md](behaviour.md#deleting). Its layout is private to the Windows
app. Only `library.json` is shared.

- Write-ahead logging on, foreign keys on.
- Schema changes are numbered migrations that run at launch. Back up the store
  file before running one.
- If the store can't be opened, never delete or recreate it. Show what went
  wrong, with "Show Library in Explorer", as the Mac does.

## Screens

The layout follows the Mac app, using Windows controls. Features added to
the Mac since 1.0 are listed in [changes.md](changes.md).

```text
┌───────────────────────────────────────────────────────────────┐
│ BenchBook                      [ Search everything…    ]  ─ □ ×│
├──────────────┬────────────────────────────────────────────────┤
│ Projects   ▾ │  F-16CJ 50th Anniversary                       │
│  F-16CJ      │  Tamiya · 1:48 · F-16CJ Block 50   [Edit]      │
│  Spitfire    │  ┌Kits┬References┬Paint┬Aftermarket┬Build Photos┐│
│  …           │  [All types ▾] [cockpit ×] [decals ×]  [+ Add] │
│              │  ┌────┐ ┌────┐ ┌────┐ ┌────┐                   │
│ Kits         │  │    │ │    │ │    │ │    │                   │
│ Paints       │  │    │ │    │ │    │ │    │                   │
│ Shopping List│  └────┘ └────┘ └────┘ └────┘                   │
│ Tags         │                                                │
│  cockpit     │                                                │
│  decals      │                                                │
│ ⚙ Settings   │                                                │
└──────────────┴────────────────────────────────────────────────┘
```

| Mac | Windows |
|---|---|
| Sidebar (`NavigationSplitView`) | `NavigationView` in left mode: Favourites (only when a project is one), projects with a status filter and a sort (Name, Date Created, Last Updated, Status: Researching, In Progress, Paused, then Completed, each in name order), Kits, Aftermarket, Paints, Shopping List, Tags, and Settings at the foot. Each project item is a custom template: the project photo or monogram, the name and summary, and the status tag, as in screens.md › Sidebar. |
| Project tabs | `SelectorBar` or `TabView` without close buttons: References, Paint, Aftermarket, Build Photos |
| Reference grid, Build Photos grid | `ItemsView` or `GridView` with tiles, multiple selection, a selection rectangle and keyboard navigation. Build Photos groups tiles under headers (Completed, then one per day). |
| References Sort menu, View › Sort By (#116) | A `DropDownButton` at the end of the filter bar with a `MenuFlyout` of `RadioMenuFlyoutItem`s: Name, Date Added, Custom Order, then Ascending and Descending. Reordering: the grid's `CanReorderItems` isn't enough with filters or a selection, so handle `DragItemsStarting` and `Drop` on each tile, landing before or after it by which half the pointer is over, and add Move to Start / Move to End to the tile's right-click menu. Store `referenceSort`, `referenceSortAscending` and `sortIndex` as columns (a numbered migration, all nullable). See behaviour.md › Sorting references. |
| Checklist panel (#120) | A pane on the right of the project page (a `SplitView` with the pane on the right, or a `Grid` column), shown and hidden with a toggle button on the command bar showing the number still to do, and Ctrl+Shift+K. Items in a `ListView` with `CanReorderItems`, each a `CheckBox` and an editable `TextBox`; an "Add an Item" `TextBox` at the foot and a Hide Ticked `CheckBox`. Store `checklistItems` as a table (a numbered migration). See behaviour.md › Checklist. |
| Aftermarket catalogue (#119) | A Library item between Kits and Paints, built like the Kits catalogue, with the same CSV import. Store `aftermarketItems` with an optional `projectId` and the kit fields, and convert old rows in a numbered migration as in behaviour.md › Aftermarket › Upgrading from schema 12. |
| Kits, Aftermarket and Paints tables (`Table`) | `ListView` with column headers: sortable columns, multiple selection, and columns the user can hide. A data grid package would be a new dependency, so discuss it first. |
| Notes column in the Kits, Aftermarket and Paints tables | A `TextBlock` with the note's first non-empty line, plus "…" when more lines follow, `MaxLines="1"` and `TextTrimming="CharacterEllipsis"`, in the secondary text colour, with `ToolTipService.ToolTip` set to the whole note. Not sortable. Hideable like the other columns; in Paints every column can be hidden except Brand and Name. See screens.md › Kits catalogue, Paints catalogue, Aftermarket catalogue. |
| Import from Photos | Add Photos only: Windows has no shared photo library to pick from. Explorer drops and the Photos app's Share work as they do for references. |
| Sheets (editors) | `ContentDialog`, or a side pane for longer editors |
| Image viewer, PDF viewer, Compare | Separate windows that remember their size and position |
| Toolbar | `CommandBar` |
| Status bar (#105) | A slim `Grid` or `StackPanel` along the bottom of the project page, on the layer fill with a top divider: the tab's status in secondary caption text on the left, and on References and Build Photos a `Slider` for thumbnail size on the right (140–240, kept per tab in local settings). A `ProgressRing` and "Fetching 4 previews…" while link details are fetched. See screens.md › Main window, Status bar. |
| Menu bar | No menu bar. Commands live on the command bar, in right-click menus, and as keyboard shortcuts. |
| Project menu › Add to Favourites / Remove from Favourites | In the project item's right-click menu, under Favourites or Projects. A favourite is listed only under Favourites, sorted as Projects is; the status filter doesn't hide it. Store it as a `favorite` column (a numbered migration, default false). Format 2 backups write `projects.favorite` and restoring reads it; project files never carry it. See library-format.md › projects. |
| Quick Look | Open in the default app, or the built-in viewer |
| Show in Finder | Show in Explorer |
| Move to Trash | Move to the Recycle Bin |
| Settings window | Settings page in the sidebar |

### Keyboard

Mac shortcuts map ⌘ to Ctrl, with Windows conventions where they differ:

| Action | Windows |
|---|---|
| New project | Ctrl+N |
| New note | Ctrl+Shift+N |
| Add files | Ctrl+O |
| Find | Ctrl+F (also F3 for next match in the PDF viewer) |
| Edit project | Ctrl+I |
| Edit tags | Ctrl+T |
| Kits / References / Paint / Aftermarket / Build Photos | Ctrl+1 / Ctrl+2 / Ctrl+3 / Ctrl+4 / Ctrl+5 |
| Delete | Delete, with confirmation |
| Previous / next image or PDF | Ctrl+[ / Ctrl+] |
| Show or hide boxes and markups | Ctrl+B |
| Draw a box | Ctrl+D |
| Zoom in / out / to fit / actual size | Ctrl+= / Ctrl+- / Ctrl+9 / Ctrl+0 |
| Notes panel | Ctrl+Alt+I |
| Export marked-up copy | Ctrl+Shift+E |
| Previous / next PDF page | Page Up / Page Down |

## Capture

| Mac | Windows |
|---|---|
| Drag and drop | Drag and drop from Explorer and browsers: files, images, links and text |
| Paste | Ctrl+V: files, images from the clipboard, links and text |
| Add Files | File open dialog |
| Share menu extension | Share target: the app appears in the Windows share sheet for links, text and files, with a small window to pick the project, tags and a note |
| Safari text highlights | A browser extension for Edge and Chrome ("Save selection to BenchBook"), in a later phase |

Images pasted or dragged as bitmaps with no file are saved as PNG.

Like the Mac's Share extension, the Share target writes an envelope (the items,
project id, tags and note) to an inbox folder under the app's data folder, and
the running app imports it. This keeps one import path. If the app isn't
running, the envelope waits until it starts.

## Viewers

- **Image viewer**: the original file, not the thumbnail. Smooth zoom and pan
  (`ScrollViewer`), fit and actual size, note boxes drawn on a canvas over the
  image, a notes panel and an info panel (dimensions, megapixels, colour
  profile, camera data).
- **PDF viewer**: page thumbnails, zoom, find, and the note, highlight and arrow
  tools, with markups drawn on a layer over each page and never written into
  the file. Mind the coordinate flip in
  [library-format.md](library-format.md#markups).
- **Markdown**: rendered read-only, with links opening in the browser.
- **Notes**: notes show their Markdown, inline and blocks (behaviour.md ›
  Markdown in notes). WinUI has nothing built in for it: parse with Markdig
  (with its pipe tables and task lists on) and draw the blocks as the Mac
  does: headings, lists, task boxes, quotes, code blocks, tables and rules in
  a `StackPanel` of `RichTextBlock`s, with a `Grid` for a table. Short places
  (the Notes column, tiles) and plain text use the formatted lines the spec
  describes. The Notes editor is a `TextBox` and that view side by side, with
  the same two toolbar groups.
- **Printing notes (#131)**: Print… (Ctrl+P) in the Notes editor and the Note
  editor prints the formatted note, not its Markdown (behaviour.md ›
  Markdown in notes › Printing). Lay the header and the blocks out on pages
  yourself, breaking between blocks and list items, in light colours, and
  print with `PrintManager` and `PrintDocument` (its preview pages are the
  same pages); Microsoft Print to PDF gives Save as PDF.
- **Scrolling together**: in Split, the Preview's `ScrollViewer` follows the
  Markdown `TextBox`'s: take its `ScrollViewer` from the template (or
  `VisualTreeHelper`), and on `ViewChanged` scroll the Preview with
  `ChangeView` to the same fraction of its `ScrollableHeight`. One way only:
  the Preview doesn't move the Markdown.
- **Numbered lists**: the numbers right-aligned in a column as wide as the
  list's widest number.
- **Compare**: two to four images, row or grid, each zoomable. Build photos
  open in the image viewer and Compare as references do.
- **Thumbnails**: images scaled down with Windows Imaging Component; PDFs from
  page 1. Saved to `Thumbnails`, 480 px at most, PNG.

### HEIC

Windows only decodes HEIC with Microsoft's HEIF and HEVC extensions, and the
HEVC one is paid. The app must still accept, store and back up HEIC files. When
it can't decode one, the tile shows a file icon with "HEIC preview needs the
HEIF Image Extensions from the Microsoft Store", and "Open in Default App" still
works.

### AVIF

AVIF is accepted like HEIC (behaviour.md › Files references accept). Windows
decodes it with Microsoft's free AV1 Video Extension, which Windows 11
usually has. The app must still accept, store and back up AVIF files. When
it can't decode one, the tile shows a file icon with "AVIF preview needs the
AV1 Video Extension from the Microsoft Store", and "Open in Default App" still
works.

## Distribution and updates

- Today: an unsigned zip on GitHub Releases, one for x64 and one for Arm64,
  with SHA256SUMS.txt. The user unzips it and runs BenchBook.exe; the library
  lives in `%LOCALAPPDATA%\BenchBook`, apart from the app folder.
- **Updates use NetSparkleUpdater** (decided), the .NET counterpart of the
  Mac's Sparkle, so both apps behave as [Updates](behaviour.md#updates)
  describes:
  - Two feeds on the website, next to the Mac's `appcast.xml`:
    `appcast-windows-x64.xml` and `appcast-windows-arm64.xml`. Each item has
    the version, the release notes and the zip's download URL on GitHub
    Releases.
  - Feeds and zips are signed with Ed25519. Windows has its own key pair, not
    the Mac's: the public key is built into the app and the private key is kept
    out of the repo (a GitHub Actions secret for the release build).
  - The release build writes and signs both feeds; publishing the release and
    pushing the feeds is the go-live step, as on the Mac.
  - The update window shows release notes with Install Update, Remind Me Later
    and Skip This Version. Install Update downloads the zip, checks its
    signature, and hands over to a small updater that waits for BenchBook to
    close, replaces the app folder, and starts the new version.
  - The once-a-day check is off until the user agrees on the second launch,
    and sends only the version number.
- Signing comes later. Until it does, SmartScreen may warn on the first run of
  each new version. Azure Trusted Signing is the cheapest trusted
  certificate; a self-signed package makes users install a certificate, which
  isn't acceptable. Once signed, an MSIX package through the Microsoft Store
  (which handles installs and updates itself) can be added alongside the
  zip.
- Version numbers match the Mac app's (1.x.y) when the two can import each
  other's project files. The build number counts commits, as on the Mac.

## Testing

- **Unit tests** for every rule in [behaviour.md](behaviour.md): names and
  identity keys, file checks, CSV import and export, timestamp parsing, video
  and page parsing, search folding, markup geometry and the shopping list.
- **Shared test cases** for the rules marked "stored": a JSON file of inputs and
  expected outputs, kept in `spec/`, that both apps' tests read.
- **Format fixtures**: a project file and a format 2 backup for each schema
  version, made by the Mac app from made-up data, with an `expected.json`
  for each listing every record. Both apps' tests read them. See
  [fixtures/format/README.md](fixtures/format/README.md).
- **Manual checks** on Windows 11 x64 and Arm64. They need a Windows PC or
  Windows 11 in a virtual machine. Code written on the Mac can't be run or
  tested there.

## Phases

1. **Format first, on the Mac.** The shared test cases and the format
   fixtures (done). The Mac doesn't back up in format 2: projects, not
   libraries, move between platforms.
2. **Foundation.** The Windows project, store and migrations, the library
   folder, format 2 restore and backup, Settings, and Clean Up.
3. **Core.** Projects with status; references: capture by drop, paste and Add
   Files; the gallery with filters; notes; tags and the tag manager; moving and
   copying; search; link details and posters.
4. **Kits, paint, parts and build photos.** The Kits catalogue with Scalemates
   and BenchBook CSV import and export, kits in projects, the paint catalogue with CSV import and
   export, project paints, the shopping list, the Aftermarket catalogue, and build
   photos with export that leaves out location data.
5. **Viewers.** Image viewer with notes, Compare, Markdown, and the PDF viewer
   with markups and marked-up export.
6. **Getting things in.** The Share target and the browser extension.
7. **Release.** Signing, Store listing, website download link, and a Windows
   section in the README.

Phases 2 to 4 make a useful first version for testers. A beta can ship after
phase 5.

## Decisions to make

1. **PDF library.** Candidates:
   - PDFium, through a .NET wrapper (BSD/Apache licensed): rendering, text
     search and page drawing in one library. It's native code, so it needs
     x64 and Arm64 builds.
   - `Windows.Data.Pdf` for rendering, plus PDFsharp (MIT) for export. This
     has no text search, so it doesn't cover Find.
   - A paid SDK such as Nutrient or Syncfusion: complete and supported, but it
     costs money, has licence terms, and is more than BenchBook needs.

   The recommendation is PDFium, if a maintained wrapper with Arm64 builds can
   be found.
2. **Markdown rendering**: the Windows Community Toolkit's Markdown control,
   or WebView2 with a small renderer.
3. ~~**Mac ZIP writing**~~ Decided (#12): a small built-in writer on the Mac
   that stores entries without compression; both apps read stored and Deflate
   entries. See [Project file](library-format.md#project-file).
4. ~~**Store or direct download**~~ Direct download for now, updated with
   NetSparkleUpdater (see [Distribution and updates](#distribution-and-updates)).
   The Store can follow once the app is signed.
5. **Repository**: a separate `BenchBook-Windows` repo that links back to this
   spec, or a `windows/` folder here. A folder here keeps the spec and both apps
   in one place. A separate repo keeps each history focused.
6. **Demand.** Gauge interest before phase 2, for example with a "BenchBook for
   Windows?" link on the website pointing to an issue people can vote on.
