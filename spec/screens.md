# Screens

What each screen shows, what it does, and what it says. The screenshots are
from BenchBook for Mac. They show the layout and content, not the look: the
Windows app uses Windows controls (see
[windows-app.md](windows-app.md#screens)).

Each section names the Swift file that builds the screen. When this page
doesn't answer a question, such as the exact wording of a rare error, that
file is the reference. The repo is public.

Wording: keep the meaning and tone of every message. Change it only where
Windows has its own words, such as Explorer for Finder, Recycle Bin for Trash,
and Ctrl for ⌘. The Mac uses British English ("colour"), and so does Windows.

Counts: use the singular for one ("1 reference", "1 note", "1 part").

Notes fields: a field for notes of several lines sits in its own section,
headed Notes (or Note), and spans the full width with its text starting at
the leading edge, never in a label's value column. Shown read-only, as in the
image viewer's Info, the notes go under their label, not beside it. Notes
show their Markdown formatted (behaviour.md › Markdown in notes).

Notes in an editor (projects, kits, parts, paints and a reference's Note) are
a **notes field**: the notes formatted, at most 12 lines and selectable, or
"No notes" in tertiary text; then a button, Add Notes… when there are none or
Edit Notes… when there are, that opens the Notes editor as a sheet over the
editor.

## Main window

![Main window](screens/main.png)

`Views/ContentView.swift`, `Views/ProjectSidebar.swift`, `Views/ProjectWorkspaceView.swift`

**Sidebar**, from top:

- **Favourites**: only when at least one project is a favourite. Favourite
  projects, in rows like those under Projects, sorted as Projects is sorted.
  The status filter doesn't apply: a favourite always shows here. A favourite
  isn't listed again under Projects, so each project has one row.
- **Projects**: each row starts with the project photo, a 40-point square
  with 6-point corners; without a photo, the square is grey with a short
  monogram (letters only: the first two, so "AH" for AH-64E and "BI" for
  Bismarck; one letter and a number: the letter and up to two digits, so
  "F18" for F-18E Super Hornet; a plain word and another word: their first
  letters, so "SM" for Spitfire Mk IX). Beside it, the project's name in
  semibold, with its summary underneath ("Tamiya · 1:48 · F-16CJ Block 50",
  or "2 kits · Normandy"). The status is a small tag on the name's line, at
  the right: its name ("In Progress") in a status colour on a light tint of
  that colour (Researching slate blue, In Progress kraft brown, Paused grey,
  Completed green; lighter in dark mode). In a selected row with the
  accent colour, the tag is white. A filter button in the header shows one status
  ("Projects · In Progress") or all of them, and below that, Sort By: Name,
  Date Created, Last Updated, Status. If no project has that status: "No In Progress
  Projects", with "Show All Projects". Projects with it that are favourites
  are under Favourites.
- **Library**: Kits (a box icon), Aftermarket (a puzzle piece), Paints,
  Shopping List (with the number of paints, kits and parts to buy), Tags.
- **Tags**: the ten most used tags with their colour and count, then
  "Show More (6)" or "Show Less".
- A + button above the list adds a project.

Right-click a project, under Favourites or Projects: Edit Project…, Status ▸,
Add to Favourites (Remove from Favourites for a favourite), Entry Sheet…,
Export Project…, Delete Project…. The Project menu has Add to Favourites or
Remove from Favourites for the project shown. Right-click a tag:
Show Tagged Items, Rename…, Colour, Manage Tags…, Delete Tag….

**Dragging onto the sidebar**:

- Files, links or text dropped on a project are added to it, without selecting it.
- References dragged from the grid onto another project move there. Holding
  Option copies them instead. Windows: hold Ctrl to copy, as in Explorer.
- References or build photos dragged onto a tag get that tag. A tag dragged
  onto references or build photos in their grid tags them.

**Project header**: the project photo, if one is set (a small thumbnail that
opens it), then name and summary, then the Kits / References / Paint /
Aftermarket / Build Photos switch (⌘1–⌘5), then Add Files, New Note, Entry
Sheet (only once the project has one), Edit Project and Checklist buttons,
then the search field ("Search All Projects"). The Checklist button shows how
many items are still to do as a small badge. In Build Photos, Add Files and New Note
are replaced by Add Photos, Import from Photos and Take Photo with iPhone. A
project opens on
References.

**Checklist panel** (#120, `Views/ChecklistPanel.swift`): an inspector on the
right of the project window, 240 to 440 points wide (280 at first), that stays
open across the tabs. Shown and hidden with the Checklist button and View ›
Show Checklist / Hide Checklist (⇧⌘K). Each item is a tick box and its text,
edited in place; ticked items are struck through and dimmed. Right-click:
Tick (or Untick), Delete. At the foot, an "Add an Item" field, then a Hide
Ticked checkbox and "3 of 7 done". Empty: "No Items. Things to check or do
for this project, such as researching paint or aftermarket." With everything
ticked and hidden: "All Done. Every item is ticked. Turn off Hide Ticked to
see them." Windows: a pane on the right of the project page, with a toggle
button on its command bar. See behaviour.md › Checklist.

**Status bar** (#105, `Views/WorkspaceStatusBar.swift`): a 28-point bar along
the bottom of every project tab, as in Finder, in small secondary text on the
bar material with a hairline above. It's always there, an empty tab included
("0 kits"). On the left, what the tab shows, parts joined by " · ":

| Tab | Status |
|---|---|
| Kits | "2 kits · 1 not owned" |
| References | "25 references", or "8 of 25" while filtered |
| Paint | "4 paints · 2 to buy · 1 colour without paint" ("to buy" in orange) |
| Aftermarket | "3 parts · 1 not owned" |
| Build Photos | "14 build photos" |

With anything selected, "· 3 selected" follows. Parts that would be zero are
left out, except the first count. While link details are being fetched for
the project's references, a small spinner and "Fetching 4 previews…" replace
the status. On References and Build Photos, a thumbnail size slider sits on
the right (small and large photo symbols either side, help "Thumbnail Size"):
tiles 140 to 240 points wide, 180 by default, each tab remembering its own on
this computer (not library data). Tiles stretch up to 1.45 times that to fill
a row, and the picture's height follows (140 at 180).

Only information goes in the bar. Add buttons, filters and sorting stay at the
top, and anything that needs an answer stays an alert.

**Empty states**:

- An empty library (no projects, kits or paints): "Get Started. Start a
  project for a build you're researching, or begin with the kits in your
  stash or the paints on your rack." with New Project, Add Kits and Add
  Paints. See [Getting started](behaviour.md#getting-started).
- No projects, but kits or paints: "No Projects. Create a project for each build to keep its
  references, paint and aftermarket parts together." with New Project.
- No project selected: "No Project Selected. Select a project in the sidebar."
- A tag that no longer exists: "Tag Not Found. This tag may have been deleted
  or merged."

**Deleting a project** asks "Delete “F-16C”?", then "Its 12 references,
3 image notes and 5 build photos will be deleted. Its kits and aftermarket
parts stay in your catalogues, not in a project. Paints in your catalogue
and your tags are kept. This can't be undone." The middle sentence names
only kits or only parts when the project has just one kind, and is left out
when it has neither. For an empty project: "The project is empty. …"

## References tab

`Views/ReferencesView.swift`, `Views/ReferenceTile.swift`, `Views/ReferenceFilterBar.swift`

![Selecting references](screens/selection.png)

**Filter bar**: a Type menu ("All Types (18)", "Images (12)", "PDFs (2)", …)
and a chip for every tag used in the project. Clicking a chip filters by it,
and clicking again stops. When filtered, Clear; how many match is in the
status bar ("6 of 18"). At the end, the **Sort menu** (#116), labelled with
the sort and an up-and-down arrows icon ("Date Added"): Name, Date Added,
Custom Order, then Ascending and Descending (greyed out for Custom Order),
each chosen one ticked. View › Sort By has the same items, while the
References tab is showing. See behaviour.md › Sorting references.

**Tiles**, in the project's sort (newest first until another is chosen).
Drag tiles between others to rearrange them: a line in the gap shows where
they'll land. A tile's right-click menu has Move to Start and Move to End,
which VoiceOver also offers as actions.

- A picture fills the top: the image's thumbnail, a PDF's first page, a video's
  poster, a webpage's preview (or its icon at its own size, centred), or the
  start of a note's or snippet's text on a grey card.
- Under it: the title, then the kind with details ("Image · 5 notes",
  "PDF · 4 markups", "Video · 3 moments", "Webpage · JetPhotos"), then tag
  chips. A video shows its moment count when it has moments, else its
  channel.
- Selection: click, Ctrl+click to add or remove, Shift+click for a range, a
  drag across empty space for a rectangle, Ctrl+A for all.

**Opening** (double-click or Enter):

| Kind | Opens |
|---|---|
| Image | The image viewer. With several images selected (two to four), Compare. |
| PDF | The PDF viewer |
| Markdown | A preview (Quick Look on the Mac) |
| Webpage | The page in the browser |
| Video | The video in the browser, at its first moment if it has one |
| Text snippet, note | The details or note editor |

Space previews a file, as Quick Look does in Finder.

**Right-click menu** for one reference:

- Open, Quick Look, Open in Default App
- Export Marked-Up Copy… (PDFs)
- Open at 1:23, for each video moment
- Open Source Page
- Add Videos from Playlist… (a link whose address has a YouTube playlist)
- Edit Details… (or Edit Note…), Edit Tags…
- Set as Project Photo, or Remove as Project Photo (images with a saved
  file); the project photo's tile has a star in its top-right corner, as in
  Build Photos
- Refresh Page Preview or Refresh Video Details
- Tags ▸ (the library's tags, ticked when on), Filter by Tag ▸
- Show Only Images (or the kind's plural)
- Move to Project ▸, Copy to Project ▸ (the other projects)
- Add to Entry Sheet (images)
- Open Side by Side (images), Delete…

For several: Edit Tags…, Move to Project ▸, Copy to Project ▸, Add 3 Images
to Entry Sheet (counting only the images), Open Side by Side (two to four
images), Delete 3 References….

**After moving or copying**, a notice at the bottom: "Moved 3 references to
F-16C.", with "Show F-16C". If some were already there: "F-16C already has 2 of
these files, so they were left as they are."

**Deleting** asks "Delete “Main Gear and Bay”?" (or "Delete 3 References?"),
then "This removes the reference and its saved copy from BenchBook. This can't
be undone."

**Empty states**: "No References. Drag images, PDFs, Markdown files, links or
text here, paste them, or use the Share menu in your browser and choose
BenchBook. You can also write your own notes." with Add Files… and New Note….
When filters hide everything: "No Matching References. No references in this
project match the type and tags you've chosen." with Clear Filters.

![A project with no references](screens/references-empty.png)

## Reference details

`Views/ReferenceDetailsView.swift`

A dialog for any reference except notes, in sections, top to bottom:

- **Reference Details**: Title (its placeholder is the fallback title) and Tags
  ("Separate tags with commas").
- **Note**: a notes field (see above), Reference Note in the Notes editor.
- **Text** (snippets): the captured text, selectable, as it was captured.
- **Video** (video links), with a Refresh button in the header ("Fetch the
  video's details and poster again"), or a spinner while fetching: the poster,
  Channel (a link when there's a channel URL), Length, Published (date only),
  and Description, collapsed. Before the first fetch: "Video details haven't
  been fetched yet. BenchBook tries again when it's online."
- **Webpage** (webpages), with Refresh ("Fetch the page's preview image and
  details again"): the preview image (64 pt with rounded corners when it's an
  icon), Site, and the description. Before the first fetch: "The page's
  preview hasn't been fetched yet. BenchBook tries again when it's online." If
  the page offered nothing: "This page doesn't offer a preview."
- **Moments** (every video), with Add Moment… in the header ("Add a moment
  at a time in the video"). With none: "Add a moment for each part of the
  video you'll want again, such as where the cockpit is painted." Each moment,
  sorted by time, is a row: its time as a link that opens the video there
  (monospaced digits, "Open the video at 1:23"), then its title and, below in
  secondary text, its note; and a ⋯ menu ("Edit or delete this moment") with
  Edit Moment… and Delete Moment…, which right-clicking the row also shows.
  Delete asks "Delete the moment at 1:23?", "Its title and note are deleted
  too. This can't be undone.", with Delete. Moment changes save straight away;
  the sheet's Cancel doesn't undo them. When the description has chapters
  that would make new moments (behaviour.md › Video links › Chapters), the
  section starts with "The description lists 7 chapters that aren't moments
  yet." (1: "…1 chapter that isn't a moment yet.") and Add as Moments ("Add a
  moment, with its title, for each chapter in the description"), in place of
  the empty hint.
- **Moment editor** (a sheet over the details): "New Moment" or "Edit
  Moment" as the section header; Time (placeholder 1:23) and Title
  (placeholder Optional); a footer "Minutes and seconds, such as 12:34, or
  hours too, such as 1:02:03." which an error replaces, in red; a Note section
  (full width, 3–6 lines). Cancel, and Add (new) or Save, disabled while Time
  is empty. Rules in behaviour.md › Video links.
- **Information**, each row only when there's a value: Type, Added (date and
  time), Source (a link showing the site's host), Original File (a link to the
  web address the file came from, showing the last part of the address), File
  Name (the name the file had when it was added), Size, and Dimensions
  ("1200 × 819").
- Cancel and Save. A save error shows "Couldn't Save Reference".

The Mac also has "Suggest Title and Note" (Apple Intelligence) for images,
which fills the title and note, offers suggested tags as buttons, and can be
undone. The Windows app leaves all of this out.

![Reference Details for an image](screens/reference-details.png)

![Reference Details for a video link](screens/reference-details-video.png)

## Note editor

`Views/NoteEditorView.swift`

"New Note" or "Edit Note": "Title (optional)", the Markdown toolbar and panes
of the Notes editor below (with Print… after Edit, Split, Preview), in a box with a hairline border ("Write your
note…", focused when the note is new), and "Tags, separated with commas". The
sheet is 720 × 440 at least, 900 × 600 to start with. The
buttons are Cancel and Add Note (Save when editing), and Add Note stays disabled
until there's a title or some text. If the save still fails for that reason,
"Couldn't Save Note" says "Write a title or some text for the note."

![New Note](screens/note-editor.png)

## Notes editor

`Views/Components/MarkdownNotesEditor.swift`

![Notes editor](screens/notes-editor.png)

A sheet for writing notes in Markdown (behaviour.md › Markdown in notes),
opened by a notes field's Add Notes… or Edit Notes…. At least 720 × 440,
1000 × 640 to start with.

- **Header**: what the notes belong to (the project's name, the kit's name,
  the part's name, the paint's code and name, or the reference's title;
  "New Project", "New Kit", "New Part" or "New Paint" before it has one) in
  bold, and below it, in secondary text, Project Notes, Kit Notes, Part Notes,
  Paint Notes or Reference Note. Then the toolbar: Bold, Italic,
  Strikethrough, Inline Code and Link as one group of icon buttons, each with
  its name as a tooltip and its shortcut; then a second group: Heading (a
  menu: Heading 1, Heading 2, Heading 3), Bulleted List, Numbered List, Task
  List, Quote, Code Block, Table and Horizontal Rule (behaviour.md › Markdown
  in notes). Both groups are dimmed in Preview. On the right, a segmented
  Edit, Split, Preview, then Print… (a printer icon, ⌘P, the tooltip "Print
  the note as the preview shows it"; dimmed when the notes are empty; see
  behaviour.md › Markdown in notes › Printing).
- **Panes**: Split shows the Markdown on the left and the formatted note on
  the right, each half the width with a divider between; Edit shows only the
  Markdown, Preview only the formatted note. Each pane has a small caption,
  Markdown or Preview. The Markdown pane is a monospaced text area on the
  text background ("Write your notes…" when empty). The Preview pane, on the
  control background, scrolls, its text is selectable and its links open in
  the browser; when the notes are empty it says "Nothing to preview" in
  tertiary text. It follows the typing, and in Split it scrolls with the
  Markdown (behaviour.md › Markdown in notes › Scrolling together).
- The choice of Edit, Split or Preview is remembered, for this sheet and the
  Note editor alike (Split at first).
- **Footer**: the Markdown codes as a reminder, `# heading   **bold**
  *italic*   ~~strike~~   `code`   [link](url)   - list   1. list   - [ ] task
  > quote`, monospaced, small and secondary, not translated; then Cancel (Esc) and Save (⌘S, the prominent button).
  Return starts a new line. Save puts the text into the editor underneath,
  which still needs its own Save; Cancel leaves the notes as they were.

## Project editor

`Views/ProjectEditorView.swift`

"New Project" or "Edit Project": Name ("Required"), Subject ("e.g. F-16CJ
Block 50"), Markings Scheme ("Optional"), Status (a menu of the status
names, without icons), and Notes (a notes field, see above). The default status for new
projects is set in Settings.

A new project also has **Kits**: the chosen kits (picture, name, then brand,
scale and number, and a remove button), then Add from Kits… and New Kit….
Footer: "New kits go into your Kits catalogue straight away, even if you
cancel." New Project from Kit… (on the Kits screen) opens this sheet named
after the kit, with the kit chosen. An existing project changes its kits in
its Kits tab. Create (or Save) stays disabled until there's a
name: "Enter a name to save the project."

![Edit Project](screens/project-editor.png)

## Edit tags

`Views/Tags/ReferenceTagsSheet.swift`

"Tags for “Main Gear and Bay”" or "Tags for 3 References": the tags on them as
chips with remove buttons, an "Add Tags" field ("Type tags, separated with
commas, then press Return"), and "Add an existing tag" listing the library's
tags. With several references, a tag on only some of them shows as partly on:
"On some of these references. Click to add it to all of them." Existing tags
show in their colours. Each add or remove is saved straight away. Done (also
Escape) adds anything still typed in the field, then closes. Errors show
"Couldn't Change Tags".

![Edit Tags](screens/edit-tags.png)

## Paint tab

`Views/Paint/ProjectPaintView.swift`

![A project's Paint tab](screens/paints.png)

A table, in this order: Swatch, Paint (name, with range and standard
underneath), Standard (a menu of None and the standard systems, for the colour
in the painting guide), Code (the guide colour's code, shown only when a system
is chosen, with the system's prompt such as "e.g. 36270"), Used For, Notes
("e.g. lightened 20%"; "Changes for this project only, such as a lighter mix
for faded paint"), and Owned (a tick box: "You own this paint" or "You don't
own this paint yet"). A mix's Owned box can't be ticked; its help says whether
you own every paint in its recipe, or which you don't.

Add Colour… and Add Paint… are on the right of the line above it. The status
bar reads "4 paints · 2 to buy · 1 colour without paint". "To buy" counts
paints you don't own, including those in a chosen mix's recipe, not the mix.
"To buy" is orange and appears only when it's more than zero, with the
Shopping List tip pointing at it. So does "without paint". Counts use the
singular for one.

- **Add Colour…** asks for a Standard (a menu, starting on FS 595, each item
  with its subjects as a hint), a Code (the system's prompt, e.g. "e.g.
  36270") and Used For ("e.g. upper
  surfaces"), with Cancel and Add Colour. Add Colour is disabled until there's
  a code.
- A colour with no paint has an empty, dashed swatch, a "Choose Paint…" button
  in the Paint column ("Choose a paint from your catalogue for this colour"),
  and no Owned tick box.
- **Add Paint…** opens the paint picker.
- Standard is changed from its menu, and Code ("e.g. 36270"), Used For
  ("e.g. upper surfaces") and Notes are edited in place. Choosing None clears the code.
- Right-click: Choose Paint… or Change Paint…, Remove from Project (or
  "Remove 3 Rows from Project").

Empty: "No Paint. Add the colours from the painting guide, such as FS 36270,
then choose a paint for each. Or add paints from your catalogue directly.",
with Add Colour… and Add Paint… buttons.

![Colours with no paint chosen](screens/paint-tab-colours.png)

## Paint picker

`Views/Paint/PaintPickerView.swift`

"Add Paint to F-16C" (or "Choose Paint for FS 36270" when choosing for a
colour): a search field ("Search brand, code, name or standard") and a Type
menu (All Types, each type, Not Set; "Show one type of paint, such as
lacquers"), then a list of catalogue paints, each with a tick box, swatch,
name, and range and standard underneath. Paints you own say "Owned" on the
right. Paints already in the project are left out.

- Adding: tick any number of paints. The button reads "Add Paint", or "Add 3
  Paints", and is disabled until one is ticked.
- Choosing for a colour: the search starts with the colour's standard, only
  one paint can be ticked, and the button reads "Choose Paint". Paints with
  the colour's standard come first, best match first, then paints you own.
  Those paints show their match on the right ("Exact Match", or "Same
  Standard" when it isn't set). New Paint… starts with the colour's standard.
- New Paint… (bottom left) opens the paint editor. Cancel closes.

Empty: "No Paints in Catalogue. Create a paint here, or add many at once from
Paints in the sidebar.", or "No Paints to Add. Every paint is already in this
project.", or "No paint in your catalogue matches the search and type, or
every match is already in this project."

![Add Paint to a project](screens/paint-picker.png)

## Kits catalogue

`Views/Kits/KitCatalogueView.swift`

One row per physical kit: Picture (box art, or a box icon), Brand, Name,
Scale, Number, Status, Rating (stars), Project (the project using it, with
"Needed for Cobra" as its tooltip when it's needed), Price Paid, For Sale (a
tick box), Sale Price, Notes (the first line, formatted, with "…" when there's more, and the whole note without its Markdown marks as its tooltip) and Link (a button that opens the kit's link in the
browser, as in the project's Kits tab, with the site as its tooltip: "Open
www.scalemates.com"). Kits that aren't owned show "Not Owned" in Status. Prices are in
the device's currency format. Every column except Notes and Link sorts; right-click a heading to
hide columns, except Brand and Name. The title bar counts entries: "116 kits ·
4 not owned", or "12 of 116 kits · 4 not owned" while filtered.

Toolbar: Brand ▸ ("All Brands", "Italeri (12)"), Scale ▸, Status ▸ ("Any
Status", "WIP (3)", counting owned kits only), a Show menu (All Kits, Owned,
Not Owned, For Sale, Not in a Project, Needed), Import CSV…, Export CSV…, Add Kit.

- Double-click to edit. Right-click one kit: Edit Kit…, Add Another Copy,
  Open Link (when it has one), Show Project (in a project) or New Project
  from Kit… (in none), Status ▸, Mark as Owned or Not Owned, Mark as For Sale
  or Not For Sale, Move to Project ▸ (every project by name; the kit's own is
  dimmed), Remove from Project (in a project), Delete Kit…. With several
  selected, the status, owned, sale, move, remove and delete commands apply to
  all of them ("Delete 3 Kits…", "Remove 2 Kits from Projects").
- Delete asks "Delete “Italeri 1:72 Super Cobra (1234)”?" or "Delete 3 Kits?":
  "This removes the kit and its picture from BenchBook. This can't be undone."
  For kits in a project, that starts with "It's used by the project “Cobra”."
  or "They're used by the projects “Cobra” and “Spitfire”."
- Import ("Import kits from a Scalemates stash export or a BenchBook kits
  file. Aftermarket sets in the file go to Aftermarket.") shows "Added 3 Kits
  and Updated 1" (or "Added 3 Kits", "Updated 1 Kit", "No Kits Added"), then
  "Already in your catalogue: 110.", "Skipped 2 rows for things other than
  kits and aftermarket parts: Books 2.", and up to ten problems. When the
  file had parts too: "Imported Kits and Aftermarket Parts", with "Kits: 3
  added, 1 updated, 110 already in your catalogue." and "Aftermarket parts:
  2 added, 0 updated, 5 already in your catalogue."
- Export asks first: "116 kits will be saved, one row per kit, with
  details, status, rating, prices and links, in a CSV file BenchBook can
  import. Pictures aren't included; a backup has them.", with "Include notes",
  off.

Empty: "No Kits. Add the kits in your stash, and the ones you want, or import
a Scalemates stash export. Each box is its own entry, with its own status.",
with Add Kit and Import CSV…. Nothing matching the filters: "No Matching Kits.
No kits match the chosen brand, scale, status and ownership.", with Show All
Kits.

## Kit editor

`Views/Kits/KitEditorView.swift`

"New Kit" or "Edit Kit": Brand ("e.g. Italeri"), Name ("e.g. Super Cobra"),
Scale ("e.g. 72 or 1:72"; a bare number becomes "1:n" when the field is left, see behaviour.md › Scales), Number ("Optional"); Owned, Status (BNIB, Opened, WIP,
Built; dimmed while Owned is off, with "Kits you don't own yet have no
status."), Rating (five stars); Link ("Scalemates, a shop or the maker");
Price Paid (an example in the device's currency), For Sale, Sale Price
(dimmed while For Sale is off); the picture, as in the aftermarket editor,
with "Use Image from Product Page" using Link; and Notes (a notes field, see
the top of this file).

A new kit starts with Owned off, so its Status is dimmed until Owned is
turned on: a kit is often added before it's bought. Editing a kit shows what
it has.

- **Rating**: click a star to set it, click the same star to clear it. With
  keyboard focus, the arrow keys step it and 0–5 set it. VoiceOver reads it
  as an adjustable "Rating", e.g. "3 stars" or "No rating".
- **Same kit**: under the first section, "You already have 2 of this kit.
  This adds another." for a new kit, or "You have 1 more of this kit." when
  editing. It never stops Save.
- Save needs a brand and a name. A bad link shows "Enter a web address, such
  as scalemates.com/kits/…"; a bad price shows "Enter prices as numbers, such
  as 18.50.".
- Dropping a link on the picture fills in Link if it's empty.

## Project Kits tab

`Views/Kits/ProjectKitsView.swift`

The kits this build uses. A header with, on the right, Add from Kits…
("Choose kits for this build from your Kits catalogue") and New Kit… ("Add a
kit to your catalogue and to this build"); the counts ("2 kits · 1 not
owned") are in the status bar. A table: Picture, Kit (name, with
brand and number underneath; notes as a tooltip), Scale, Status (a menu for
owned kits, "Not Owned" otherwise) and Link.

- Double-click to edit. Right-click: Edit Kit…, Show in Kits, Open Link,
  Status ▸ (owned kits), Remove from Project ("Remove 2 Kits from Project").
  Delete removes from the project without asking; the kits stay in the
  catalogue.
- **Add from Kits…** opens "Add Kits to Cobra": a search field ("Search
  brand, name, scale or number") and kits that aren't in a project, by brand
  and name, each with a tick box, picture, name, brand · scale · number, and
  its status or "Not Owned". New Kit… adds one to the catalogue and ticks it.
  "Add Kit" or "Add 3 Kits". With none: "No Kits to Add. Every kit in your
  catalogue is already in a project. Add a new one here, or import your stash
  from Kits in the sidebar." With no match: "No Matching Kits. No kit that
  isn't already in a project matches “…”."

Empty: "No Kits. Choose the kits for this build from your Kits catalogue, or
add a new one.", with Add from Kits… and New Kit….

## Paints catalogue

`Views/Paint/PaintCatalogueView.swift`

A table: Swatch, Brand, Range, Code, Name, Standard ("FS 36270"), Match, Type
(with the type's hint as help), Owned, Projects, Notes (as in the Kits
catalogue). Right-click a heading to hide columns, except Brand and Name. The
text columns sort, in natural order; Match sorts Exact, Closest, No Match, then Not Set; Type sorts in
menu order with Not Set last. A mix's Name has "Mix" after it, with its recipe
as help, and its Owned box can't be ticked. Above it: Brand ▸, Range ▸ and Type ▸ menus
("Tamiya (286)", "Lacquer (40)", "Not Set (900)"; the label reads "Type Not
Set" when that's chosen), Owned Only,
and the count ("286 of 1,267 paints · 40 owned"). Toolbar: Import ▸ (Add
Paint Lists…, Import CSV…, Import from Scalemates…; "Import paints from a CSV file, or mark the
paints in a Scalemates stash export as owned"), Export CSV…, Add Mix (a flask; "Add a custom mix, with a recipe of paints from
the catalogue"), Add Paint.

- Double-click to edit. Right-click: Edit Paint… (Edit Mix… for a mix), Mark
  as Owned or Not Owned (for the selected paints that aren't mixes),
  Delete Paint… (or "Delete 3 Paints…").
- Deleting a paint used in a project or a recipe is refused: "Paints used in a
  project or a mix's recipe can't be deleted until they're removed from it."
- Import CSV shows "Imported Paints": "120 new paints added.", "6 paints in
  your catalogue updated.", then only when there are any "3 paints already up
  to date.", "1 row repeated a paint earlier in the file and skipped." and up
  to ten problems ("…and 4 more problems.").
- Import from Scalemates shows "Imported Your Scalemates Stash": "3 paints
  marked owned.", "65 new paints added, marked owned.", then only when there
  are any "2 paints already owned.", "3 rows repeated a paint earlier in the
  file.", "BenchBook doesn't know how to split Example Paint Co into brand and
  range, so the whole name is the brand." and up to ten problems.
- Export asks first: "1,267 paints will be saved, with brand, range, code,
  name, standard, match, type and colour, in a CSV file another BenchBook can
  import. Mixes aren't included. Leave
  ownership and notes out when sharing.", with "Include whether you own each
  paint" and "Include notes", both off.

Empty: "No Paints. Add the ranges you use from BenchBook's paint lists,
import your paint stash from Scalemates, or add paints yourself.", with Add
Paint Lists…, Import from Scalemates…, Import CSV… and Add Paint.

The [Start with a Paint List](behaviour.md#getting-started) tip sits above the
table. With filters
that hide everything: "No Matching Paints. No paints match the chosen brand,
range, type and ownership.", with Show All Paints.

![Paints catalogue](screens/paints-catalogue.png)

![Export Paints](screens/paints-export.png)

## Paint editor

`Views/Paint/PaintEditorView.swift`

"New Paint" or "Edit Paint": Brand ("Required, e.g. Tamiya"), Range
("e.g. Acrylic XF"), Code ("Required, e.g. XF-54"), Name ("e.g. Dark Sea
Grey"), Type (Not Set, then the types, each with its hint; the menu's help is
the chosen type's hint, or "What the paint is made with, so you use the right
thinner").

Colour Standard section: Standard (None, then the systems, each with its
subjects as a hint). With a system chosen, Standard Code with the
system's prompt, such as "e.g. 36270" or "e.g.
FS 36375 / BS 637", and Match (Not Set, No Match, Closest Match, Exact Match;
"How closely this paint matches the standard"). With None, the footer reads
"Most paints don't follow a standard. Choose one when you use this paint for
a standard colour, such as FS 36270."

Then Show a Swatch with a "Swatch Colour"
picker and a preview of the swatch (glass for clears), "I Own This Paint", and Notes (a notes field, see above).
Under the swatch: "The swatch only helps you recognise the paint on screen; it
isn't an accurate colour match."

**Mixes**: "New Mix" or "Edit Mix". Brand ("Required, e.g. Custom or your
name"), Code ("Optional"), Name ("Required, e.g. Faded Sky Grey") and Type;
there's no Range. Then a Recipe section: one row per paint, with its swatch,
name, a parts field with "part" or "parts", up and down arrows ("Move
Tamiya XF-2 Flat White up the recipe"; dimmed at the top and bottom), and a
remove button ("Take Tamiya XF-2 Flat White out of the recipe"). Add
Paints… ("Choose catalogue paints for this mix") opens Add Paints to Recipe.
The footer reads, as fits:

- "Add the paints you mix, with how many parts of each. Changes for one
  project go in that project's notes for the colour."
- "You own every paint in this recipe, so the mix counts as owned."
- "Not owned yet: Tamiya XF-19 Sky Grey. Projects using this mix put them on
  the Shopping List."
- "Each paint needs a number of parts more than zero.", and Add or Save is
  disabled.

Then Colour Standard and the swatch, as for a paint, without "I Own This
Paint". Without a brand and name: "Enter a brand and a name to save the mix."

**Add Paints to Recipe**: a search field ("Search brand, code, name or
standard") and the catalogue's paints that aren't mixes or already in the
recipe, each with a tick box, swatch, name, details and "Owned". Cancel, and
Add Paint (or "Add 3 Paints"), which adds each with 1 part. Empty: "No Paints
in Catalogue. Add the paints you mix to your catalogue first, from Paints in
the sidebar.", or "No Matching Paints. No paint that isn't already in the
recipe matches the search."

![Edit Paint](screens/paint-editor.png)

## Shopping list

`Views/Paint/ShoppingListView.swift`

The header counts what's left, such as "1 kit · 2 paints for 1 project ·
4 colours without paint". First, **Kits**: each needed kit with a Bought tick
box ("Mark as bought: it's owned, BNIB, and off the list"), its picture, name,
brand · scale · number, and its project. Right-click: Mark as Bought, Show in
Kits, Show Project. Then paints, grouped by brand. Each paint shows its swatch, code and name, range and
standard, and the projects that need it, with an Owned tick box that takes it
off the list ("Mark as owned and take it off the list"). Right-click: Mark as
Owned, Show in Paints. Then "No Paint Chosen": each colour without a paint,
with an empty swatch, its standard, and the project that needs it (with the
colour's "used for" text in brackets when it has one). These rows have no button, only
the tooltip "Choose a paint for this colour on the project's Paint tab". The
toolbar has Export Shopping List… ("Save the shopping list as a text file").

Kits are followed by **Aftermarket**: each needed part, laid out the same
way, with Mark as Bought, Show in Aftermarket and Show Project.

Empty: "Nothing to Buy. Kits, aftermarket parts and paints you don't own
that a project needs appear here, with colours that have no paint chosen
yet. Completed projects aren't included."

![Shopping List](screens/shopping-list.png)

## Aftermarket catalogue

`Views/Aftermarket/AftermarketCatalogueView.swift` (#119)

Like the [Kits catalogue](#kits-catalogue), one row per physical part:
Picture, Brand, Name, Scale, Number, Type, Material, Fits, Status, Rating,
Project, Price Paid, For Sale, Sale Price, Notes and Link. The title bar counts
entries: "42 parts · 3 not owned", or "8 of 42 parts · 3 not owned" while
filtered.

Toolbar: Brand ▸, Type ▸ ("All Types", "Decals (12)"), Scale ▸, Status ▸,
Show (All Parts, Owned, Not Owned, For Sale, Not in a Project, Needed),
Import CSV… ("Import parts from a Scalemates stash export or a BenchBook
aftermarket file. Kits in the file go to Kits."), Export CSV…, Add Part.

- Link opens the product page, with the site as its tooltip.
- Double-click to edit. Right-click: Edit Part…, Add Another Copy, Show
  Project (in a project), Status ▸, Mark as Owned or Not Owned, Mark as For
  Sale or Not For Sale, Move to Project ▸, Remove from Project (in a
  project), Delete Part…. With several selected, they apply to all of them
  ("Delete 3 Parts…", "Remove 2 Parts from Projects").
- Delete asks "Delete “Eduard F-16C seatbelts STEEL”?" or "Delete 3 Parts?":
  "They're removed from the catalogue and any project using them, with their
  pictures. This can't be undone."
- Import shows the same summary as Kits. Export asks first: "42 parts will
  be saved, one row per part, with details, type, status, rating, prices and
  links, in a CSV file BenchBook can import. Pictures aren't included; a
  backup has them.", with "Include notes", off.

Empty: "No Aftermarket Parts. Add the decals, resin, photo-etch and other
parts in your stash, and the ones you want, or import a Scalemates stash
export. Each set is its own entry, with its own status.", with Add Part and
Import CSV…. Nothing matching: "No Matching Parts. No parts match the chosen
brand, type, scale, status and ownership.", with Show All Parts.

## Aftermarket tab

`Views/Aftermarket/ProjectAftermarketView.swift`

![A project's Aftermarket tab](screens/aftermarket.png)

The parts this build uses, like the [Project Kits tab](#project-kits-tab).
On the right of the header, Add from Aftermarket… ("Choose parts for this
build from your Aftermarket catalogue") and New Part… ("Add a part to your
catalogue and to this build"). A table: Picture, Part (name, with brand and
number underneath), Type, Material, Scale, Fits, Status (a menu for owned
parts, "Not Owned" otherwise) and Link. The status bar reads "3 parts · 1 not
owned".

- Double-click to edit. Right-click: Edit Part…, Show in Aftermarket, Open
  Product Page, Mark as Owned (parts not owned), Status ▸ (owned parts),
  Remove from Project ("Remove 2 Parts from Project"). Delete removes from
  the project without asking; the parts stay in the catalogue.
- **Add from Aftermarket…** opens "Add Parts to F-16C": a search field
  ("Search brand, name, type, scale or fits") and parts that aren't in a
  project, the project's scale first, each with a tick box, picture, name,
  details, and its status or "Not Owned". New Part… adds one and ticks it
  ("Add a part to your catalogue. It's ticked here, ready to add."). "Add
  Part" or "Add 3 Parts". With none: "No Parts to Add. Every part in your
  catalogue is already in a project. Add a new one here, or import your
  stash from Aftermarket in the sidebar." With no match: "No Matching Parts.
  No part that isn't already in a project matches “…”."

Empty: "No Aftermarket Parts. Choose the decals, resin, photo-etch and other
parts for this build from your Aftermarket catalogue, or add a new one.",
with Add from Aftermarket… and New Part….

## Aftermarket editor

`Views/Aftermarket/AftermarketEditorView.swift`

"New Part" or "Edit Part", laid out like the kit editor: Brand ("e.g.
Eduard"), Name ("e.g. F-16C seatbelts STEEL"), Scale ("e.g. 48 or 1:48",
tidied as in behaviour.md › Scales), Number ("Optional"); Type (a menu:
Decals, 3D decals, Masks, Wheels, Tracks, Guns and barrels, Ordnance, Cockpit
and interior, Seats, Engine, Exhaust, Undercarriage, Airframe, Figures, Detail
set, Conversion, Other), Material (None, then Resin, Photo-etch, 3D printed,
Metal, Brass, Plastic, Rubber or vinyl, Other; dimmed for decals, with
"Decals have no material."), Fits ("e.g. Tamiya F-16C"); Owned, Status
(dimmed while Owned is off, with "Parts you don't own yet have no status."),
Rating; Product Page ("https://…"); Price Paid, For Sale, Sale Price; the
picture; and Notes (a notes field, see the top of this
file). A new part in a project starts with its first kit's
scale and, as Fits, that kit's brand and name.

**Picture**: drop an image, Choose Image…, Take Photo with iPhone… (the
nearby iPhones and iPads, as in File › Import from iPhone or iPad), "Use
Image from Product Page"
(disabled until there's a product page: "Enter the product page first"), and
Remove Image. While the editor is in front, File › Import from iPhone or iPad
› Take Photo makes the photo the picture; like a dropped one, it's kept only
on Save. A product page that isn't a web address: "Enter a web address,
such as hannants.co.uk/product/…". A bad price: "Enter prices as numbers,
such as 18.50.".

![Edit Part](screens/aftermarket-editor.png)

## Build Photos tab

`Views/BuildPhotos/BuildPhotosView.swift`

The user's own photos of the build. A grid of tiles in groups: **Completed**
first, then work in progress by day ("Thursday, 19 November 2026"), each
group headed by its name and count. Each tile shows the photo, its caption
(the first line of its notes) or its date taken, then the stage with its
icon (hammer for WIP, seal for Completed), the time when there's a caption,
and "2 notes" when it has box notes, then its tags. The project photo has a
star in its corner. The status bar reads "14 build photos" and has the
thumbnail size slider.

- Double-click or Return opens the image viewer; Space shows Quick Look.
  Opening one of 2–4 selected photos opens them side by side.
- Selection works as in References: click, ⌘-click, ⇧-click, a drag across
  empty space for a rectangle, and Select All. Delete asks to delete the
  selected photos.
- Right-click one photo: Open, Quick Look, Open in Default App, Edit
  Details…, Mark as Completed (or Mark as WIP), Set as Project Photo (or
  Remove as Project Photo), Tags ▸, Move to References, Add to Entry Sheet,
  Export…, Delete….
- Right-click several: Open Side by Side, Mark as Completed, Tags ▸, Move 3
  Photos to References, Add 3 Photos to Entry Sheet, Export 3 Photos…,
  Delete 3 Photos….
- Move to References takes the photos out of the grid at once; image viewer
  windows showing them close.
- Deleting asks "Delete This Photo?" or "Delete 3 Photos?", with
  "This removes the photo, its notes and its saved copy from BenchBook. This
  can't be undone."
- **Export…** asks for a folder ("Choose a folder for the 3 exported
  photos."), with a **Remove location data** checkbox, on by default.

Adding: drop or paste onto the section, Add Photos…, Import from Photos…, or
Take Photo with iPhone in the toolbar (a menu of the nearby iPhones and iPads,
each with Take Photo; the same as File › Import from iPhone or iPad).
Anything that isn't an image: "“name” isn't a photo." The same photo twice:
"Already in Build Photos" or "“name” is already in this project's build
photos."

Empty: "No Build Photos. Drop photos here, choose Add Photos…, or take one
with your iPhone using Take Photo with iPhone in the toolbar. Keep
progress shots and photos of the completed model here, apart from your
references." with Add Photos… and Import from Photos….

There's no screenshot yet.

## Entry sheet window

`Views/EntrySheet/EntrySheetWindow.swift`, `Views/EntrySheet/EntrySheetView.swift`

The project's competition entry sheet (see behaviour.md › Competition entry
sheet), in its own window titled "<project name> — Entry Sheet", with Export
PDF… in its toolbar. One window per project: opening it again brings it
forward, and deleting the project closes it. Opened by Project › Entry Sheet…
(⌥⌘E), Entry Sheet… when right-clicking a project in the sidebar, the
project header's Entry Sheet button (once there's a sheet), or Add to Entry
Sheet on build photos and image references. Empty: "No Entry Sheet. Make a PDF to hand in with this model at a
competition: a cover sheet, the work done with build photos, and the
references for its colour scheme." with Start Entry Sheet.

Once started, a form on the left and the PDF on the right, as it will print
(the two sides can be resized). The PDF redraws as the form changes. The form
has three groups:

- **Cover**: Model name (the project's name as a placeholder), Class (Open /
  Out of Box), Category ("The show's category code"), Entry number, Entrant's
  name ("Optional"), Show the project photo, About the model ("The subject,
  its history, or why you built it"), and Say the kit's instructions are
  enclosed. Footer: "The manufacturer, kit name, scale and kit number come
  from the project's Kits tab." (with no kits: "Add the kit in the Kits tab to print
  its manufacturer, name, scale and number."), then "Leave the entrant's name blank for shows that judge
  entries without names.", and without a project photo, "Choose a project
  photo in Build Photos to show it on the cover." (the toggle is unavailable).
- **Work Done**: Built out of the box; when it's off, Work done ("Changes and
  additions to the kit, one per line") and, once edited, Fill In from
  Project. Then the chosen build photos and Add Build Photos….
- **Colour Scheme and Markings**: Finish ("Why the model is finished as it
  is"), the chosen reference images, and Add Reference Images….

Each chosen picture is a row: a thumbnail, its caption (editable) and a
remove button. Drag rows to reorder them, or right-click for Move Up, Move
Down and Remove from Entry Sheet.

Add Build Photos… and Add Reference Images… open a sheet with a grid of the
project's photos (in gallery order) or image references (newest first).
Click to choose several. Pictures already on the sheet are ticked and can't
be chosen again. Cancel and Add.

**Export PDF…** asks where to save, suggesting "F-16C Viper Entry
Sheet.pdf". If it fails: "The PDF couldn't be saved." with the reason.

There's no screenshot yet.

## Build photo details

`Views/BuildPhotos/BuildPhotoDetailsView.swift`

"Build Photo Details": the photo, Stage (WIP / Completed), Taken (date and
time), Notes ("Notes (optional). The first line shows under the photo."),
Tags ("Tags, separated with commas"). Cancel and Save. Error alert: "Couldn't
Save Build Photo".

## Tags

`Views/Tags/TagManagerView.swift`, `Views/Tags/TagNameSheet.swift`

A table: Colour, Name, Used By ("12 references, 4 build photos", or "Not
used"), Projects. "12 tags" in the header. Toolbar: New Tag, Remove Unused
Tags (disabled with "Every tag is in use").

- Right-click: Show Tagged Items, Rename…, Colour ▸, Merge 3 Tags…, Delete Tag….
- Merging asks which to keep ("Keep “cockpit”"), with "References and build
  photos with any of these tags will have the one you keep. The others are
  deleted."
- Renaming to an existing name asks "Merge the two tags? References and build
  photos tagged with either will have “cockpit”."
- Deleting: "They'll be removed from 14 references. The references themselves
  aren't deleted." With build photos too: "They'll be removed from 14
  references and 3 build photos, which aren't deleted."

Clicking a tag in the sidebar shows every reference and build photo with it,
grouped by project, in the same layout as search results. If none: "Nothing
has this tag yet. Drag references or build photos onto it in the sidebar."

Empty: "No Tags. Tags you add to references and build photos appear here,
where you can rename, colour, merge and delete them."

![Tags](screens/tags.png)

![References with a tag](screens/tag-references.png)

Each group is headed "Project — 2 references" or "Project — 2 references,
1 build photo" (see Counts at the top).

## Search

`Views/Search/SearchResultsView.swift`

![Search results](screens/search.png)

The search field replaces the project with results: "Search · 4 references".
Sections for Projects, Kits, Paints and Aftermarket, then references grouped by
project ("F-16CJ Wild Weasel 50th Anniversary — 3 references"). Each reference
shows its thumbnail, title, kind and tags, then a line for each part that
matched ("Box 2: **Discoloration**"). Clicking a box, markup or moment line
opens the image, PDF or video at that spot.

Right-click: Open, Show in Project, Edit Details…, Export Marked-Up Copy…
(PDFs). Kits: Edit Kit…, Show in Kits; each shows its box art, brand and
name, scale, number and notes, and its status or "Not Owned". Paints: Edit
Paint…, Show in Paints. Parts: Edit Part…, Show in Project.

Build photos come after a project's references, each with its thumbnail,
caption or date, "Build Photo · WIP" and its tags, and a line per matching
box ("Box 1: Seat belts") that opens the photo at that box. Right-click:
Open, Show in Project, Edit Details…. The subtitle adds "2 build photos".

Checklist items come last under their project, each with its tick box and
text (struck through when ticked). Opening one, or right-click › Show in
Checklist, shows the project with its Checklist panel open. The subtitle
adds "2 checklist items".

## Image viewer

`Views/ImageViewer/ImageViewerWindow.swift`, `ImageCanvas.swift`, `ImageNotesPanel.swift`, `ImageInfoPanel.swift`

![Image viewer with notes](screens/image-notes.png)

Its own window. The title is the reference's title, with a subtitle like
"F-16CJ · 4,032 × 3,024".

- **Toolbar**: Previous and Next Image (in this project, in the References tab's
  sort order, or gallery order for build photos), Show/Hide Boxes,
  Draw Box (Draw Oval when Oval is chosen), Box or Oval, zoom out, the zoom percentage, zoom in, Zoom to Fit, Actual Size,
  and Notes and Info.
- **Canvas**: the original image. Scroll or pinch to zoom, drag to pan. Boxes
  and ovals are numbered outlines. With Draw Box on, drag to make a box (or an
  oval); hold Shift for a square or a circle. Choosing Box or Oval turns
  drawing on. Select one to move it or drag a corner to resize it; a selected
  oval shows its bounds dashed, with the corner handles.
- **Side panel**, with Notes and Info tabs:
  - Notes: a numbered list, each with a text field ("Describe this feature")
    and, in its right-click menu, Change to Oval (or Change to Box) and
    Delete Note…. Selecting one selects its box or oval. Empty: "No Notes. Choose
    Draw Box, then drag across a feature of the aircraft to mark it and add a
    note."
  - Info: Build Photo (Stage, Taken, Notes) for build photos, Image (Format, Dimensions, Megapixels, Colour, Bit Depth, Resolution,
    Transparency), Camera (Camera, Lens, Taken, from EXIF), Source (Added, File
    Name, Size, Page) and Tags.
- A very large image may be shown smaller: "Shown at 8,000 × 6,000 because the
  original is larger than the display can handle. The original is unchanged."
- Deleting a note: "Delete Note? The box and its note will be removed. The
  image isn't changed."

## Compare

`Views/ImageViewer/ImageComparisonWindow.swift`

![Comparing images](screens/compare.png)

"Comparing 3 images". Each image zooms and pans on its own and shows its boxes.
The toolbar has Side by Side or Grid, zoom for the selected image,
Show/Hide Boxes for all of them, Draw Box and Box or Oval on the selected one, and Notes and
Info. On each image: Previous and Next (replaces it with another image from the
project), Show only this image (or double-click it), and Remove from
Comparison. Drag more images in from the grid, up to four: "Drop images here to
compare them too."

## PDF viewer

`Views/PDFViewer/PDFViewerWindow.swift`, `PDFCanvas.swift`, `PDFMarkupsPanel.swift`

![PDF viewer with markups](screens/pdf-markup.png)

Its own window. Subtitle: "F-16CJ · Page 3 of 12 · 2 of 7 found".

- **Toolbar**: Previous and Next PDF (in this project, in the References tab's
  sort order), the tool (Select, Note, Highlight,
  Arrow, Cross Out), Colour, Show/Hide Markups, zoom (with Zoom to Fit and Actual Size
  in its menu), Find, Export Marked-Up Copy…, and Markups.
- **Thumbnails** of the pages on the left.
- **Pages** in a continuous scroll. Note: click to place, then type. Highlight:
  drag along the text; hold Shift for a straight line. Arrow: drag from the
  tail to the tip. Cross Out: drag a box for a big X across it; hold Shift for
  a square. Esc goes back to Select. A selected cross has a handle on each
  corner to resize it. In Select, drag a markup to move it,
  and right-click it for Edit Text, Colour ▸ and Delete Highlight….
- **Markups panel** on the right, grouped by page ("Page 3"), each numbered
  with its kind, colour and a text field ("Write a note", "Describe this
  highlight", "What does it point to?", "Why is it crossed out?"). Empty: "No
  Markups. Choose Note, Highlight, Arrow or Cross Out in the toolbar, then
  click or drag on a page."
- **Find**: "2 of 7 found" or "Not found", with Previous and Next Match.
- A password-protected PDF: "This PDF is protected with a password, so
  BenchBook can't show it. Use Open in Default App instead."
- Exporting saves "Title (Marked Up).pdf".

*The screenshot shows empty "Describe this highlight" placeholders. A retake
with text in them would be better.*

## Export and import a project

`Views/ProjectTransferViews.swift`

**Export Project…** (Project menu, and right-click a project in the sidebar)
opens a sheet titled "Export “F-16C Viper”": a tick box "Include kit prices,
paint ownership and your name", off each time, with "The project is saved with
its references, notes, tags, build photos, paint list, aftermarket parts, kits,
entry sheet and files, in one file BenchBook on a Mac or a Windows PC can
import. Leave these out when sharing it with someone else. Your name is the
entrant's name on the entry sheet." Cancel and Export….
Export… asks where to save (suggesting "F-16C Viper.benchbookproject"),
shows a spinner while it writes, then "Project Exported": "“F-16C Viper” is
saved in “F-16C Viper.benchbookproject”. BenchBook on a Mac or a Windows PC
can import it with File › Import Project….", with Show in Finder and OK.

**Import Project…** (File menu) asks for a `.benchbookproject` file and shows
a spinner while it checks it. If the library already has that project: "“F-16C
Viper” Is Already in Your Library. Replace it with the version in the file, or
keep both? Replacing loses any changes made to it since the file was
exported.", with Replace, Keep Both and Cancel. Then the imported project is
selected, and "Project Imported" says what came in: "“F-16C Viper” has 212
references, 14 build photos and 4 aftermarket parts.", "Paints: 3 added to
your catalogue, 27 already there.", "2 new tags.", "Kits: 1 added to your
catalogue, 0 already there." and "Tamiya F-16C stayed in the project already
building them.", each only when it applies.

**Importing several files** (#104): the panel allows choosing several
`.benchbookproject` files. The spinner says "Importing 2 of 5…". A project
already in the library gets the same question with a Skip button added and,
when more files are left, a "Do this for the rest" tick box. At the end one
"Projects Imported" message has a line per imported project ("“F-16C Viper”
has 212 references, 14 build photos and 4 aftermarket parts."), then the
Paints, tags and Kits lines for all of them together; then "Couldn't import:"
and a line per file that failed ("“Notes.benchbookproject”: reason"); then
"Skipped: A, B and C" for projects the user skipped. The first imported
project is selected. If none was imported and some failed, the title is
"Couldn't Import Project"; if every one was skipped, nothing is shown. Cancel
in the question stops there: that file and the rest are left out, and projects
already imported stay.

Errors: "Couldn't Export Project" or "Couldn't Import Project", with the
reason, such as "“wheel-well.jpg” is missing from your library, so the
project couldn't be exported." or the messages in
[Project file](library-format.md#project-file).

On Windows the commands go in the project's right-click menu and the command
bar (there's no menu bar), and the dialogs are `ContentDialog`s with the same
text, "Show in Explorer" in place of Show in Finder.

## Welcome

`Views/WelcomeView.swift`

A sheet over the main window, shown once for a new library and from Help ›
Welcome to BenchBook (on Windows, from Settings › About). Four steps, each
with Back (from the second step) at the bottom left; Return chooses the
step's main button.

**1. Welcome.** The app icon, "Welcome to BenchBook", then five rows, each
with an icon, a title and a sentence:

- **A Project for Each Build**: "Keep a build's references, paint, aftermarket parts and build photos together, from first research to the finished model."
- **Your Stash and Paint Rack**: "Catalogue the kits you own and the paints you have. Paints a project needs that you don't own go on the Shopping List."
- **Research from Anywhere**: "Drag in images, PDFs and links, or save pages from Safari and the Share menu. Draw boxes on images to note what matters." (Windows: "…or save pages from your browser.")
- **Ready for the Show**: "Make a competition entry sheet: a PDF with the model, its kits, the work you did and your build photos, to hand in with it." (a rosette)
- **Projects That Travel**: "Export a project and open it in BenchBook on another Mac or on Windows." (Windows: "…on another PC or on a Mac.")

Then Continue.

**2. Which Paints Do You Use?** "Tick the ranges on your paint rack.
BenchBook adds their paints to your catalogue, with codes, names, colour
standards and swatches." Below, the [paint list chooser](#add-paint-lists).
Skip, and Add 1,021 Paints (disabled until a range is ticked; "Adding
Paints…" while it works). Once added, the next step opens; a failure shows
"Couldn't Add Paints" with the reason and stays on this step.

**3. Already on Scalemates?** "If you keep your stash on Scalemates, export
it there as a CSV file and import it here. Kits go into your Kits catalogue.
Paints are marked as owned, and added if they're new." Two rows:

- **Kits**, a shipping box, "Not imported", and Import Kits….
- **Paints**, a palette, "Not imported", and Import Paints….

Once a file is imported, its row's icon becomes a green checkmark, "Not
imported" becomes what happened ("Added 37 Kits", "14 Paints Marked Owned, 3
Added") and the file ('From "SCM-Stash-20261203.csv"'), and the button
becomes Details… (the full summary, as the Kits or Paints screen shows it)
and Import Again….

Each opens a file dialog for a Scalemates export (the same import as the
Kits and Paints screens), and a failure shows "Couldn't Import Kits" or
"Couldn't Import Paints". Then Continue.

**4. You're Ready.** "Your library has" and the counts that aren't zero:
"1,021 paints, 14 owned" and "37 kits", or "Your library is empty." when there
are none. "Start a project for your next build, or browse your kits and
paints in the sidebar." At the bottom of the step, "Questions or ideas? We'd
like to hear them.", a Send Feedback… link that starts the
[feedback email](behaviour.md#feedback), and "It's in the Help menu too,
whenever you need it." (Windows: "It's in Settings › About too, whenever you
need it."). Then Start Using BenchBook.

Steps 2 to 4 keep their results when going Back. The tips, and where they
appear, are in [Getting started](behaviour.md#getting-started).

## Add paint lists

`Views/Paint/PaintListChooser.swift`

The chooser lists the website's [paint lists](behaviour.md#paint-lists),
grouped by brand, brands and ranges in alphabetical order. Each brand has a tick box (mixed when
only some of its ranges are ticked) with its paint count; under it, each
range has a tick box, its name, its type ("Lacquer") and paint count, and a
strip of its swatches. Below: "1,021 paints in 6 ranges", or "Tick the ranges
you use." while none are.

- While loading: a spinner and "Loading paint lists…".
- On failure: "Couldn't load the paint lists.", the reason, and Try Again.

**Add Paint Lists…** (Paints › Import menu, and the Paints screen's empty
state) shows the chooser in a sheet titled "Add Paint Lists", with Cancel and
Add 1,021 Paints. When it's done the sheet closes and "Added Paints" shows the
summary ("1,021 paints added.", "12 paints already in your catalogue.").
A failure shows "Couldn't Add Paints" and leaves the sheet open.

## Settings

`Views/SettingsView.swift`

On the Mac, a window with General, Library, Backup and iCloud tabs. On
Windows, a Settings page, which also has About (and no iCloud).

**General**

- Links: "Fetch webpage previews and video details automatically", explained as
  "After you save a webpage or a YouTube or Vimeo link, BenchBook reads the page
  for its preview image, title and description, or the video's poster, channel
  and length. Apart from checking for updates, this is the only time BenchBook
  goes online on its own. When it's off, use Refresh on a link to fetch its
  details."
- Updates, after Apple Intelligence (on Windows, where there's no Apple
  Intelligence, after Links): "Check for updates
  automatically" and Check Now (dimmed while a check is under way), explained
  as "BenchBook looks for a new version once a day and shows you what's new
  before anything is installed. The check sends only BenchBook's version
  number."
- Image Viewer: Open images at Fit to Window or Actual Size; Show note boxes
  when an image opens.
- Projects: Status for new projects (a menu of the status names, without icons).
- The Mac also has an Apple Intelligence section ("Suggest titles and notes for
  new images"), between Links and Image Viewer. Windows leaves it out.
- Safari (Mac only), last: "Safari extension" On, Off or Unknown, and Open
  Safari Extension Settings…, explained as "Save pages, images, PDFs and
  highlighted text to a project from Safari's right-click menu or toolbar.
  Turn the extension on in Safari's settings, and allow it on the websites you
  save from." With Safari older than 18.4: "This Mac has Safari 18.3. The
  extension needs Safari 18.4 or later, which comes with macOS 15.4 and later."

![Settings: General](screens/settings-general.png)

**Library**

- Location: the library folder's full path (blurred in the screenshot), with
  Show in Finder.
- Space Used, in this order: Saved files, Thumbnails, Posters and previews,
  and Total (in bold).
- Maintenance: "Remove unused files" with Clean Up Now ("Deletes saved files
  and previews that nothing uses any more, such as leftovers from an
  interrupted import. BenchBook also does this at launch."), and "Clear
  thumbnails" with Clear Thumbnails ("Deletes the gallery's thumbnails. Each is
  made again from its file when it's next shown.").
- Delete Library, last: "Delete this library" with Delete Library… (in red),
  explained as "Removes every project, kit, paint, tag and saved file, then
  reopens BenchBook with a new, empty library. You can back it up first."
  It warns "Delete Your Library?" with a bulleted list, one item per line:

  ```
  This removes:
  • 12 projects
  • 340 references
  • 85 kits
  • 610 paints
  • 24 tags
  • 4.2 GB of saved files

  BenchBook then quits and reopens with a new, empty library. Your backups,
  and libraries kept from earlier restores, aren't touched.

  Last backed up 13 November 2026 at 09:41. This can't be undone.
  ```

  Only counts above zero are listed, and "This removes everything in your
  library." if there are none; "Not backed up yet." if never backed up. Buttons: Back Up and Delete…
  (the default), Delete Without Backup (destructive) and Cancel.
  - Back Up and Delete… asks where to save, as Back Up Library… does, then
    shows "Backing up…" with progress, "Checking the backup…" and
    "Reopening BenchBook…". If the backup fails: "The backup didn't finish,
    so your library hasn't been deleted." with the reason.
  - Delete Without Backup asks "Delete Without a Backup?", with "There's no
    backup of this library, so everything in it will be gone for good." or
    "Anything added or changed since your last backup, on 13 November 2026
    at 09:41, will be gone for good." Buttons: Delete Library (destructive)
    and Cancel.
  - After reopening: "Library Deleted. BenchBook has started again with a
    new, empty library. Your backups, and any libraries kept from earlier
    restores, haven't been touched." If it couldn't: "Couldn't Delete
    Library", with why, and the library unchanged.

![Settings: Library](screens/settings-library.png)

**Backup**

- Back Up Library…: "Saves every project, reference, note, paint and original
  file into one file. Keep it on another drive or in cloud storage." Shows
  "Last backed up 13 November 2026 at 09:41." or "Not backed up yet."
- Restore from Backup…: "Replaces this library with the backup. BenchBook checks
  the backup first, then quits and reopens to finish. The library you have now
  is kept." It asks "Restore the Backup from 12 November 2026 at 18:02?", with
  what it holds, and offers Restore and Reopen.
- While a backup is being checked: a spinner with "Checking the backup…".
- Kept from Before a Restore, only when there are any: each earlier library by
  folder name, with Show in Finder and Move to Trash…, and "Each is the whole
  library as it was before a restore. Keep it until you're sure the restore has
  everything."

![Settings: Backup](screens/settings-backup.png)

While the library syncs with iCloud, or sync is set to start at the next
launch, Restore from Backup… and Delete Library… are unavailable, with "Turn
off iCloud sync in the iCloud tab to restore a backup." / "…to delete the
library."

**iCloud** (Mac only, #112)

- "Sync library with iCloud", a switch, off at first: "Keeps your projects,
  kits, paints, notes, photos and PDFs the same on every Mac signed in to your
  iCloud account. Photos and PDFs count against your iCloud storage. BenchBook
  for Windows doesn't sync; move projects to it with Export Project."
- Turning it on checks iCloud first ("Checking iCloud…"). Not signed in: "This
  Mac isn't signed in to iCloud. Sign in in System Settings, then try again."
  If this Mac has projects and iCloud already holds a library: "Combine
  Libraries? iCloud already holds a BenchBook library from another Mac. Its
  projects will be added to this Mac's, and this Mac's to it. Paints and tags
  on both are merged; projects with the same name are kept as two. You may
  want to back up first." Combine / Cancel. If this Mac's library was
  restored from a backup and iCloud already holds a library, instead:
  "Replace the Library in iCloud? This Mac's library was restored from a
  backup. To sync it, the library in iCloud is replaced with this one, and
  your other Macs get this library too. Anything that's only in iCloud or on
  your other Macs is lost." Replace (destructive) / Cancel. If iCloud's
  library can't be deleted: "BenchBook couldn't replace the library in
  iCloud, so sync is still off." with the reason (#113).
- Turning it off: "Turn Off iCloud Sync? After BenchBook relaunches, this Mac
  keeps its library and copies every photo and PDF back from iCloud, then
  stops syncing. Your other Macs and iCloud keep their copy." Turn Off /
  Cancel. Without room for the files: "There isn't enough free space on this
  Mac to copy your photos and PDFs back from iCloud. Turning sync off needs
  3.2 GB. Free some space, then try again."
- Either way the change waits for a relaunch: "Relaunch BenchBook to start
  syncing." (or "…to stop syncing.") with Relaunch Now.
- Status, while syncing: iCloud "Syncing…", "Last synced 2 minutes ago", "Not
  signed in to iCloud. Sign in in System Settings.", "iCloud storage is full.
  Changes will sync when there's room." or "Couldn't sync: <reason>"; then
  "Changes from your other Macs may take a minute to appear."
- Progress, when there is some: "Preparing photos and PDFs for iCloud: 120 of
  840" after turning on, or "Copying photos and PDFs back from iCloud: 120 of
  840" after turning off.

**About** (Windows only; on the Mac these are in the menu bar)

- BenchBook and its version and build, such as "BenchBook 1.7.0 (132)".
- Welcome to BenchBook: shows the [welcome](#welcome) again (Help › Welcome
  to BenchBook on the Mac).
- Send Feedback: starts an email to support@deadfrogstudios.com in the
  user's mail app, as described in [Feedback](behaviour.md#feedback) (Help ›
  Send Feedback… on the Mac). If no mail app is set up, say so and show the
  address, with a Copy button.

## Share sheet

`BenchBookShare/ShareView.swift`

"Add to BenchBook": the items being shared, a Project menu (starting with the
project last open in BenchBook), Tags ("e.g. wheel well, cockpit"), Note, and
Cancel or Add. Under it: "Items are added when BenchBook is open." With no
projects: "No Projects. Open BenchBook and create a project, then share again."
Items it can't take: "Can't add: name. BenchBook can save images, PDFs,
Markdown files, web links and text."

There's no screenshot: macOS shows this inside the sharing app's window. On
Windows it's the Share target window (see
[windows-app.md](windows-app.md#capture)).

## Playlist sheet

Opens when a YouTube playlist link is pasted or dropped into a project, or
from Add Videos from Playlist… (behaviour.md › YouTube playlists). Several
pasted at once open one after another.

- **Header**: the playlist's title ("YouTube Playlist" until it's read), then
  "Add Videos to “*project*”" while reading, and once read "12 videos", with
  " · 3 already in this project" and " · YouTube lists only the first 100"
  when they apply.
- **While reading**: "Reading the playlist…" with a spinner.
- **List**: a row per video with a checkbox, its poster
  (`i.ytimg.com/vi/<id>/mqdefault.jpg`, 96 × 54), its title (two lines at most)
  and "*channel* · 13:41". Every video is ticked at first. A video already in
  the project is ticked, dimmed and can't be changed, and its line starts
  "Already in this project".
- **Couldn't read it**: "Couldn't Read the Playlist", then "The playlist is
  private, empty or no longer on YouTube." or "BenchBook couldn't reach
  YouTube, or YouTube changed its page. Check that you're online and try
  again.", and Try Again. Save Link Instead (bottom left) saves the link as a
  webpage, as before, and closes.
- **Buttons**: Select All or Select None (bottom left, once read), Cancel,
  and "Add 12 Videos" (default; "Add 1 Video"), off when none are chosen.
  Adding closes the sheet and reports as any capture does.

## Safari extension

`WebExtension/` (shared web code), `BenchBookSafari/` (the native part)

- **Right-click menu**: Save Page to BenchBook, Save Image to BenchBook, Save
  Selection to BenchBook, and on YouTube and Vimeo pages Save Moment to
  BenchBook (behaviour.md › Browser extension › Save Moment).
- **Notice**, in the page's top-right corner for 5 seconds (12 for a failure,
  and not while the pointer is over it), with a symbol, a headline, a detail
  line, Change… and a close button:
  - "Saving to BenchBook…", with what's being saved;
  - "Saved to *project*" with what was saved, and Change…; for a moment added
    to a video already in the project, "Added a moment at 12:34 to “title”."
    in place of what was saved, and no Change…; for a YouTube playlist link,
    "Saved the playlist’s link. To add its videos, right-click it in
    BenchBook and choose Add Videos from Playlist.";
  - "Already in *project*", and Change… (for a moment already there, "“title”
    already has a moment at 12:34." as the detail);
  - "Sent to BenchBook" and "BenchBook will show what happened when it has
    saved it.";
  - "Couldn't save" and the reason, such as "The website didn't allow the file
    to be downloaded (error 403)."
- **Change…** replaces the notice with "Change where it's saved" (or "Save to
  another project" after a duplicate), what was saved, the Project, Tags and
  Note fields, and Cancel and Save. Tags suggests the library's tags as you
  type. ⌘Return saves; Escape closes.
- Where Safari doesn't allow the notice (its own pages, or websites the
  extension isn't allowed on), the toolbar button's badge shows ✓, = or !, and
  its tooltip says what happened.
- **Toolbar panel**, "Save to BenchBook": the page's title and "Web page ·
  *site*" or "PDF · *site*", then on a video playing past its first second
  a checkbox "Save the moment at 12:34", ticked, which saves the moment
  instead of the page (the note then goes on the moment), Project (starting
  with the last one used), Tags, Note, and Save. Then "Saved to *project*." and it closes, "Already in
  *project*.", or the reason it couldn't save. On a page that isn't a website:
  "Open a web page to save it to BenchBook." With no projects: "There are no
  projects yet. Open BenchBook, make a project, then try again."

There's no screenshot yet. The notice and panel follow light and dark mode.

## Library error

`App/BenchBookApp.swift`

If the store can't be opened: "Can't Open Your Library", the error, "BenchBook
didn't change any of your data. Quit and reopen the app to try again." and
Show Library in Finder.
