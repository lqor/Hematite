# Measuring Hematite

## December 27, 2026 pilot

These results compare **Hematite 0.1.0** with **Obsidian 1.16.2** (launcher 1.11.5). The interface and tab cache changed in 0.2.0. We have no head-to-head measurements of that version yet.

The clearest observation was idle memory. Hematite used 62.94 MiB and Obsidian used 260.67 MiB on this Mac. The other results deserve particular caution because of sample size, timing thresholds and different graph contents.

| Observation | Hematite 0.1.0 | Obsidian 1.16.2 |
| --- | ---: | ---: |
| Idle physical footprint | 62.94 MiB | 260.67 MiB |
| After a search, one snapshot | 64.59 MiB | 352.01 MiB |
| With graph open, different node sets | 64.74 MiB | 603.71 MiB |
| Median key to first changed frame | 12.59 ms | 19.42 ms |
| Launch to confirmed note, all accepted runs | 0.535 s | 11.089 s, 7.506 s |
| Search results visible by | ≤ 1.25 s | ≤ 1.25 s |
| Graph nodes visible by | ≤ 1.90 s | ≤ 1.90 s |

### Setup and interpretation

- One Apple M2 Pro, 16 GiB, macOS 26.6.2. Two independent copies of the same vault contained 276 visible files, including 125 Markdown notes (1,241,654 bytes) and 148 PNGs. Both apps opened the same 4,512-byte note in Live Preview. Window sizes were 1,160 × 788 and 1,158 × 788 points.
- The copies had community plugins, sync and daily startup disabled. Hematite used a separate bundle identifier. Obsidian used an isolated profile, a locally installed update and a blocked proxy. Existing applications were running and filesystem caches were warm. The original vault and restored test copies matched their initial file hashes at the end.
- Memory sums the macOS physical footprint across each app’s process tree, one process for Hematite and four for Obsidian. Each idle reading was the median of the final five half-second samples. Hematite had one reading. Obsidian’s two readings were 260.80 and 260.54 MiB. The site rounds percentages calculated from the unrounded numbers.
- The search and graph snapshots came from a single sequence. Earlier activity, caches and graphics allocations may affect them. Hematite drew resolved notes only. Obsidian also included unresolved targets.
- Startup ran from process creation until a captured region matched at least 92% of the settled text pixels. This includes polling and capture overhead. One further Hematite launch missed the threshold. An earlier Obsidian pilot exceeded a 12-second window timeout. Window-only pilots used a different method. The confirmed sample cannot support a reliable startup multiplier.
- The search query was `async`. The graph check used the vault graph shortcut. Both checks deliberately waited before capturing the screen. The table rounds the observation limits up to common bounds. The checks cannot establish time to first result, graph settling time or a winner.

### Typing observations

Six targeted key events per app were sent at the beginning of the note. Each value measures time from posting the event to the first captured frame with a substantial change in the editor region. This includes scheduling and display timing and excludes the hardware keyboard. Both copies saved exactly six additional bytes. The sample ranges overlap.

| App, milliseconds | 1 | 2 | 3 | 4 | 5 | 6 |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| Hematite | 18.306 | 13.475 | 11.699 | 7.988 | 11.375 | 15.771 |
| Obsidian | 18.707 | 16.038 | 29.124 | 14.573 | 20.570 | 20.136 |

### Internal timings for Hematite 0.1.0

A separate read-only audit used Blood 0.0.22 and Swift 6.3.3 on the same Mac. All 125 notes parsed and re-encoded to identical bytes in memory. The resolved graph contained 74 distinct directed note pairs. These timings omit UI drawing.

| Operation | Runs | Upper median | p95 |
| --- | ---: | ---: | ---: |
| Full index | 10 | 78.805 ms | 181.044 ms |
| Parse the largest note (201,848 bytes) | 100 | 1.333 ms | 1.421 ms |
| In-memory search | 100 | 0.070 ms | 0.092 ms |
| Quick Open | 100 | 0.016 ms | 0.018 ms |
| Graph layout | 30 | 2.463 ms | 2.624 ms |

## Run your own read-only audit

Use a release build on a Mac with no other intensive foreground work. Record chip, OS, compiler versions, power setting, note count and data size. Keep private paths, note names and contents out of public issues.

```sh
./build.sh test
build/check --audit "/path/to/vault"
```

The test command exercises file operations in a disposable directory. Audit mode only reads the chosen vault. It reports aggregate counts, byte-for-byte in-memory round trips, image resolution, upper median and nearest-rank p95 wall-clock times. For an even number of runs the upper median is the higher of the two middle observations.

| Operation | Repetitions | Included work |
| --- | ---: | --- |
| Index | 10 | Enumerate, decode, parse, build the search index and resolve links |
| Parse largest | 100 | UTF-16 conversion, Blood parser and Swift token construction |
| Search | 100 | Rank and sort hits for the literal query `class` in the memory index |
| Quick Open | 100 | Rank and sort title matches for `re` |
| Layout | 30 | Compute deterministic positions from the already-resolved graph |

Repeated scans include filesystem cache effects. Search time excludes typing, scheduling and painting. Graph time excludes drawing. The first run is included. Small samples, especially the ten scans, give a noisy tail estimate.

## Synthetic editing workload

```sh
./build.sh ui
build/ui-test --demo
```

The 0.2.0 harness creates an offscreen AppKit window with activation prohibited and generates linked field notes. It checks navigation, task toggles, autosave, undo isolation, external changes, conflicts and recovery behavior. It also checks image paste, link insertion, block suggestions, table formatting and graph navigation. Its screenshots under `build/` use only generated notes.

The harness opens a 201,400-byte Markdown note. It inserts a character near the top 12 times and invokes parsing, style updates and indexing synchronously. It reports open time, upper median and maximum edit time. It excludes the usual 45 ms long-note debounce, next display refresh and disk saves. Keep these numbers separate from end-to-end keystroke latency.

### Hematite 0.2.0 offscreen results

Five consecutive release-mode harness runs on the same M2 Pro produced these measurements. Values are milliseconds. Each process opened the generated 201,400-byte note once with the outline visible. It made 12 single-character edits and synchronously updated the index. It then switched to the file list and alternated between a short note and the large note 30 times with both editors cached. Each switch checked the current bytes on disk. The test stops timing when the application method returns. It excludes the next frame and the production-only update to the last-opened note preference.

| Run | Open | Edit upper median | Edit max | Switch upper median | Switch p95 |
| --- | ---: | ---: | ---: | ---: | ---: |
| 1 | 59.2507 | 10.1466 | 10.7560 | 1.0645 | 1.3898 |
| 2 | 54.0605 | 10.4762 | 11.1647 | 1.0535 | 1.5441 |
| 3 | 56.5575 | 10.0719 | 10.7895 | 1.0373 | 1.4705 |
| 4 | 54.9713 | 10.1784 | 10.5505 | 1.0606 | 1.3495 |
| 5 | 55.1905 | 10.2211 | 11.0928 | 1.0237 | 1.0810 |

The site shows the median and range **of the five run summaries**. In particular, 1.05 ms describes work performed by Hematite on a warm tab switch. It excludes the display refresh. These runs used generated notes only. They cannot establish 0.2.0 performance relative to Obsidian.

## Comparing editors

These commands test Hematite alone. The interactive pilot used a separate local setup. To repeat a comparison, use independent disposable copies and a dedicated desktop session. Verify contents before each trial. Compare the same visible result, such as launch to an editable note or typing to the first painted result. Separate first-launch and warm runs. Match plugins, viewport, font size and graph settings, and report differences.
