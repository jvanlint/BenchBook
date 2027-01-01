# Behaviour

These are the rules every version of BenchBook follows. Where a rule affects
stored data, such as a normalized name, a version that gets it wrong will
create duplicates or miss matches when it imports a project file from the
other platform. Those rules are marked **(stored)** and need tests that use the same
inputs on both platforms.

Text functions are Unicode-aware and locale-independent: "lowercase" means
Unicode default lowercasing (`ToLowerInvariant` in .NET), and "whitespace"
means any Unicode whitespace, including line breaks.

## Names and duplicates

### Tags (stored)

- **Parsing** a tag field such as `" wheel   well, Cockpit ,, WHEEL WELL ,decals "`:
  split on commas, collapse each piece's whitespace runs to single spaces and
  trim, drop empty pieces, and drop later pieces whose normalized form was
  already seen. Result: `["wheel well", "Cockpit", "decals"]`.
- **Normalized name**: collapse whitespace as above, then lowercase.
  `"  Wheel   Well "` → `"wheel well"`.
- A library has one tag per normalized name. Typing an existing name, in any
  case, reuses that tag and keeps its original spelling.
- Renaming a tag to another tag's name merges them: the links move to the
  other tag, which takes the new spelling, and the renamed tag is deleted.
- Merging keeps the target's colour, or takes the first colour among the merged
  tags if it has none.
- Tags are shared by references and build photos. Renaming, merging,
  colouring and deleting a tag affect both.
- "Remove unused tags" deletes tags with no links, counting both reference
  links and build photo links. A tag only build photos use is in use.
- Tags sort by how many references and build photos use them (most first),
  then by name. Counts read "12 references, 4 build photos", leaving out
  zeros and using the singular for one.

### Paint identity (stored)

A paint's `identityKey` is `brand|range|code` after folding:

- brand and range: collapse whitespace, trim, lowercase.
- code: lowercase, then remove whitespace and the characters `- _ . /`.

So "Tamiya", "Acrylic XF", "XF-54" gives `tamiya|acrylic xf|xf54`, and
"XF 54" or "xf54" give the same key. A library holds one paint per key.
Creating or editing a paint whose key belongs to another paint is refused:
"*Tamiya XF-54 Dark Sea Grey* is already in your catalogue."

A mix is known by brand and name instead, as its code is optional:
`mix|<brand>|<name>`, both folded as above. So "Custom", "Faded Sky Grey"
gives `mix|custom|faded sky grey`.

### Mixes (stored)

A **mix** is a paint the user mixes from other catalogue paints, with a
recipe. It's in the catalogue like any paint, and can be chosen for a
project's colour.

- It needs a brand (e.g. "Custom", or the user's name) and a name. Its code
  is optional, and it has no range.
- It has a standard, match, type, swatch and notes like any paint. Its
  swatch is set by the user; it isn't worked out from the recipe.
- **Recipe**: catalogue paints that aren't mixes, each once, with a number of
  parts more than zero (a double, e.g. 3 or 1.5), in the user's order. A
  recipe can be empty while the user works it out.
- **Owned**: a mix has no ownership of its own. It counts as owned when its
  recipe has paints and the user owns every one. Its Owned tick box can't be
  ticked; its help says which paints are missing ("Not owned yet: Tamiya
  XF-19 Sky Grey").
- **Changes for one project**, such as "lightened 20% for fading", go in that
  project's notes for the colour. A project can't change a recipe; a
  different recipe is another mix.
- Shown as "Mix: 3 parts XF-2, 1 part XF-19" where a paint shows its range:
  "1 part" for exactly one, otherwise the number with up to two decimals and
  "parts". Each paint is its code, or its name if it has no code.
- Mixes aren't in the paint CSV. Backups keep them.

### Paint search

A paint matches a query when brand, range, code, name or standard contains it,
ignoring case. The standard is its shown text plus the system's name, e.g.
"FS 36270 FS 595", so "FS 595" finds every FS paint. A standard also matches
with spaces and punctuation removed from both, so "FS 36270" finds "FS36270"
and "FS-36270 / BS 637".

### Paint standards (stored)

A paint, and a colour in a project's painting guide, can follow a colour
standard: a **system** and a **code** within it. Most paints have none.
Systems are stored by raw value, in this menu order:

| Raw value | Menu name | Shown prefix | Reference system: main subjects |
|---|---|---|---|
| `fs595` | FS 595 | FS | FS 595 / AMS-STD-595: modern military aviation |
| `ral` | RAL | RAL | RAL Classic: German armour and military vehicles |
| `rlm` | RLM | RLM | RLM: WWII Luftwaffe |
| `bs381c` | BS 381C | BS | BS 381C: British military aircraft |
| `ana` | ANA | ANA | ANA: WWII US aviation |
| `map` | MAP | MAP | MAP: WWII RAF and Fleet Air Arm |
| `bulletin41` | Bulletin 41 | Bulletin 41 | USAAF Bulletin 41: WWII US Army aircraft |
| `amt` | AMT / A-series | none | AMT / AII / A-series: Soviet WWII aviation |
| `ijn` | IJN / IJA | none | IJN / IJA: Japanese WWII aviation |
| `tavola10` | Tavola 10 | Tavola 10 | Tavola 10: Italian WWII aviation |
| `raafK3` | RAAF K3 | K3 | RAAF K3: Australian WWII aircraft |
| `ships2` | SHIPS-2 | none | US Navy SHIPS-2: WWII American warships |
| `multiple` | Multiple | none | More than one standard, written out |
| `custom` | Custom | none | Any other standard, written out |

- No system (empty) means no standard. Then the code and match are empty.
- **Shown** as the prefix, a space and the code: "FS 36270", "RLM 76",
  "BS 640". Systems without a prefix show the code alone ("J3", "5-N",
  "FS 36375 / BS 637"). A system with no code shows its menu name ("RLM").
  Prefixes and system names aren't localized, except Multiple and Custom.
- An unknown system shows as Custom, with its code, and is kept.
- **Matching** a paint to a guide colour: both shown texts are lowercased with
  everything but letters and digits removed, and the systems must be the same,
  so "FS 36270" and "FS36270" match. Multiple and Custom match on the text
  alone. When choosing a paint for a colour, paints with its standard come
  first, best match first.

**Match** says how closely a paint follows its standard: `none` (No Match),
`closest` (Closest Match) or `exact` (Exact Match). Empty is Not Set. It's
only shown, and only kept, when the paint has a standard. A guide colour has
no match.

### Reading standard text (stored)

Used by the 5.0.0 upgrade, and by CSV columns that hold a whole standard such
as "FS 36270". Trim the text; empty means no standard. Then, in order:

1. If it contains any of `/ , ; & +`, it's several: Multiple, with the whole
   text as the code.
2. If it starts with `IJN` or `IJA`: IJN / IJA, with the whole text as the
   code, as the prefix says which service.
3. If it starts with one of these prefixes, ignoring case, longest first:
   `AMS-STD-595`, `AMS STD 595`, `FS 595`, `FS-595`, `FS595` (FS 595);
   `BS 381C`, `BS-381C`, `BS381C`, `BS 381`, `BS381`, `BSC` (BS 381C);
   `FS` (FS 595); `RAL`; `RLM`; `BS` (BS 381C); `ANA`; `MAP`. A letter can't
   follow the prefix ("Maple" isn't MAP). A digit can ("FS36270"), except
   after a prefix ending in a digit or `381C`. The code is the rest, without
   leading spaces or `- : # .`.
4. Anything else: Custom, with the whole text as the code.

So nothing is lost: "FS 36375 / BS 637" becomes Multiple, and "Humbrol 28"
becomes Custom.

### Paint types (stored)

What a paint is made with, so the user picks the right thinner. Optional;
BenchBook never guesses it from the brand or range. In menu order:

| Raw value | Shown | CSV name | Hint |
|---|---|---|---|
| `waterAcrylic` | Water-Based Acrylic | Water-based acrylic | Low odour, fast drying, water cleanup. Vallejo Model Color, AK 3rd Gen, Ammo MIG, Citadel, Mr. Hobby Acrysion. |
| `alcoholAcrylic` | Alcohol-Compatible Acrylic | Alcohol-compatible acrylic | Fast drying, excellent for airbrushing. Tamiya X/XF, Mr. Hobby Aqueous. |
| `lacquer` | Lacquer | Lacquer | Solvent-based, hard finish. Mr. Color, Tamiya LP, MRP, AK Real Colors. |
| `enamel` | Enamel | Enamel | Solvent-based, slower drying. Humbrol Enamel, Tamiya Enamel, Revell Email Color. |
| `oil` | Oil Paint | Oil paint | Very slow drying, for weathering. Abteilung 502, Winsor & Newton. |
| `polyurethane` | Polyurethane-Based Paint | Polyurethane-based paint | Primers and coatings. Vallejo Surface Primer. |
| `acrylicWash` | Acrylic Wash | Acrylic wash | Thin, water-based, for panel lines and shading. Vallejo Model Wash, Citadel Shade, AK Acrylic Wash. |
| `enamelWash` | Enamel Wash | Enamel wash | Thin, solvent-based, wiped back with enamel thinner. Ammo MIG Panel Line Wash, AK Interactive washes, Tamiya Panel Line Accent Color. |
| `pigment` | Pigment | Pigment | Dry powders for dust, mud and rust. MIG Productions, AK Interactive Pigments, Vallejo Pigments. |
| `marker` | Marker | Marker | Paint or ink in a pen, for details and touch-ups. Gundam Marker, Molotow Liquid Chrome, Tamiya Paint Marker. |
| `other` | Other | Other | Inks, metal waxes and so on. |

Empty is Not Set. An unknown type shows as Not Set and is kept. The hint is
the menu item's help text.

Editing a paint writes its system, match and type only when the user changes
them, so values this version doesn't know are kept.

### Swatches

A swatch accepts `#RRGGBB`, `RRGGBB` or `#RGB`, and is stored as uppercase
`#RRGGBB`. Anything else isn't a colour.

**Clear paints** are drawn as glass wherever a swatch appears: the swatch
colour at 55% opacity over a faint checkerboard, with a soft white highlight
across the top. A clear with no swatch colour is drawn as clear (white) glass.
A paint is a clear when its name, split into words at anything that isn't a
letter, has the word "clear", ignoring case and accents: "Clear", "Flat
clear", "Clear Red", "Semi-Gloss Super Clear". "Unclear" and "Clearcoat"
aren't. Nothing is stored.

## Files references accept

A file is checked by its **contents**, not its name, except Markdown, which has
no signature.

| Kind | Recognised by | Stored as |
|---|---|---|
| JPEG | starts `FF D8 FF` | `image/jpeg`, `.jpg` |
| PNG | starts `89 50 4E 47 0D 0A 1A 0A` | `image/png`, `.png` |
| WebP | bytes 0–3 `RIFF` and 8–11 `WEBP` | `image/webp`, `.webp` |
| AVIF | bytes 4–7 `ftyp`, and bytes 8–11 `avif` or `avis`; or `mif1` or `msf1` with `avif` or `avis` among the compatible brands that follow (from byte 16 to the end of the `ftyp` box) | `image/avif`, `.avif` |
| HEIC | bytes 4–7 `ftyp`, and bytes 8–11 one of `heic heix heim heis mif1 msf1`, when it isn't AVIF | `image/heic`, `.heic` |
| PDF | `%PDF-` within the first 1,024 bytes, and at least one page opens | `application/pdf`, `.pdf` |
| Markdown | extension `md`, `markdown`, `mdown` or `mkd`, and valid UTF-8 | `text/markdown`, `.md` |

Limits:

- Files: up to 200 MB. Markdown files: up to 5 MB. Images: up to 300 megapixels.
- Empty files, folders and unreadable images are refused.
- Images must report a width and height greater than 0. Both are stored.

Error messages (keep the meaning; the wording can follow the platform):

- "“name” isn't a supported file. BenchBook accepts JPEG, PNG, WebP, HEIC and AVIF images, PDFs and Markdown files."
- "“name” couldn't be read. It may be damaged or empty."
- "“name” is too large. Files can be up to 200 MB, and Markdown files up to 5 MB."
- "“name” has too many pixels. Images can be up to 300 megapixels."

## Capture

Every way in (drop, paste, Add Files, the share target, a browser extension)
goes through one import path:

1. **Files**: check the file, hash it (SHA-256). If the project already has a
   reference with that hash, it's a duplicate: nothing is added and the user is
   told "“title” is already saved to this project." Otherwise copy the file into
   `Originals` under a new asset id, then save the asset and reference together.
   If saving fails, delete the copied file. When the capture says which page
   the file came from, such as the page an image was on, it's saved as the
   reference's source page, and the file's own address as its original address.
2. **Links**: http or https only, with a host. If the project already has a
   webpage link with exactly the same address, it's a duplicate, as for files.
   A YouTube or Vimeo address (see [Video links](#video-links)) becomes a
   `videoLink`, anything else a `webpage`. A new video link with a timestamp
   also gets a moment at that time. Webpage addresses that differ in any way
   are different links.

   A video link is matched by site and video id, whatever form its address
   takes (`youtu.be/<id>`, `youtube.com/watch?v=<id>`, `/shorts/<id>`,
   `m.youtube.com`, `player.vimeo.com/video/<id>`…); a video saved with exactly
   the same address is preferred. When the project already has the video:
   - Without a timestamp, it's a duplicate.
   - With a timestamp, a moment at that time is added to the saved video, with
     the capture's note as the moment's note and the capture's tags added to
     the video's. Nothing else about the video changes. The user is told
     "Added a moment at 12:34 to “title”." If the video already has a moment
     less than a second from it, nothing is added: "“title” already has a
     moment at 12:34."
   A **YouTube playlist link** (see [YouTube playlists](#youtube-playlists))
   that names no video, pasted or dropped into a project, isn't saved
   straight away: it opens the playlist sheet, where the user chooses the
   videos to add. From the share target or a browser extension, which can't
   ask, it's saved as a `webpage` as before; a browser's result then says
   "Saved the playlist’s link. To add its videos, right-click it in BenchBook
   and choose Add Videos from Playlist." A watch link that's in a playlist
   (`watch?v=<id>&list=…`) saves just that video.
3. **Text**: trimmed, refused if empty, cut to 100,000 characters, saved as a
   `textSnippet` with its source page if known.

A capture can carry tags and a note, which apply to every item in it. A batch
reports failures, duplicates and moments added to saved videos in one message
at the end: titled with the failures if there are any, else "Added a Moment"
or "Added N Moments", else "Already Saved to This Project". Successful items stay
saved even when others fail.

After a link is saved, its details are fetched in the background (see
[Link details](#link-details)). Saving never waits for the network.

The same file in two projects is two references with two assets. Only copying
a reference shares an asset.

### Browser extension

The Mac has a Safari extension, inside BenchBook.app. Its right-click menu has
Save Page to BenchBook, Save Image to BenchBook and Save Selection to
BenchBook. Each saves straight away, with no dialog, to the project last used
in BenchBook or in the extension. Save Page on a PDF saves the PDF file. The
toolbar button opens a panel to choose the project and add tags and a note.

- **Downloads**: the extension downloads images and PDFs itself, with the
  browser's cookies, so pages the user is signed in to work. Files can be up
  to 200 MB. Text keeps its line breaks.
- **Handing over**: like the Share extension, it never writes to the library.
  It leaves an envelope in the inbox, marked as from Safari, and starts
  BenchBook in the background.
- **Reading the inbox**: BenchBook skips an envelope folder that's a link,
  refuses an envelope file that's a link or larger than 1 MB, and ignores a
  named file that's a link or whose name has a `/` or is `.`, `..` or empty.
  The extensions only ever write real files, so anything else wasn't theirs.
- **Result**: after importing an envelope from Safari, BenchBook writes its
  result for the extension: saved (with the references added), already in
  this project, or failed with the reason. A moment added to a saved video is
  saved with no references (so there's no Change…, which would move the whole
  video) and the "Added a moment at…" sentence as its message, which the
  notice shows in place of the item; a moment already there is already in
  this project, with "“title” already has a moment at…" as its message. The extension waits up to 5 seconds
  for it. If none comes, it says "Sent to BenchBook", and BenchBook reports
  any problem itself when it imports. Because Safari shows the outcome,
  BenchBook doesn't also show an alert for duplicates or moments from Safari;
  it still does for failures.
- **Save Moment**: on YouTube and Vimeo pages (`youtube.com`, `vimeo.com` and
  their subdomains), Save Moment to BenchBook reads where the page's video is
  playing: the playing `<video>` in the page or any frame in it, else the
  largest. It saves, as an ordinary link capture, the video's address at that
  whole second: `https://www.youtube.com/watch?v=<id>&t=<s>s` or
  `https://vimeo.com/<id>#t=<s>s`. BenchBook then adds the moment to the video
  in the project, or saves the video with that moment (see Capture › Links).
  Nothing is saved, and the notice says why, when the page isn't a video
  ("Open a video to save a moment from it."), no video position can be read
  ("BenchBook couldn't find where the video is playing. Play it, then try
  again."), YouTube is showing an advert ("Wait for the ad to finish, then try
  again.") or the video is before its first second ("Play the video to the
  moment you want, then try again."). The toolbar panel offers the same as a
  checkbox when a moment can be read.
- **Change…**: after a save, the notice's Change… moves what was saved to
  another project, adds tags to its own, and adds the note after any note it
  has. After "already in this project", Change… saves it to another project.
- **Checks**: BenchBook checks every message from the extension: web
  addresses must be http or https, file names lose any folders and leading
  dots, and text, notes and tags are cut to their limits. Anything else is
  refused.

Windows plans an Edge and Chrome extension in a later phase; it should behave
the same way.

### Notes

A note is a reference of kind `note` that the user writes in BenchBook. It
needs a title or some text ("Write a title or some text for the note."). Its
body keeps line breaks and indentation, trimmed only at the ends.

## Markdown in notes

Notes are stored as plain text, as before, and shown with their Markdown
formatted (#129, #130). Apple's Markdown parser reads it; BenchBook draws the
blocks itself (`MarkdownNotesView` in BenchBookUI), on the Mac and on iPhone
and iPad alike.

Inline, anywhere in a block:

| Typed | Shows |
|---|---|
| `**bold**` or `__bold__` | **bold** |
| `*italic*` or `_italic_` | *italic* |
| `~~struck~~` | ~~struck~~ |
| `` `code` `` | `code`, in a monospaced font |
| `[text](https://example.com)` | text as a link that opens in the browser |
| `<https://example.com>` | the address as a link |
| `![text](https://example.com/a.jpg)` | text as a link to the picture (notes don't show pictures) |

Blocks:

| Typed | Shows |
|---|---|
| `# Heading` to `###### Heading` | a heading: levels 1 and 2 large and bold, 3 as a headline, 4 to 6 small and bold, with a little space above |
| `- item`, `* item` or `+ item` | a bulleted list; indent an item two spaces or more to nest it |
| `1. item` | a numbered list, starting from the first item's number |
| `- [ ] task` / `- [x] task` | a task list: an empty box, or a ticked box in the accent colour with the item struck through and secondary. The boxes only show; they aren't buttons |
| `> text` | a quote: secondary text beside a thin bar |
| ```` ``` ```` fences, or lines indented four spaces | a code block: monospaced, on a tinted rounded background, wrapping long lines |
| a GitHub table (`\| A \| B \|`, then `\|---\|---\|`) | a table: the header row semibold, a line under each row, a rounded border; `:--`, `:-:` and `--:` align a column leading, centred or trailing; a short row gets empty cells |
| `---`, `***` or `___` on a line of its own, after a blank line | a horizontal line |

- It follows CommonMark with GitHub's tables, task lists and `~~`: an
  underscore inside a word, as in `snake_case`, stays as typed, and a
  backslash escapes a mark (`\*` shows `*`). `---` straight under a line of
  text makes that line a heading, as CommonMark says.
- Lines typed one under another stay on their own lines; a blank line starts
  a new paragraph. Several blank lines count as one.
- Text in a block is selectable a block at a time.
- Text that can't be read as Markdown shows as it is, never as an error.
- **Which notes:** the Notes of projects, kits, aftermarket parts and paints;
  a reference's Note; a written note's text (references of kind `note`); and a
  build photo's Notes. Captured text snippets show exactly as captured.
- **Short places** show the note as formatted lines rather than blocks: a
  catalogue Notes column (its first line), a reference tile, an iPhone
  reference tile and an iPhone project's kit and part rows. A heading is a
  bold line, a list item starts with `•`, its number, `☐` or `☑` (nested
  items indented four spaces), a code block is monospaced lines, a table is a
  line per row with its cells joined by ` · ` (the header bold), a quote is
  its text, and a rule is left out.
- **Plain text:** where a note is shown as plain text, it reads as those
  lines without their formatting: a catalogue Notes column's tooltip, a build
  photo's caption (the first line of its notes), entry sheet captions made
  from a build photo's caption or a reference's Note, and a kit's notes in
  search results.
- **Search** reads the notes as stored. Its punctuation-free fallback (see
  Search) already finds "wings are" in `**Wings** are`.
- The Markdown toolbar (screens.md › Notes editor) wraps the selection:

  | Button | Shortcut | Puts round the selection | Nothing selected |
  |---|---|---|---|
  | Bold | ⌘B | `**` … `**` | inserts `**bold text**`, selecting "bold text" |
  | Italic | ⌘I | `*` … `*` | `*italic text*` |
  | Strikethrough | ⇧⌘X | `~~` … `~~` | `~~struck text~~` |
  | Code | ⌘E | `` ` `` … `` ` `` | `` `code` `` |
  | Link | ⌘K | `[` … `](https://)` | `[link text](https://)` |

  Afterwards the wrapped text is selected, so typing replaces it; for Link,
  `https://` is selected, ready to paste an address over. The placeholder
  words are translated.

  The block buttons work on whole lines, every line the selection touches:

  | Button | Does | On an empty line |
  |---|---|---|
  | Heading › Heading 1, 2, 3 (⌥⌘1–3) | puts `#`, `##` or `###` before each line, replacing another level's; the same level again takes it off | `## Heading`, selecting "Heading" |
  | Bulleted List | `- ` before each line | `- List item` |
  | Numbered List | `1. `, `2. `… before each line, skipping blank lines | `1. List item` |
  | Task List | `- [ ] ` before each line | `- [ ] To do` |
  | Quote | `> ` before each line | `> quoted text` |
  | Code Block | puts ```` ``` ```` fences round the lines | a fenced `code`, selected |
  | Table | inserts a two-column table after the caret's line: `\| Column \| Column \|`, `\| --- \| --- \|`, `\|  \|  \|`, selecting the first "Column" | the same |
  | Horizontal Rule | inserts `---` after the caret's line | the same |

  A line's indent is kept. Any other block mark the line had (a bullet, a
  number, a box, a heading's `#`s or a quote's `>`) is replaced; when every
  line already has this button's mark, the marks are taken off instead, so a
  second click undoes the first. Code Block, Table and Horizontal Rule put a
  blank line before and after what they insert, so it stands apart from the
  text round it. Afterwards the changed lines are selected, or the
  placeholder to type over.
- **Printing (#131):** Print… (⌘P) in the Notes editor and the Note editor
  prints the note as the Preview draws it, not its Markdown, with the print
  panel's usual choices (Save as PDF among them). The first page is headed
  by the editor's header in large bold type (the project's name, the kit's
  name and so on, or a written note's title, "Note" when it has none), the
  kind of notes below it in secondary text (Kit Notes, Reference Note; "Note"
  under a written note's title), and a line. The note follows with the
  Preview's spacing, in light colours whatever the app's appearance, on the
  paper size and margins of the page setup. Pages break between blocks and
  between list items; a block too tall for a page (a long table or code
  block) is cut where the page ends, and starts on a new page unless at least
  a quarter of the page is left. It prints what is typed, saved or not.
  Print… is dimmed while there's nothing but spaces.
- **Scrolling together:** in Split, scrolling the Markdown scrolls the
  Preview the same way down: a quarter of the way down the Markdown shows a
  quarter of the way down the Preview, the top with the top and the bottom
  with the bottom. Scrolling the Preview leaves the Markdown where it is.
- In a numbered list the numbers line up on the right, each as wide as the
  list's widest number, so 9. sits under 10..

## Build photos

A project's Build Photos section holds the user's own photos of the build,
apart from its references.

- **Adding**: drop, paste, Add Photos… (file picker), Import from Photos…
  (the system photo picker, which needs no access to the whole library), or a
  photo taken with an iPhone or iPad camera (Continuity Camera: Take Photo
  with iPhone in the Build Photos toolbar or a picture's buttons, or File ›
  Import from iPhone or iPad). A camera photo goes to the editor's picture when a kit
  or aftermarket editor is in front, otherwise to Build Photos when it's
  showing in the front window; with neither, the menu item is unavailable.
  Its original name is "Camera Photo". Document scans aren't taken. Windows
  has no equivalent and can leave this out.
  While Build Photos is showing, drops and pastes go there instead of
  References. Each file is checked like a reference file, and only images are
  accepted: anything else is reported as "“name” isn't a photo." The original
  is copied byte for byte, location data included.
- **Duplicates**: a file whose SHA-256 matches one of the project's build
  photos is refused: "“name” is already in this project's build photos." The
  same file can still be a reference too.
- **Date taken**: EXIF `DateTimeOriginal`, else `DateTimeDigitized`, read as
  local time; else when it was added.
- **Stage**: new photos are `wip`. Mark as Completed and Mark as WIP change it
  for every selected photo.
- **Caption**: the first non-empty line of the notes. Without notes the photo
  shows its date taken.
- **Project photo**: one picture per project, shown small in the project's
  window title area and at the start of its row in the sidebar. It is a build
  photo or an image reference with a saved file (Set as Project Photo on
  either; a star marks it in its grid). Deleting it, or moving it to another
  project or to References, clears it.
- **Box notes**: drawn and numbered as on reference images.
- **Opening**: the image viewer, whose previous and next step through the
  project's build photos in grid order. Opening one of 2–4 selected photos
  compares them.
- **Export…**: asks for a folder and saves copies named
  `YYYY-MM-DD caption.ext` (date in local time; `/ : \ ? % * | " < >` and line
  breaks become spaces; at most 80 characters of caption), adding " 2", " 3"
  and so on rather than overwriting. **Remove location data** is on by default:
  the copy leaves out GPS metadata without re-compressing the pixels. The
  originals in the library are never changed.
- **Move to References**: turns build photos into image references in the
  same project. Each keeps its stored file (the same asset, not a copy), its
  box notes (the same records, now on the reference: both use image
  coordinates), its tags, and its date taken as the reference's capture date;
  `createdAt` is kept. The caption (first non-empty line of the notes) becomes
  the title, and the lines after it the note, so nothing appears twice. The
  stage is dropped, as references have none. A moved project photo stops
  being the project photo. A photo whose SHA-256 matches one of the project's
  references stays a build photo: "“caption” is already in this project's
  references, so it wasn't moved." (or "3 photos are already in this
  project's references, so they weren't moved."), under the title "Some
  Photos Stayed in Build Photos". The others still move. All moves are saved
  together, or none are. There's no moving from References to Build Photos,
  and no copying either way.

## Competition entry sheet

A project can have one entry sheet: a PDF to hand in with the model at a
competition, following what judges ask for in "accuracy to references" (the
Model Expo guide, for example): a cover sheet, the work done, and the
references for the colour scheme. The kit's paper instructions go in the
folder separately, so the PDF doesn't include them.

- **Opening**: the sheet has its own window, as it's used once or twice in a
  build rather than every session: Project › Entry Sheet… (⌥⌘E), Entry
  Sheet… when right-clicking a project, or the project header's Entry Sheet
  button, which shows once the project has a sheet.
- **Starting**: Start Entry Sheet in that window makes the sheet, or Add to
  Entry Sheet when right-clicking build photos or image references, which
  starts it if needed, adds them and brings the window forward. Nothing is
  stored until then. Edits are saved as the user types, once typing pauses,
  and when the window closes.
- **Cover**: the model name (blank uses the project's name), then for each
  of the project's kits, in the order they were added, its Manufacturer
  (brand), Kit (name), Scale and Kit number from the Kits tab, then the class (`open` or `outOfBox`, shown as Open and
  Out of Box), the show's category code, the entry number and the entrant's
  name. Blank fields aren't printed, so an anonymous sheet has no name line.
  Then the project photo (if there is one and Show the project photo is on;
  its box notes aren't drawn), "About the model" text, and "The kit's
  instructions are enclosed." unless that's turned off.
- **Work done**: until the user edits it, the list is made from the project.
  Each aftermarket part that's owned and WIP or Built gives one line, by
  name: `• <manufacturer> <name> (<number>) · <type>,
  <material>`, leaving out the number, a type of Other and a missing
  material. When the project has more than one kit, each kit comes first, as
  `• Parts from <kit>`. Once edited, the text is stored as typed, and an
  emptied list stays empty. Fill In from Project goes back to the made list.
  **Built out of the box** replaces the list with "Built from the kit with no
  changes or additions." The list is kept, for if it's turned off again.
- **Pictures**: build photos go under Work Done; image references (not PDFs or
  other kinds) under Colour Scheme and Markings, after the finish notes. Each
  is chosen from the project, at most once, and printed in the order the user
  sets, with a caption. A build photo's caption starts as its caption (the
  first line of its notes), a reference's as its note. Box notes are drawn on
  the picture, numbered as in the image viewer, and their text is listed under
  the caption: "1. Seam filled".
- **Deleting** a photo or reference takes it off the sheet. Deleting the
  project deletes the sheet.
- **Export PDF…** saves `<project name> Entry Sheet.pdf` (the name cleaned as
  for a project file). The sheet beside the form shows the same PDF.

### Entry sheet PDF

Black on white, for printing, on the system's default paper size (A4 in
Australia; Windows: the default printer's paper, else A4), portrait, with
48-point margins. Pages, in order:

1. **Cover**: the model name (24 pt bold), each kit's filled fields
   ("Manufacturer: Tamiya", "Kit: Mosquito FB Mk.VI", "Scale: 1:48",
   "Kit number: 61062"), then the entry's ("Class: Out of Box", Category, Entry
   number, Entrant), all 12 pt with the label semibold, then the
   project photo, "About the Model" with its text, and the instructions line
   (11 pt italic, grey).
2. **Work Done**, on a new page: the out-of-the-box line or the list
   (11 pt), then the build photos.
3. **Colour Scheme and Markings**, straight after, only when there are finish
   notes or reference images: the finish notes, then the images.

- Headings are 16 pt semibold and stay on the same page as the start of what
  follows them.
- Pictures are centred, as wide as the margins allow but no taller than 42%
  of the space between them (45% for the cover photo), and never scaled up by
  more than 1.5 times. A picture that doesn't fit what's left of a page
  starts a new one. A picture whose file can't be read is left out.
- Text that doesn't fit carries on over the next page.
- Every page has a footer, centred, 8 pt grey: the model name, category and
  entry number, joined with " · ", then " — Page 2 of 4". That way, loose
  pages can be matched up.

Fonts are the system's, so the text wraps a little differently on each
platform. That's fine; the order and contents are what matter.

## Moving and copying references

- **Move to project**: the reference changes project and keeps everything.
- **Copy to project**: a new reference with a new id that keeps title, note,
  text, links, capture date, tags, video moments, link details and markups
  (new ids, same values and creation dates). It **shares** the original's asset,
  and its poster file is copied under the new reference id.
- Either way, a reference whose file the target project already has (same hash)
  is skipped and reported.

## Deleting

| Deleting | Also deletes | Never deletes |
|---|---|---|
| Project | its references, project paints, build photos and entry sheet | kits and aftermarket parts (they stay in their catalogues, in no project, with their status), paints, tags |
| Reference | its tag links, video moments, markups, poster file and place on the entry sheet; clears the project photo if it was that | the asset, unless nothing else uses it |
| Build photo | its tag links, box notes and place on the entry sheet; clears the project photo if it was that | the asset, unless nothing else uses it |
| Tag | its links | references, build photos |
| Paint | its ownership record, and a mix's recipe lines | — refused while any project paint or recipe uses it |
| Aftermarket part | — | its picture asset, unless nothing else uses it; projects (it leaves its project) |
| Kit | — | its picture asset, unless another copy or anything else uses it; projects (it leaves its project) |

- An asset is unused when no reference, aftermarket item, build photo or kit
  points to it.
  Deleting an unused asset deletes its original and thumbnail.
- Refusing to delete a paint names the projects using it, or the mixes:
  "*Tamiya XF-2 Flat White* is in the recipe for Custom Faded Sky Grey. Take
  it out of those mixes first."
- Deleting kits a project uses still asks once, and names the projects:
  "It's used by the project “Cobra”." Removing a kit from a project never
  deletes it, so it doesn't ask.
- Deleting a project first shows what goes with it, e.g. "12 references,
  3 image notes, 2 PDF markups, 8 paints from its paint list and 5 build
  photos". The message adds that its kits and aftermarket parts stay in
  their catalogues.

**Delete Library** (in Settings › Library) removes the whole library:
every project, reference, kit, paint, tag and saved file. It first warns
with what will go, with counts and space used, and when the library was last
backed up. Back Up and Delete… makes a backup, checks it, and deletes only if
that worked. Delete Without Backup asks again. BenchBook then quits and
reopens with a new, empty library, and says so. Backups, libraries kept from
earlier restores, settings and tips are kept; the welcome sheet doesn't
appear again, but Get Started does, as the library is empty. How the files
are handled is in [library-format.md](library-format.md#deleting-the-library).

**Clean up** (in Settings) removes leftovers from interrupted work: unused
assets, files in `Originals` or `Thumbnails` with no asset, leftover partial
files, and posters with no reference.

## Exporting and importing a project

Moves one project, with everything it holds, to another library: another Mac,
a Windows PC, or the same library later. The file format and the merge rules
are in [Project file](library-format.md#project-file); in short:

- **Export Project…** saves one project as a `.benchbookproject` file. Kit
  and part prices, paint ownership and the entrant's name on the entry sheet
  are left out unless the user ticks "Include kit prices, paint ownership and
  your name".
- **Import Project…** adds the file's project to the library. Paints already
  in the catalogue and tags already in the library are used, not duplicated or
  changed. A kit or aftermarket part another project is using stays there.
- If the library already has that project (same id), the user chooses
  **Replace** or **Keep Both**. Keep Both adds a copy named "… Copy", sharing
  the same files.
- A file that's damaged, not a project file, or from a newer format changes
  nothing.
- **Favourites** (#106) don't travel: a project file never says whether a
  project is a favourite, and an imported project isn't one. Replace keeps
  whether the replaced project was; Keep Both's copy isn't one.
- **Several files at once** (#104): Import Project… can take several project
  files. They import one after another, each in its own save, so a file that
  can't be imported is skipped without undoing the others, and paints, tags
  and kits one file added are found, not added again, by the next. A project
  already in the library asks Replace, Keep Both or Skip, with "Do this for the
  rest" when more files are left. A second file of the same project in one
  import counts as already in the library. One file behaves as before.

## Sorting

Text sorts use "natural" order, which ignores case and compares runs of digits
as numbers, so XF-2 comes before XF-10 (Windows: `StrCmpLogicalW` or an
equivalent comparer).

- Projects in the sidebar: the user chooses Name (A to Z), Date Created
  (newest first), Last Updated (most recent first) or Status (Researching,
  In Progress, Paused, then Completed; a project with no status stored is
  Researching). Projects with the same date or status are in name order.
  The choice is remembered, and starts as Name. It's stored as `name`,
  `dateCreated`, `lastUpdated` or `status`.
- References in a project: by capture date, newest first.
- Kits: by brand, name and number, then the order they were added, so copies
  stay together. Status sorts BNIB, Opened, WIP, Built, then kits that aren't
  owned. Ratings sort highest first; empty ratings and prices sort last.
- Paints: by brand, then code.
- Project paints: colours with no paint chosen first (by shown standard), then paints
  by brand and code.
- Aftermarket parts: in the catalogue, by brand, name and number, then the
  order they were added; status, rating and price sort as for kits. In a
  project's Aftermarket tab, by name, then the order they were added.
- Build photos: completed first, then work in progress; each newest taken
  first. Work in progress is grouped by day.

### When a project was last updated (stored)

A project's `updatedAt` is when the user last changed the project or anything
in it. Each save of the user's own edits sets it to now for every project
touched, which includes:

- editing the project's details or status, or choosing its project photo
  (but not adding it to or removing it from Favourites, which is the user's
  own marker, not work on the build);
- adding, editing, moving, copying or deleting its references, build photos,
  notes, markups, paints or aftermarket items;
- changing its entry sheet;
- adding a kit to it or removing one (moving a kit updates both projects);
- adding or removing tags on its references or build photos.

Moving a reference updates both projects.

Editing a kit, including a status change that follows the project, doesn't
change it by itself. These don't change it either: fetching link or video
details, suggested tags, and
changes to tags themselves (creating, renaming, colouring, merging or deleting
a tag). A new project's `updatedAt` equals its `createdAt`.

Code: `Services/ProjectActivity.swift` (`touchEditedProjects`).

## Search

One search field covers the whole library. It finds projects, kits, paints,
aftermarket items, references and build photos, with references and build
photos grouped by project ("F-16 — 3 references, 2 build photos").

- The query is split on whitespace. An item matches when **every** word is
  found in at least one of its fields.
- A word is found in a field when the folded field contains the folded word.
  Folding ignores case, accents and full-width forms. If that fails, both are
  compared with everything except letters and digits removed, so "f16" finds
  "F-16" and "xf54" finds "XF-54".
- Tags chosen as tokens in the field narrow the results to references and
  build photos with every chosen tag, and hide projects, kits, paints and
  aftermarket items. Choosing a tag in the sidebar shows the same results.

Fields searched:

| Item | Fields |
|---|---|
| Project | name, subject, its kits' brand, name, scale and number, markings, notes |
| Kit | brand, name, number, notes. Each copy is listed. |
| Paint | brand, range, code, name, standard, notes |
| Aftermarket part | product name, manufacturer, product number, type name, material name, scale, fits, notes, product page host. Listed under its project, or on its own when it's in none. |
| Reference | title (or the fallback title), kind name, tags, file name, source link, text, note, channel, site name, description, image note text, PDF markup text, video moment title and note |
| Build photo | caption, "Build Photo", stage name, tags, file name, the whole notes, box note text |
| Checklist item | its text. Listed under its project, in checklist order. |

Each reference result lists the parts that matched, labelled ("Box 2",
"Highlight 3", "1:23", "Description"), with a short excerpt and the matched
words in bold. Results with a title match come first, then newest first.

A reference's fallback title, in order: its title; its file name; the first
line of its text (up to 120 characters); its source page's host; its kind name.

## Filters

In a project's gallery, the filter bar picks one kind and any number of tags.
A reference shows when it has the kind (if one is chosen) and **every** chosen
tag. Filters aren't saved.

## Sorting references

Each project keeps its own References sort (#116), saved with the project
and carried in project files:

- **Name**: the fallback title above (what's under each tile), compared as
  Finder does: case is ignored and numbers by value, so "Decal 2" comes
  before "Decal 10". Ascending is A to Z.
- **Date Added**: by `capturedAt`. Ascending is oldest first. This is the
  default, descending (newest first), as before sorting existed.
- **Custom Order**: the order set by dragging. It has no direction.

Choosing Name or Date Added starts it in its own direction (Name ascending,
Date Added descending); choosing the sort already chosen changes nothing.
Ties go by `capturedAt` oldest first, then id; descending reverses the whole
list, ties included.

The custom order:

- References with a place (`sortIndex`) come first, by place; those without
  one follow, oldest added first. So a new reference, or one moved in from
  another project (which loses its place), joins the end.
- Dragging tiles in the grid, one or a whole selection, moves them beside
  the tile they're dropped on: before it over its left half, after it over
  its right half, keeping their own order. A line in the gap shows where.
  Dropping where they already are changes nothing.
- While sorted by Name or Date Added, a drag switches to Custom Order,
  starting from the order on screen.
- While filtered, the moved tiles land next to the target; hidden references
  keep their places around them.
- Move to Start and Move to End (right-click) put the tiles before the first,
  or after the last, of the tiles showing that aren't being moved.
- Rearranging gives every reference in the project a place, 0, 1, 2…,
  writing only those whose place changed.

Sorting and rearranging change no `updatedAt`, on the project or its
references: they arrange the project, they aren't work on the build.

The Paints screen filters by brand, range, type and Owned Only, together.
The Type menu lists All Types, each type that some paint has with its count,
then Not Set with its count. The paint picker has the same Type menu, without
counts. Filters aren't saved.

The sidebar can show projects of one status or all of them. That choice is
remembered, as is the sort order (see Sorting).

## Checklist

Each project can have a checklist (#120): lines of text with a tick box, for
things to check or do ("Research paint", "Check aftermarket for the chosen
option"). It belongs to that project only.

- **Adding**: type in the field at the foot and press Return. The item goes
  at the end, and the field stays ready for the next. Text is one line,
  trimmed, up to 500 characters; blank text adds nothing.
- **Ticking** an item strikes its text through and dims it. Ticking again
  unticks it.
- **Editing**: click the text and type; the change is saved on Return or
  when the field is left. Clearing the text deletes the item.
- **Deleting**: the Delete key deletes the selected items, or right-click ›
  Delete. No confirmation: an item is one line.
- **Reordering**: drag items in the list. While ticked items are hidden, the
  shown ones move among themselves and the hidden ones keep their places.
  Every item is then renumbered 0, 1, 2….
- **Hide Ticked** hides ticked items, for every project; remembered.
- Whether the panel is showing is remembered, one setting for every project.
- Adding, ticking, editing, reordering and deleting items count as work on
  the project: they change its `updatedAt`.
- Deleting a project deletes its checklist. Project files and backups carry
  it.

## Link details

When link details are turned on (the default), BenchBook fetches them for new
links, and for links that have never been fetched (the `…FetchedAt` field is
missing) when it opens. "Refresh" fetches again on request even when the
setting is off.

- A fetch that finds the item gone or private (an HTTP 4xx answer) records the
  attempt, so it isn't retried at every launch.
- A fetch that fails because the app is offline or the server has a problem (5xx)
  records nothing, so it's tried again next time.
- A fetched title replaces the stored one only if the stored one is missing, is
  a bare link or host, is "YouTube", or ends in " - YouTube" or " on Vimeo".
  It never replaces something the user typed.
- Every request has a 20-second timeout and sends `Accept-Language: en`.
- The poster or preview is saved to `Posters/<reference id>.jpg`. If no image
  downloads, any earlier one is kept.

### Video links

Recognised addresses:

- `youtu.be/<id>`
- `youtube.com`, `www.`, `m.`, `music.` and `www.youtube-nocookie.com`:
  `/watch?v=<id>`, or `/shorts/`, `/live/`, `/embed/`, `/v/` followed by `<id>`
- `vimeo.com`, `www.vimeo.com`, `player.vimeo.com`: the last all-digit path
  segment is the id

A YouTube id is 1–64 letters, digits, `-` or `_`.

The timestamp comes from the `t` or `start` query item, or a `#t=` fragment.
Accepted forms: `90`, `90s`, `1m30s`, `1h2m3s`, `1:30`, `1:02:03`.

To play at a moment: YouTube
`https://www.youtube.com/watch?v=<id>&t=<whole seconds>s`; Vimeo
`https://vimeo.com/<id>#t=<whole seconds>s`. Times show as `0:45`, `12:03` or
`1:02:03`.

**Moments** are added from a timestamped link (see Capture › Links) or typed
in the video's details, where they can also be edited and deleted. Each
change saves straight away. A typed time takes the timestamp forms above,
trimmed, and is cut to whole seconds (`90.7` is 1:30). It's refused, with the
message shown under the field, when:

- it can't be read: "“soon” isn't a time. Enter one such as 1:23 or
  1:02:03." (empty: "Enter a time, such as 1:23 or 1:02:03.")
- the video's length is known and the time is after it: "The video is only
  12:03 long."
- another moment of the same video is less than a second from it: "This video
  already has a moment at 1:00."

The title and note are optional, trimmed, and saved as nothing when blank.
Adding, editing or deleting a moment updates the video's and its project's
last-updated time. Deleting asks first.

**Chapters**: a YouTube description often lists chapters, one per line. A
chapter line starts with a time, after optional spaces, one bullet
(`-`, `–`, `—`, `•`, `*`, `·`, `▶`, `►`, `▸`, `>`) and one `(` or `[`. The time
is `M:SS`, `MM:SS`, `H:MM:SS` or `HH:MM:SS` (the first part one or two
digits, each later part two digits under 60), optionally followed by `)`, `]`
or `:`. Then whitespace or one
of `-`, `–`, `—`, `:`, `|` must follow, then the title: the rest of the line
after spaces and one such separator, trimmed, cut to 200 characters, and not
empty. As on YouTube, a list starts at the first chapter at 0:00, runs while
each chapter starts after the one before, and counts only with at least three
chapters. The video's details offer to add, as titled moments with no note,
the list's chapters except the one at 0:00, any past the video's length, and
any less than a second from a moment the video has. They're never added
without asking. Vimeo descriptions aren't fetched, so this is YouTube only.

**YouTube details**: oEmbed (`https://www.youtube.com/oembed?url=<watch url>&format=json`)
for title, channel and channel URL; then the watch page for length
(`"lengthSeconds":"N"`, else `<meta itemprop="duration">` as ISO 8601),
publish date (`<meta itemprop="datePublished">`, else `"publishDate"`),
description (`"shortDescription"`, cut to 5,000 characters) and any missing
title or channel. These requests send the cookie `CONSENT=YES+1`, which skips
the cookie-consent page in some regions. An oEmbed refusal isn't final, because
videos that can't be embedded still have a watch page. If neither gives a title
or a length, the video counts as not found. Poster: `i.ytimg.com/vi/<id>/maxresdefault.jpg`,
else `hqdefault.jpg`.

### YouTube playlists

A playlist link is a YouTube address (the hosts above and `youtu.be`) with a
`list` query item of 2–64 letters, digits, `-` or `_`. Mixes (ids starting
`RD`) and personal lists (`WL`, `LL`, `LM`) are ignored, because they can't
be read without signing in or change each time. It names no video when it
isn't also a video link, such as `youtube.com/playlist?list=<id>`.

Any video link or webpage whose address has a playlist offers **Add Videos
from Playlist…** on its right-click menu, which opens the same sheet. So a
playlist link saved from the browser, or a video saved while watching a
playlist, can still bring in the rest.

There's no keyless YouTube API for playlists, so BenchBook reads the
playlist's page, `https://www.youtube.com/playlist?list=<id>`, as it reads a
watch page (same cookie, at most 5 MB, public addresses only). The page's
`ytInitialData` script object holds the videos:

- `lockupViewModel` with `contentType` `LOCKUP_CONTENT_TYPE_VIDEO` (or none):
  id `contentId`; title `metadata.lockupMetadataViewModel.title.content`;
  channel the first metadata row's first part's `text.content`; length the
  `thumbnailBadgeViewModel.text` on its poster, such as `13:41`.
- The older `playlistVideoRenderer`: `videoId`, `title` (`simpleText` or its
  `runs` joined), `shortBylineText`, `lengthSeconds`.

Videos with no title (private or deleted ones) are left out, a video listed
twice appears once, and the order is the playlist's. The title is
`playlistMetadataRenderer.title`. YouTube's page lists the first 100 videos;
a `continuationItemRenderer` or `continuationItemViewModel` means there are
more, which BenchBook doesn't fetch. At most 200 are kept. A page with no
`ytInitialData` (a consent page, or YouTube changed it), a server error, or
no network is "couldn't reach"; a 4xx or a playlist with no videos is
"private, empty or no longer on YouTube".

The chosen videos are saved as ordinary video links, one capture, each as
`https://www.youtube.com/watch?v=<id>` with the title the playlist gives the
video, then their details are fetched as for any new link.
Nothing records that they came from a playlist. Videos the project already
has (matched as in Capture › Links) can't be chosen.

**Vimeo details**: oEmbed (`https://vimeo.com/api/oembed.json?url=https://vimeo.com/<id>&width=1280`)
for title, channel, length, upload date (`2013-10-15 14:08:29`, UTC) and poster.

BenchBook never downloads videos.

### Webpages

- Request the page with `Accept: text/html,application/xhtml+xml,*/*;q=0.8` and
  the honest `User-Agent: BenchBook (link preview)`. Sites that refuse automated
  requests just get no preview. Never get around a site's checks.
- If the response is an image, it's its own preview.
- Read only the first 1 MB, and only the part before `</head>`. Never run the
  page's scripts.
- **Limits**: stop reading a download at its limit rather than reading it all
  first: the page 1 MB, a preview image or icon 10 MB, a YouTube or Vimeo page
  or poster 5 MB. Requests time out after 20 seconds.
- Pages are read as UTF-8, whatever charset they declare. Bytes that aren't
  UTF-8 become the replacement character (�). A page with no `</head>` is read
  to the end of what was downloaded.
- **Kept text**: a title, site name or channel name keeps its first 300
  characters, a page description 2,000 and a video description 5,000.
- **Public addresses only** for anything a website chose: follow a redirect
  only to an http(s) address on the public internet, and fetch preview images,
  icons and video posters only from one. Otherwise there's no preview. Not
  public: `localhost` and other names without a dot; names ending `.local`,
  `.localhost`, `.internal`, `.lan`, `.localdomain` or `.home.arpa`; private,
  loopback, link-local, carrier-grade NAT, multicast and reserved IP addresses
  (IPv4 and IPv6, including IPv4 written as IPv6); and numeric hosts in other
  forms (`127.1`, `2130706433`, `0x7f.0.0.1`). The link the user saved may
  itself be on their own network.
- **Title**: `og:title`, `twitter:title`, else `<title>`.
  **Site name**: `og:site_name`, `application-name`, `apple-mobile-web-app-title`.
  **Description**: `og:description`, `description`, `twitter:description`,
  with whitespace collapsed and cut to 2,000 characters.
- **Preview images**, tried in order: `og:image:secure_url`, `og:image`,
  `og:image:url`, `twitter:image`, `twitter:image:src`, `image`,
  `<link rel="image_src">`. Only http(s), resolved against the final address.
  An image must be at least 100 px on its shorter side. It's stored scaled to
  960 px at most on its longer side.
- **Icons**, used only when no preview image works: Apple touch icons first,
  then other `rel="icon"` links by size, then `/apple-touch-icon.png` and
  `/favicon.ico`. SVG icons are skipped. An icon must be at least 64 px, and
  it's stored at 192 px at most. Icons are shown at their own size, not
  stretched to fill a tile.
- Stored as JPEG at quality 0.82, or PNG when the image is transparent.

The aftermarket editor's "Use Image from Product Page" uses the same preview
image rules on the product URL, without falling back to icons, and stores the
result as the item's image asset.

## Scales

A scale is stored as text, written "1:n" (#117). Typing the second half of
the ratio is enough:

- A whole number from 1 to 9999 without a leading zero becomes "1:n":
  `72` → `1:72`, `350` → `1:350`.
- "1/n" or "1:n", with any spaces around the separator, becomes "1:n":
  `1/72`, `1 : 72` → `1:72`.
- Anything else is kept as typed, trimmed: `HO`, `1:72 & 1:48`, `0`, `072`,
  `2:72`.

It's applied when the field is left or Return is pressed, so the field shows
what will be saved, and again on saving: in the kit and aftermarket
editors, and when kits and parts are imported from a CSV file. Scales already
in the library aren't changed until they're edited.

## Kits

The Kits catalogue belongs to the library. Each entry is one physical kit, so
two boxes of the same kit are two entries. There's no quantity.

### Same kit (stored)

Two entries are the same kit when either:

- both links are Scalemates addresses and their keys match. The key is the
  host without `www.` plus the path, in lowercase, without a trailing slash
  or query: `https://www.scalemates.com/kits/Italeri-1234--100/?x=1` →
  `scalemates.com/kits/italeri-1234--100`; or
- brand, number and scale all match after folding: lowercase, with every
  whitespace character removed, and the scale tidied as when it's typed
  ([Scales](#scales)), so "72", "1/72" and "1:72" match. The number must not be empty: without one,
  brand and scale alone would make every unnumbered kit of that brand and
  scale the same. Two empty scales match.

Owning the same kit twice is normal. Adding one by hand says "You already have
2 of this kit. This adds another." and still adds it. **Add Another Copy**
makes a new entry with the same brand, name, scale, number, link and picture,
owned and BNIB, with no price, rating, sale details or notes.

### Status and rating (stored)

- Status is `bnib`, `opened`, `wip` or `built`, shown as BNIB, Opened, WIP and
  Built. Unknown values show as BNIB and are kept until the user picks one.
- A kit that isn't owned shows "Not Owned" instead of its status, and the
  status can't be edited. The value is kept.
- Rating is a whole number from 1 to 5. Anything else reads as no rating.

### Prices (stored)

Prices are in the library's one currency, which isn't stored, and are shown in
the device's currency format. Typed or imported prices are read like this:

- Currency symbols, letters and spaces are ignored. A minus sign makes it
  unreadable.
- With both `.` and `,`, the last one is the decimal point.
- One separator used more than once groups thousands: `1,250,000`.
- One separator used once is the decimal point, unless it has one to three
  digits before it (not just `0`) and exactly three after: `1,250` is 1250,
  `0.250` is 0.25, `25,00` is 25.
- Files and backups write a plain number with a full stop and two decimals:
  `18.50`.

### Import

Reads a Scalemates stash export or BenchBook's own kits export. A file with a
`BenchBook ID` column is BenchBook's own. Columns are found by name, in any
order and case; other columns are ignored. Parsing is as for paint CSV.

| Column | Header names |
|---|---|
| ID | benchbook id |
| Brand (required) | brand, manufacturer |
| Name (required) | title, name |
| Scale | scale |
| Number | number, kit number |
| Type | type |
| Price Paid | price, price paid |
| Link | link, url |
| Owned, Status, Rating, For Sale, Sale Price, Notes | owned; status; rating; for sale; sale price; notes. Read from BenchBook files only. |
| Part Type, Material, Fits | part type; material; fits. For aftermarket parts. |

- **Kits and parts.** The Type column sorts each row, in any case:
  - `Static model kits`, or no Type: a kit.
  - Containing "decal" or "marking": an aftermarket part, Decals.
  - Containing "mask": a part, Masks.
  - Containing "detail", "conversion", "aftermarket", "update set" or
    "accessor": a part, typed as in [Aftermarket › Import](#import-1).
  - Anything else (books, tools, paints) is skipped and counted by its type.

  Kits and parts are imported the same way, each into its own catalogue,
  and are counted separately.
- A row without a brand or name is reported and skipped. A bad link or price
  is reported and left out; the rest of the row is imported.
- **Scalemates files.** Each row is one owned kit. Rows for the same kit are
  grouped. Rows and library entries with neither a number nor a Scalemates
  address are also the same kit when brand, name and scale fold the same.
  For each group:
  1. Owned entries for the kit count first, oldest first.
  2. If there are more rows than owned entries, entries that aren't owned
     become owned, oldest first.
  3. New entries are added for any rows left: owned, BNIB, no rating.
  4. Brand, name, scale, number and link are set from the group's first row
     on every matching entry. Empty values in the file never clear one.
  5. Rows are paired with entries in that order. A row's price fills its
     entry's Price Paid only if it has none. `0` means not entered.
  6. Status, rating, For Sale, Sale Price, notes and picture never change.

  Importing the same file again adds nothing, and import never deletes kits
  or lowers how many copies there are.
- **BenchBook files.** A row whose ID is in the library updates that entry;
  any other row is added, keeping its ID if it has one. Every column the file
  has is applied, except that an empty scale, number, link or price never
  clears one. Owned and For Sale
  are true for `yes`, `y`, `true`, `1`, `x`, `✓` or `✔`. Status must be BNIB,
  Opened, WIP or Built (any case); empty leaves it as it is, and BNIB for a new
  kit. Rating must be 1 to 5; empty means no rating. Other values are reported
  and that field is left as it was.
- The whole file saves at once: it all imports, or nothing does.
- The summary: "Added 3 Kits and Updated 1", then "Already in your catalogue:
  110.", "Skipped 2 rows for things other than kits and aftermarket parts:
  Books 2.", and up to ten problems. With parts too, the title is "Imported
  Kits and Aftermarket Parts" (or "Added 3 Parts", "No Parts Added" for a
  file of parts), and the message has a line each: "Kits: 3 added, 1 updated,
  110 already in your catalogue." and "Aftermarket parts: 2 added, 0 updated,
  5 already in your catalogue."

Test file: [fixtures/kits-scalemates.csv](fixtures/kits-scalemates.csv), a
made-up stash with two copies of one kit, two single kits and three
aftermarket rows.

### Export

- Columns: `BenchBook ID,Brand,Title,Scale,Number,Type,Price,Link,Owned,Status,Rating,For Sale,Sale Price`,
  plus `Notes` only if the user asks.
- Type is always `Static model kits`. Owned and For Sale are `Yes` or empty.
  Status is BNIB, Opened, WIP or Built; an unknown stored status is written as
  it is.
- One row per entry, sorted by brand, number and scale, then the order they
  were added. Pictures aren't included.
- Quoting and line endings as for paint CSV. File name:
  `BenchBook Kits YYYY-MM-DD.csv`.
- Whether Scalemates can import this file is untested.

### Kits in projects (stored)

A project uses kits from the catalogue. A kit is in one project at most, since
each entry is one box.

- **Choosing**: Add from Kits… and the new-project sheet list only kits that
  aren't in a project. Move to Project (on the Kits screen) moves a kit from
  one project to another in one step. New Kit… adds a kit to the catalogue and
  the project. In the new-project sheet it's added to the catalogue straight
  away, even if the project is cancelled.
- **Removing** a kit from a project leaves it in the catalogue, in no project,
  with its status.
- **Summary**: the line under a project's name, in the sidebar and its window,
  is its one kit's brand and scale, or the number of kits, then its subject,
  skipping empty parts: "Italeri · 1:72 · AH-1W", "2 kits · Normandy".
- **Status follows the project**. Owned kits move forward, never back:

| What happens | Kit status |
|---|---|
| Project set to In Progress, or a kit added to an In Progress project | BNIB or Opened → WIP |
| Project set to Completed, or a kit added to a Completed project | anything but Built → Built |
| Researching or Paused | No change |

  Moving a project out of Completed leaves its kits Built. Kits that aren't
  owned don't change. An unknown stored status only changes for Completed.
  The user can set any kit's status by hand afterwards.
- **Needed**: a kit is needed when it isn't owned and its project isn't
  Completed. Needed kits are on the Shopping List.
- The Kits screen's Show filter adds **Not in a Project** and **Needed**.

### Upgrading from schema 3 (stored)

Projects used to have their own manufacturer, scale and kit number. The
upgrade to 4.0.0 adds whichever are filled in to the end of the project's
notes, after a blank line, e.g. `Kit: Italeri · 1234 · 1:72` (manufacturer,
number, scale; not localized). If that's already the last line, it isn't
added again. No kits are created: the user imports or adds their kits, then
adds them to projects. The library is copied first (`library-format.md` ›
The library on disk).

### Upgrading from schema 4 (stored)

Paint standards used to be free text, such as "FS 36270". The upgrade to
5.0.0 splits each paint's and each guide colour's text into a system and a
code, following Reading standard text. Rows that already have a system are
left alone, so running it again changes nothing. Match and type start as Not
Set. The library is copied first.

## Aftermarket

The Aftermarket catalogue belongs to the library, like Kits (#119). Each
entry is one physical item: a decal sheet, a resin seat set, a pitot tube.
Two of the same set are two entries. A part is in one project at most, and
deleting the project leaves it in the catalogue.

### Fields (stored)

- **Brand**, **Name** (required), **Number** and **Scale**, as for kits.
- **Type** is what the part is: Decals, 3D decals, Masks, Wheels, Tracks,
  Guns and barrels, Ordnance, Cockpit and interior, Seats, Engine, Exhaust,
  Undercarriage, Airframe (pitot tubes, antennas, probes), Figures, Detail
  set, Conversion or Other.
- **Material**: Resin, Photo-etch, 3D printed, Metal, Brass, Plastic, Rubber
  or Other, or none. Decals and 3D decals have none: choosing one of those
  types clears it, and the editor's Material is dimmed.
- **Fits**: the kit or subject, as text, e.g. "Tamiya F-16C".
- **Owned**, **Status**, **Rating**, **Price Paid**, **For Sale** and **Sale
  Price** work as for kits ([Status and rating](#status-and-rating-stored),
  [Prices](#prices-stored)). A part that isn't owned shows "Not Owned".
- Product page, picture and notes, as before.

A new part in a project starts with the project's first kit's scale and, as
Fits, that kit's brand and name.

### Same part (stored)

As for [kits](#same-kit-stored): a matching Scalemates address, or brand,
number and scale. **Add Another Copy** makes a new owned, BNIB entry with the
same details and picture.

### Import

The Aftermarket screen's Import CSV… reads the same files as Kits
([Kits › Import](#import)): kits in the file go to Kits, parts to
Aftermarket, whichever screen it was opened from.

- **Scalemates files.** Rows for the same part are grouped and paired with
  entries as for kits: owned entries first, then entries that aren't owned
  become owned, then new entries, owned and BNIB. A new part's type comes
  from the row's Type (Decals or Masks), otherwise from words in its title,
  first match wins:

  | Title contains | Type |
  |---|---|
  | 3d decal | 3D decals |
  | decal, marking, stencil | Decals |
  | mask | Masks |
  | seat | Seats |
  | undercarriage, landing gear, gear bay, wheel well | Undercarriage |
  | wheel, tyre, tire | Wheels |
  | exhaust, nozzle | Exhaust |
  | pitot, antenna, probe, fin cap, aerial | Airframe |
  | engine | Engine |
  | gun, barrel, cannon | Guns and barrels |
  | bomb, missile, rocket, ordnance, pylon | Ordnance |
  | track | Tracks |
  | figure, pilot, crew | Figures |
  | cockpit, interior, instrument panel | Cockpit and interior |
  | conversion | Conversion |
  | anything else | Detail set |

  Its material, unless it's decals, comes from the title too: "resin" →
  Resin; "photo-etch", "photoetch" or the word "PE" → Photo-etch; "3D print"
  or the word "3D" → 3D printed; "brass" → Brass; "metal" → Metal; otherwise
  none. Matching entries keep their type and material.
- **BenchBook files.** Matched by ID, as for kits. Part Type must be one of
  the types above (by its English name, or as stored, e.g. `detailSet`);
  anything else is reported and the part is Other. Material likewise, and an
  unknown one is reported and left out. An empty Part Type in a file of
  parts means Detail set for a new part and leaves an existing one alone.
- A part without a brand or name is reported and skipped.

### Export

- Columns: `BenchBook ID,Brand,Title,Scale,Number,Type,Part Type,Material,Fits,Price,Link,Owned,Status,Rating,For Sale,Sale Price`,
  plus `Notes` only if the user asks.
- Type is always `Aftermarket`, so the file can't be mistaken for kits. Part
  Type and Material are their English names. The rest as for kits.
- File name: `BenchBook Aftermarket YYYY-MM-DD.csv`.

### Parts in projects (stored)

As for [kits](#kits-in-projects-stored): Add from Aftermarket… lists only
parts that aren't in a project, with the project's scale first; New Part…
adds one to the catalogue and the project; removing one leaves it in the
catalogue; Move to Project moves it in one step. **Status follows the
project** in the same way, and a part is **needed** when it isn't owned and
its project isn't Completed. Needed parts are on the Shopping List.

The Aftermarket screen's filters are Brand, Type, Scale, Status and Show:
All Parts, Owned, Not Owned, For Sale, Not in a Project and Needed.

### Upgrading from schema 12 (stored)

Parts used to belong to their project, with one status and "Scale or Fits"
text. The upgrade to 13.0.0 keeps every part in its project, except Not
using, and converts its status:

| Old status | Owned | Status | Also |
|---|---|---|---|
| Considering | No | BNIB | |
| Ordered | No | BNIB | "Ordered" is added to the notes |
| In stash | Yes | BNIB | |
| Using | Yes | WIP | |
| Used | Yes | Built | |
| Not using | Yes | BNIB | it leaves the project, and "Not used for <project>" is added to the notes |

Notes lines go at the end, on a line of their own. The
old "Scale or Fits" text is split at its first comma: a scale before it
(read as in [Scales](#scales)) becomes Scale and the rest Fits, e.g.
`48, Tamiya F-16C` → 1:48 and Tamiya F-16C. Text with no scale is all Fits.
Dates don't change. Reading an older project file or backup converts its
parts the same way. The library is copied first.

## Paint CSV

### Import

- Accepts quoted fields, `""` inside quotes, commas and line breaks inside
  quotes, and CRLF, LF or CR line endings. Blank lines are skipped.
- A byte order mark at the very start of the file is dropped; anywhere else
  it's part of the text. A quote that's never closed runs to the end of the
  file. There's no limit on the number of columns or rows.
- The first row names the columns, in any order and any case:

| Column | Header names |
|---|---|
| Brand (required) | brand, manufacturer, maker |
| Range | range, line, series |
| Code (required) | code, number, paint code, ref |
| Name | name, colour name, color name, paint name |
| Swatch | colour, color, hex, swatch, rgb |
| Owned | owned, own, have, in stock |
| Notes | notes, note, comments |
| Standard system | standard, when there's also a Standard Code column |
| Standard code | standard code |
| Match | match, standard match |
| Type | type, paint type |
| Standard, as written | fs/rlm, fs / rlm, standard (with no Standard Code column), colour standard, color standard, standards, equivalent |
| Standard, one system | fs, fs code, federal standard, fs595, fs 595 (FS); rlm, rlm code (RLM); bs, bs381c (BS); ral (RAL); ana (ANA) |

- **Standard and Standard Code** (BenchBook's own export): Standard names the
  system by its raw value, menu name or CSV name, ignoring case, or by a
  prefix such as `FS`. A name BenchBook doesn't know becomes Custom, with the
  name and code joined by a space ("Humbrol 28").
- **Otherwise**, standard columns are read as text: in a one-system column, a
  value starting with a digit gets the system's prefix (`36270` in an FS
  column becomes `FS 36270`), several columns are joined with ` / `, and the
  result is split following Reading standard text.
- Match accepts No match, Closest match, Exact match or the raw values,
  ignoring case, and is only kept when the paint has a standard. Type accepts
  the shown names, CSV names or raw values, ignoring case. Anything else is
  reported ("Line 7: “Gouache” isn't a paint type BenchBook knows, so no type
  was set.") and the paint is still added.
- Owned is yes for `yes`, `y`, `true`, `1`, `x`, `✓` or `✔`, and no for
  `no`, `n`, `false` or `0`, in any case. Anything else is reported ("Line 7:
  “maybe” isn't yes or no, so ownership wasn't changed.").
- A bad swatch is reported ("Line 7: “bluish” isn't a colour like #4A5A6B, so
  no swatch was set.") and the paint is still added.
- A row without brand or code is reported and skipped.
- **A row whose identity key is already in the catalogue updates that
  paint.** Only cells with something in them change it: a blank cell, or a
  column the file doesn't have, leaves that value as it was, so a sparse file
  can't wipe notes or colours, and a blank Owned keeps ownership as it is
  (it takes an explicit no to un-own a paint). Brand, range and code identify
  the paint, so they keep the catalogue's spelling; changing one in the file
  adds a new paint instead. A row that changes nothing counts as already up to
  date. Mixes are never matched. Values can't be cleared by import.
- A blank cell in a new paint's row leaves it empty: no swatch, not owned and
  so on.
- A later row for a paint already earlier in the file is counted as repeated
  and skipped.
- The whole file saves at once: it all imports, or nothing does.
- The summary gives the numbers added, updated, already up to date and
  repeated, and the problems.

### Scalemates import

Import from Scalemates… reads a Scalemates paint stash export (Stash › Paints
› export, named like `SCM-PaintStash-20261122.csv`) and marks those paints
owned, adding any the catalogue doesn't have. It only adds: paints owned in
BenchBook but missing from the file stay owned. Example:
[fixtures/paints-scalemates.csv](fixtures/paints-scalemates.csv).

- The header must have `Color`, `Company` and `Number` (any case), or: "This
  isn't a Scalemates paint stash export." A header with no rows: "The file
  has no paints to import."
- **The header names ten columns, but each row has eleven values**: an
  unnamed column (`S` so far) sits between Remaining and Link. Named columns
  are read by their header position, and Link is the row's last value.
- Preview is `R;G;B` in 0–255, written as `#RRGGBB`. `;;` or empty is no
  colour. Anything else is reported ("Line 7: “10;20;300” isn't a colour
  like 168;181;155, so no swatch was set.") and the paint is still added.
- A row without Company or Number is reported ("Line 7: a paint needs a
  company and a number, so it was skipped.") and skipped.
- Condition, Remaining and the unnamed column are ignored.

**Company.** Scalemates puts brand and range together. BenchBook splits the
names it knows; any other company becomes the brand, with no range, and the
summary lists it. Matching ignores case and spacing.

| Company | Brand | Range | Type for "Acrylic" |
|---|---|---|---|
| Vallejo Model Air | Vallejo | Model Air | Water-based acrylic |
| Vallejo Model Color | Vallejo | Model Color | Water-based acrylic |
| Vallejo Metal Color | Vallejo | Metallic | Water-based acrylic |
| Vallejo Model Wash | Vallejo | Model Wash | Acrylic wash |
| Vallejo Game Air | Vallejo | Game Air | Water-based acrylic |
| Vallejo Mecha Colors | Vallejo | Mecha Color | Water-based acrylic |
| Vallejo Surface Primer | Vallejo | Surface Primer | Polyurethane-based paint |
| AK Real Colors | AK Interactive | Real Color | Not set |
| AK Interactive Air Series | AK Interactive | AIR | Water-based acrylic |
| AK Interactive | AK Interactive | | Not set |
| Mr. Aqueous Hobby Color | Mr. Hobby | Aqueous Hobby Color | Alcohol-compatible acrylic |
| Ammo by Mig Jimenez | Ammo by Mig | | Water-based acrylic |

**Type.** `Acrylic` is the table's type for the company (not set for one the
table doesn't know). `Acrylic Lacquer` and `Lacquer` are Lacquer, `Enamel` is
Enamel, `Pigments` is Pigment and `Oil` is Oil Paint. Anything else is read
as a [paint type](#paint-types) name, or not set.

**Matching the catalogue.** By brand and code, ignoring range, since
Scalemates' ranges don't line up with the catalogue's. The code is folded as
in the identity key, so `AK 480` matches `AK480`. Mixes are never matched.

- **One paint matches:** it's marked owned. Nothing else about it changes:
  not its name, range, swatch, type or notes. Already owned: counted, no
  change.
- **Several match** (the same brand and code in different ranges): the one
  whose range is the table's range. If none or more than one is, it's
  reported ("Line 7: AK Interactive AK 480 matches …, so none of them was
  marked owned.") and they're all left alone.
- **None matches:** a new paint, marked owned, with the brand, range, code,
  name (Color), swatch and type above. Its notes are Finish, Size and Link,
  joined with " · ": `Matt · 17ml · https://www.scalemates.com/colors/…`.
- Later rows for a paint already in the file (another bottle) are counted
  and skipped.
- The whole file saves at once: it all imports, or nothing does.

### Paint lists

Ready-made lists of a brand's paints, published on the website so BenchBook
can offer them when a library is new and from Paints › Add Paint Lists…. They
are fetched when needed and never bundled. The website's
`tools/paint-lists.py` checks the lists and writes the manifest.

**Where.** The manifest is
`https://jvanlint.github.io/BenchBook-Site/assets/paints/paint-lists.json`,
and each list is a CSV file beside it. A Debug build reads another manifest
from `-BenchBookPaintListsURL <url>`.

**The manifest:**

```json
{
  "format": 1,
  "lists": [
    {
      "file": "Tamiya_paints.csv",
      "brand": "Tamiya",
      "paints": 286,
      "ranges": [
        { "name": "Acrylic XF", "paints": 51, "type": "Alcohol-compatible acrylic",
          "swatches": ["#333333", "#734834"] }
      ]
    }
  ]
}
```

- `format` is 1. A higher number means a newer BenchBook is needed: "These
  paint lists need a newer version of BenchBook."
- `file` is a file name in the manifest's folder. Anything else, such as a
  path or an address, is skipped.
- `type` is a [paint type](#paint-types) CSV name, present when every paint in
  the range has that type. `swatches` holds up to eight `#RRGGBB` colours from
  across the range, for the swatch strip, and is left out when the range has
  no swatch colours.
- Unknown keys are ignored. A list with no ranges, or a range with no name, is
  skipped. A brand can have several lists; a brand and range is in one list
  only.

**A list file** is a [paint CSV](#import) with exactly these columns, in this
order: `Brand,Range,Code,Name,Type,Standard,Colour`. One brand per file;
brand, range, code and name are required; Type is a CSV name; Standard is
written as text ("FS 34092 / RLM 71"); Colour is `#RRGGBB` or empty. There's no
Owned column: a list is a catalogue, not a stash. UTF-8, LF line endings.

**Adding lists:**

- The user ticks ranges, grouped by brand. Ticking a brand ticks all its
  ranges.
- Each list with a ticked range is downloaded once, and only the ticked
  ranges' rows are imported (range compared folded, as in the identity key).
- A paint already in the catalogue is left exactly as it is, ownership,
  name, swatch and all, and counted as already there. So adding a list twice,
  or a list that overlaps the catalogue, changes nothing.
- New paints are not owned.
- All the ticked ranges save at once: they all go in, or nothing does.
- The summary: "1,021 paints added." and, only when there are any, "12
  paints already in your catalogue." and up to ten problems.

**Fetching.** HTTPS only, from the manifest's own host, with User-Agent
`BenchBook`. Nothing about the user or the library is sent. A request gives
up after 20 seconds. The manifest can be at most 1 MB, and a list 5 MB. A
failure shows "Couldn't load the paint lists." with the reason ("You're not
connected to the internet." or the system's message) and Try Again; nothing
is added.

### Export

- Columns: `Brand,Range,Code,Name,Standard,Standard Code,Match,Type,Colour`,
  plus `Owned` (`yes` or empty) and `Notes` only if the user asks. Those two
  are personal, so they're off by default.
- Standard is the system's menu name (`FS 595`, `Multiple`), in English
  whatever the Mac's language. Match is `No match`, `Closest match` or `Exact
  match`, and Type is the type's CSV name. An unknown system, match or type is
  written as empty.
- Mixes are left out.
- Sorted by brand, range, then code. CRLF line endings.
- A field is quoted when it contains a comma, quote or line break, or starts or
  ends with a space. Quotes inside are doubled.
- File name: `BenchBook Paints YYYY-MM-DD.csv`.

## Shopping list

- **Kits**: needed kits (see Kits in projects), first, by project, then
  brand and name. Each shows its project. Ticking one as bought makes it
  owned and BNIB, and it leaves the list.
- **Aftermarket**: needed parts, after kits, the same way.
- **To buy**: paints that aren't owned and are needed by at least one project
  that isn't Completed: chosen for a colour, or in the recipe of a mix that's
  chosen. A mix itself is never listed. Grouped by brand (brands with the same folded name
  together, shown with the most common spelling), sorted by code. Each shows
  its projects, with what they're used for: "F-16C (upper surfaces), Spitfire".
  A paint needed for a mix adds "for" and the mix's name: "F-16C (upper
  surfaces, for Faded Sky Grey)", or "F-16C (for Faded Sky Grey)".
- **No paint chosen**: project colours with a standard but no paint, in
  projects that aren't Completed, by shown standard, then project.
- Ticking a paint as bought marks it owned, and it leaves the list.
- The sidebar badge counts paints to buy, needed kits and needed parts.
- Saved as a plain-text checklist, `Paint Shopping List YYYY-MM-DD.txt`. With
  needed kits or parts, the first line is "Shopping List" and they come
  first, kits then an "Aftermarket" section:

```text
Shopping List
13 November 2026 · 1 kit · 9 paints for 3 projects · 2 colours without paint

Kits
☐ Italeri Super Cobra · 1:72 · 1234
    Cobra

Tamiya
☐ XF-54 Dark Sea Grey · Acrylic XF · BS 640
    F-16C (upper surfaces), Spitfire

No Paint Chosen
☐ FS 36270
    F-16C (upper surfaces)
```

## Markups

### PDF markups

All sizes are in page points.

| | Value |
|---|---|
| Note width | 180 |
| Note padding | 8 |
| Note minimum height | 32 |
| Note text | 12 pt system font, black |
| Highlight stroke | 14 wide, round caps and joins, colour at 45% opacity, multiply blend |
| Arrow line | 3 wide, round caps; head 14 long, spread ±π/7, filled |
| Cross lines | Both diagonals of its box, round caps, colour at 85% opacity; width 8% of the box's shorter side, from 3 to 24, inset by half the width so the ends stay inside the box |
| Cross handles | 8 across, white with an outline in the accent colour, on each corner of a selected cross |
| Smallest cross side | 12 |
| Number badge | 18 across, filled with the markup's colour, 1.5 white outline, 10 pt bold digits (black on yellow and green, white otherwise) |
| Shortest stroke | 8; anything shorter is treated as a click |

- A new note is placed with its top-left corner at the click, moved to stay on
  the page. Its height grows to fit its text and keeps its top edge in place.
  Its fill is its colour blended 60% toward white, with a 1-point outline in the
  colour.
- A highlight's points are simplified by dropping any point closer than 1.5
  to the last kept one, always keeping the end. Its rectangle is the bounds of
  its points, grown by half the stroke width.
- An arrow stores two points, start and end. Its rectangle is their bounds,
  grown by half the head length.
- A cross (#118) is a big X over a box, for a part of the page that doesn't
  apply. It's drawn by dragging from one corner of the box to the other;
  holding Shift makes it square, both sides the longer one, away from where
  the drag began. A click without a drag draws nothing. The box is kept on
  the page, and each side is at least 12. Selected, it shows its box and a
  handle on each corner: dragging a handle resizes it from the opposite
  corner (Shift for square), dragging the X moves it. A click hits only its
  lines, so the page inside the box can still be clicked. It stores its box;
  `points` is empty.
- Moving a markup keeps it on the page, unless it's bigger than the page.
- The badge sits at a note's or a cross's top-left corner, or at a stroke's first point.
  It's drawn moved inward just enough for the whole circle to be on the page
  (its centre at least 9 from every edge, or the page's centre on a page
  narrower than 18), in the viewer and in export. The stored points don't move.
- New markups use the last colour chosen for their kind. Defaults: notes and
  highlights yellow, arrows and crosses red.

Note heights depend on the font, so the same text can be a slightly different
height on each platform. That's fine. An app recalculates a note's height only
when its text is edited.

### Image notes

- Drawn by dragging a box or an oval on the image (#108), whichever is chosen
  beside Draw; the choice is remembered for every image window. An oval fills
  the dragged area. Holding Shift while drawing or resizing keeps the shape
  square, so an oval is a circle: the shorter side wins, measured from where
  the drag began. Shapes under 8 × 8 image pixels are treated as a click.
  Shapes are kept inside the image.
- They can be moved and resized by the corners of their bounds, and each has
  text. A click selects an oval only inside its outline, not in the corners
  around it.
- The number badge sits on a box's top-left corner, or on an oval's outline
  towards its top-left (45°).
- Change to Oval / Change to Box (a note's right-click menu) keeps its place,
  number and text.
- Stored as markups in fractions of the image (see the format): kind `note`
  for a box, `ellipse` for an oval. Versions before 1.9 show an oval as a box.
- Entry sheets print each note in its own shape.

### Export marked-up copy

Saves a new PDF and never changes the original:

- Each page is drawn as it appears in the viewer (crop box and rotation), with
  its markups on top.
- Notes show their text on the page. Highlights, arrows and crosses that have
  text keep their number badge. Markups without text get no badge.
- If any highlight, arrow or cross has text, a final "Markup Notes" section lists them:
  "3. Page 2 · Highlight", then the text. It's on pages the size of the last
  page, or US Letter if that's smaller, with 54-point margins, and runs over as
  many pages as it needs.

### Colours

Only names are stored. Each platform draws them with its own system colours.
These are approximate sRGB values for matching the Mac's light appearance:

| Name | Hex | | Name | Hex |
|---|---|---|---|---|
| red | `#FF3B30` | | mint | `#00C7BE` |
| orange | `#FF9500` | | teal | `#30B0C7` |
| yellow | `#FFCC00` | | indigo | `#5856D6` |
| green | `#34C759` | | purple | `#AF52DE` |
| blue | `#007AFF` | | brown | `#A2845E` |
| pink | `#FF2D55` | | gray | `#8E8E93` |

## Compare

Two to four selected images open side by side: in one row for two or three,
or a 2 × 2 grid for four. The user can switch between row and grid. Build
photos compare the same way, and can be dropped into a comparison next to
reference images.

## Getting started

**Welcome.** The first time BenchBook opens, it decides once whether to
welcome the user: if the library has no projects, kits or paints, the welcome
sheet appears; otherwise it never appears by itself, even if the library is
later emptied. Tags don't count, as they only exist on other things. Its steps
offer the website's [paint lists](#paint-lists) and Scalemates import of kits
and paints, then show what the library now holds (see
[Welcome](screens.md#welcome)). Help › Welcome to BenchBook shows it again at
any time. Unit tests and the
`Screenshots` debug store never show it.

**Starting points.** While the library has no projects, kits or paints, the
main window offers New Project, Add Kits (opens the Kits catalogue) and Add
Paints (opens the Paints catalogue). After that the usual empty states take
over. No sample records are ever added.

**Tips.** Each appears once, when it becomes useful, and goes away for good
when closed. The three References tips come one at a time, in the order
below: each waits until the one before it is closed. The Safari tip is
skipped when the extension is already on or Safari is too old for it.

| Tip | When | Where |
|---|---|---|
| Add Research from Anywhere: "Drag images, PDFs or links onto any project in the sidebar to add them there, even when it isn't the one you're looking at." | The project shown has a reference | Above the References grid |
| Save Pages from Safari: "Turn on the BenchBook extension in Safari to save pages, images and PDFs to a project from the toolbar or the right-click menu." With Open Safari Settings. | The project shown has a reference, the extension is off, and Safari is new enough for it | Above the References grid |
| Tag Your References: "Tags find references across all your projects. Drag references onto a tag in the sidebar, or choose Edit Tags (⌃⌘T)." | The project shown has three or more references | Above the References grid |
| Describe What You See: "Draw a box around a feature, such as a panel line or a weathering pattern, then write a note about it." | An image is open in the viewer | Pointing at Draw Box |
| Start with a Paint List: "Add the ranges you use from BenchBook's paint lists, with codes, names, colour standards and swatches." With Add Paint Lists…. Not shown to anyone who has seen the welcome's paint step. | The Paints screen is open | Above the paints table |
| Paints to Buy: "Paints this project needs that you don't own go on the Shopping List in the sidebar." | A project's Paint tab shows paints to buy | Pointing at "N to buy" |

On Windows, the welcome and starting points behave the same. Tips keep the
same moments and text, shown in Windows' own way (a `TeachingTip`), and the
Safari tip becomes one for the Edge and Chrome extension once it exists.

## Settings

| Setting | Default |
|---|---|
| Fetch webpage previews and video details automatically | On |
| Suggest titles and notes for new images (Mac with Apple Intelligence only) | Off |
| Open images at fit to window, or actual size | Fit |
| Show note boxes when an image opens | On |
| Status for new projects | Researching |

Settings also has "Check for updates automatically" (see
[Updates](#updates)).

Settings also shows the library's location and space used, and has Clean Up,
Clear Thumbnails, Back Up, Restore, and a list of libraries kept from earlier
restores.

## iCloud sync

Mac only (#109, #112). Windows doesn't sync; projects move between them as
project files.

- **Off at first.** Turned on in Settings › iCloud, and only for BenchBook's
  own library. Changing it takes a relaunch. Release builds offer it from
  the release after #114, once the CloudKit schema is in production.
- **What syncs:** the whole library, every record, through the private
  database of the user's iCloud account, so only their Macs see it.
- **Files.** With sync off, each file is only in `Originals`, as always. While
  it syncs, each file's bytes are also in the library (`ManagedAsset.data`),
  which iCloud uploads, and `Originals` is a cache of up to 2 GB: the least
  recently used files whose bytes are in the library are removed at launch,
  and a file is written back when it's next shown. A file from another Mac is
  written to `Originals` the first time it's shown.
- **Turning on**: after the relaunch, every file's bytes are put in the
  library, a few at a time ("Preparing photos and PDFs for iCloud"); quitting
  part way is fine, it carries on at the next launch. A file missing from
  `Originals` is skipped and logged.
- **Turning off**: after the relaunch, with sync already off, every file
  missing from `Originals` is written from the library, and only once a
  file is there at the right size are its bytes removed from the library, so
  it's as if it never synced. iCloud keeps its copy (removing it isn't
  offered). Not offered without room for the files plus 500 MB.
- **Changes from another Mac** appear on screen as soon as they've arrived,
  usually within a minute, with nothing to click: lists, open viewers and
  search update. A window showing something deleted on another Mac shows
  that it's gone, as for a deletion on this Mac. iCloud announces changes
  with a push message, which can come late (minutes, in the Development
  environment) or not at all; switching to BenchBook from another app
  always checks iCloud for anything missed, as does opening it.
- **Duplicates.** The same paint or tag added on two Macs arrives twice. At
  launch and after each arrival, paints with the same identity and tags with
  the same name are merged into the oldest (then the lowest id), keeping its
  links: projects' paint lists, mix recipes, references' and build photos'
  tags. Owned on either Mac is owned. Projects, kits, references and build
  photos are never merged.
- **Unused files.** While syncing, the launch clean-up keeps file records
  nothing uses yet: what uses them may still be on its way from iCloud.
- **Restore and Delete Library** wait until sync is off, since they would
  change the library on every Mac (#113).
- **After a restore**, the restored library is new to iCloud: what Core Data
  kept about iCloud's records (its `ANSCK…` tables) is cleared from the
  backup's database before it's swapped in, and BenchBook remembers that
  this library was restored. Turning sync on afterwards, if iCloud already
  holds a library, asks to **Replace** it instead of combining: iCloud's
  library is deleted (its record zone), then, after the relaunch, this
  library is uploaded in its place. Other Macs see iCloud's library deleted,
  empty theirs and download this one, including a Mac that was offline at
  the time. **Cancel** leaves sync off. If iCloud holds no library, sync
  turns on as usual. Combining isn't offered: it would bring back everything
  the restore undid, as a second copy.
- **After Delete Library**, the new, empty library turns sync on as usual:
  with nothing on this Mac to lose, iCloud's library is downloaded without
  asking.
- **Upgrade copies** ("BenchBook Before *x*.store") are still made, on this
  Mac only. Putting one back by hand, with BenchBook quit and sync off, isn't
  a restore: it keeps what it knew about iCloud, so turning sync on brings
  iCloud's newer changes back into it, as for a Mac that was offline. To
  make iCloud match an older library, back it up and restore the backup.
- **Different versions.** Schema changes only ever add (`library-format.md`),
  so a Mac on an older BenchBook keeps syncing with one on a newer: it
  ignores fields it doesn't know.
- **Test libraries.** A debug run with `-BenchBookStoreName` and
  `-BenchBookAllowsSync YES` has its own sync setting, turned on in Settings ›
  iCloud like the real library's; without the flag it can't sync.

## Updates

BenchBook › Check for Updates… on the Mac, or Check Now in Settings › General
on either, looks for a newer version. If there is one, a window shows its
release notes with Install Update, Remind Me Later and Skip This Version.
Nothing is downloaded or installed until the user chooses Install Update;
BenchBook then relaunches as the new version.

On the second launch BenchBook asks whether to check for updates
automatically. If the user agrees, it checks once a day and shows the same
window when an update is found. Settings › General can turn this on or off
later, and has Check Now.

An update is installed only if it's signed with BenchBook's update key and
the list of versions is signed too. A check sends nothing but BenchBook's
version number.

On Windows the update is the zip for the PC's processor (x64 or Arm64).
BenchBook closes, its folder is replaced with the new one, and it opens again.
The library in `%LOCALAPPDATA%\BenchBook` isn't touched. If the folder can't be
replaced (for example, it's somewhere the user can't write to), BenchBook says
so and offers to open the download page instead.

## Feedback

Help › Send Feedback… on the Mac (on Windows, Send Feedback in Settings ›
About) starts an email in the user's mail app, so anyone can report a problem
or ask for something without a GitHub account. It's addressed to
support@deadfrogstudios.com with the subject "BenchBook Feedback", and the
body is two prompts with space under each, then the versions:

```
What happened, or what would you like BenchBook to do?


If something went wrong, what did you expect to happen?


—
BenchBook 1.3 (45)
macOS 26.2.0
```

The last line names the system and its version (on Windows, "Windows" and the
build number). The subject and prompts are in the app's language. Nothing else
goes in: no library contents, files or logs. The user sees everything before
sending, and can add screenshots or remove anything.
