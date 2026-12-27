<p align="center"><img src="docs/assets/hematite.svg" width="104" alt=""></p>
<h1 align="center">Hematite</h1>
<p align="center">A native Mac Markdown editor for existing Obsidian vaults.</p>
<p align="center"><a href="https://lqor.github.io/Hematite/">Website</a> · <a href="https://github.com/lqor/Hematite/releases/tag/v0.2.0">Download for Apple silicon</a> · <a href="https://lqor.github.io/Hematite/guide.html">Guide</a> · <a href="BENCHMARKS.md">Benchmarks</a></p>

![Hematite showing a sample Markdown field journal](docs/assets/dark.webp)

Hematite opens a folder of plain Markdown files in place. The Blood engine handles document encoding, Markdown spans, code coloring, search ranking, link matching, graph layout, editing operations and save decisions. A Swift host connects it to AppKit, TextKit, ImageIO and macOS file coordination.

**0.2.0 is a preview.** Start with a copy of your vault and keep a separate backup. The Apple silicon download targets macOS 15 or newer. It is ad-hoc signed and has not been notarized by Apple. Gatekeeper may block it. You can inspect and compile the source instead.

## Get started

1. Open a Markdown folder with ⇧⌘O or choose an existing Obsidian vault on the welcome screen.
2. Open a note with ⌘O, search with ⇧⌘F or create a note with ⌘N. A name like `Fieldwork/Station 04` creates a subfolder.
3. Switch between Live Preview and Source with ⌘1 and ⌘2. Both edit the same text. Type `[[` for link suggestions or `/` at the start of a line for blocks.
4. Click a file or a rendered wiki link to use the current tab. Command-click to open another tab. Go back or forward with ⌘[ and ⌘]. Use ⇧⌘[ and ⇧⌘] to move between tabs.
5. Drag the sidebar edge to resize it. Use the side buttons for recent files, links, tags or the outline. Open the graph with ⌘G and the current note's neighborhood with ⇧⌘G.
6. Press ⌘R after changing files with other tools.

Hematite supports headings, bold, italic, code, task markers, list continuation and indentation, block quotes, manual pipe-table alignment, Markdown and wiki links, local image embeds, pasted PNGs, daily notes and simple templates. The guide covers shortcuts and limitations.

## Performance

On an M2 Pro with a 125-note vault, Hematite 0.1.0 used 62.9 MiB at idle and Obsidian 1.16.2 used 260.7 MiB. This small pilot predates the 0.2.0 interface and its editor cache. See the [measurements and limitations](BENCHMARKS.md) for typing, startup, search, graph and memory results.

## File safety

- Opening an existing vault does not migrate files or modify Obsidian settings. Hidden folders and symlinks are skipped. The content index stays in memory.
- Only UTF-8 Markdown notes up to 16 MiB are indexed. BOM and uniform LF, CRLF or CR endings are preserved. Mixed endings open read-only.
- Autosave waits for a pause in typing. Hematite writes a recovery draft, checks the original bytes against disk under file coordination, saves a prior version, replaces atomically and verifies the result. A detected conflict blocks saving. Use **Save a Copy** and compare the files.
- Plain-text recovery copies live under `~/Library/Application Support/Hematite/Recovery`. Keep up to 20 old versions per path plus a pending draft. These files can outlive the original. Use **File → Show Recovery Copies**.
- A crash before autosave can lose recent keystrokes. Another writer that ignores macOS coordination can race a replacement. Avoid simultaneous editing. Atomic replacement can affect file metadata and hard links.
- No account, analytics, remote images or background service. User-initiated external links open in the system handler. Your existing file sync tools still operate independently.

This is an independent editor. It does not run Obsidian plugins, sync notes, emulate Canvas or Bases, or update links when other tools rename files. The graph shows resolved note links only. The renderer is a practical subset of Markdown. Fences use a shared keyword highlighter, tables remain editable pipe text, and advanced nesting, properties, reference links and embeds can display as source. Open the source view whenever the presentation is ambiguous.

## Build from source

Use an Apple silicon Mac, Xcode Command Line Tools with Swift 6.3, and [Blood](https://github.com/anomalyco/blood) **0.0.22** on PATH. The toolchain is pre-alpha. Other versions may change syntax or ABI. The app has no package downloads or runtime dependencies beyond macOS.

```sh
git clone https://github.com/lqor/Hematite.git
cd Hematite
blood --version
./build.sh
open build/Hematite.app
```

To choose a specific folder at launch, run `build/Hematite.app/Contents/MacOS/Hematite --vault "/path/to/folder"`.

## Test

```sh
blood check
blood test
./build.sh test
./build.sh ui
build/ui-test --demo
```

Run the integration tests in a normal Mac user session. macOS file coordination requires its system service. The UI test runs AppKit offscreen with foreground activation prohibited. It uses a disposable, generated vault and writes screenshots under `build/`. Its driver is excluded from distribution builds. See [BENCHMARKS.md](BENCHMARKS.md) for a read-only vault audit.

## Project map

| Area | Source |
| --- | --- |
| Markdown tokens and syntax | [lib.blood](lib.blood), [syntax.blood](syntax.blood) |
| Document codec | [document.blood](document.blood) |
| Editor and save rules | [editing.blood](editing.blood), [tables.blood](tables.blood) |
| Search, link resolution, force layout | [navigation.blood](navigation.blood) |
| macOS window, renderer and file adapters | [Mac](Mac) |
| Unit and integration tests | [core_tests.blood](core_tests.blood), [Tests](Tests), [UI test](Mac/Demo.swift) |
| Static GitHub Pages site | [docs](docs) |

## Contributing

Issues and small pull requests are welcome. Reproduce problems in a minimal synthetic folder. Please leave real notes, screenshots of private vaults, credentials and full paths out of public issues. Test editing changes in both modes and include regression cases for anything that could affect saved bytes.

MIT licensed. Blood attribution and third-party notices are in [Notices/Blood](Notices/Blood). Hematite is independent of Obsidian and its developers.
