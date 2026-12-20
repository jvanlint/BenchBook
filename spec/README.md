# BenchBook spec

This folder describes BenchBook precisely enough to build another version of
it, starting with Windows, without reading the Mac source.

The Mac app is the reference. Where the spec and the Mac app disagree, the Mac
app is right and the spec is out of date. Any change to the Mac data model,
backup format or the rules in `behaviour.md` updates this folder in the same
commit.

| File | What it covers |
|---|---|
| [library-format.md](library-format.md) | The library layout, each app's backup format, and the project file both apps read and write. The project file is the contract between them. |
| [behaviour.md](behaviour.md) | The rules every BenchBook follows: names and duplicates, file checks, deleting, search, link details, paint CSV, markup geometry. |
| [windows-app.md](windows-app.md) | How the Windows app is built: technology, screens, what maps to what, phases, and decisions still to make. |
| [screens.md](screens.md) | Every screen: what it shows, what it does and what it says, with screenshots in [screens/](screens/). |
| [changes.md](changes.md) | What the Mac app has gained since 1.0, as a checklist for the Windows app. |
| [fixtures/](fixtures/) | Sample files both apps' tests read: CSVs, ZIPs, and a project file and backup for each schema version in [fixtures/format/](fixtures/format/README.md). |
| [windows-handoff.md](windows-handoff.md) | Start here. The brief for whoever builds the Windows app, with the working rules. Copy it into the Windows project as `CLAUDE.md`. |

## Terms

- **Library**: everything a user has saved: the records plus the files they refer to.
- **Project**: one intended build, such as a Tamiya 1:48 F-16CJ.
- **Reference**: one saved item in a project: an image, PDF, Markdown file, webpage, video link, text snippet or note.
- **Asset**: a file the library keeps a private copy of (images, PDFs, Markdown).
- **Poster**: a video's poster image or a webpage's preview image, fetched from the web.
- **Markup**: a note, highlight or arrow on a PDF page, or a note box on an image.
- **Paint**: a commercial paint in the catalogue, such as Tamiya XF-54 Dark Sea Grey.
- **Project paint**: a colour a project needs, and the paint chosen for it.
- **Aftermarket item**: a part bought or considered for a project, such as decals or a resin cockpit.
- **Kit**: one physical model kit the user owns or wants, in the library-wide Kits catalogue. A project uses kits from it; each kit is in one project at most.
- **Build photo**: the user's own photo of a build, work in progress or completed. Not a reference.

## Versions

- Data model: schema **8.0.0**. Schema 2.0.0 added build photos (#43),
  3.0.0 added kits (#41), 4.0.0 puts kits in projects (#44), 5.0.0 splits
  paint standards and adds paint match and type (#42), 6.0.0 adds custom
  mixes (#42), 7.0.0 adds an aftermarket part's material (#50), and 8.0.0
  adds entry sheets (#56), on top of the schema 1.0.0 that shipped in
  BenchBook 1.0.0.
- Backups: the Mac's are format 1 and the Windows app's format 2, and each restores only its own. Projects move between the two as project files.
