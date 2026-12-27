# Measuring Hematite

Use a release build on a Mac with no other intensive foreground work. Record the chip, OS, compiler versions, power setting, note count and data size when reporting results. Keep your note contents and private paths out of public issues.

## Read-only vault audit

```sh
./build.sh test
build/check --audit "/path/to/vault"
```

The test command first exercises file operations in a disposable directory. Audit mode only reads the chosen vault. It reports aggregate counts, byte-for-byte in-memory round trips, image resolution, and median and nearest-rank p95 wall-clock times. The measured intervals are:

| Operation | Repetitions | Included work |
| --- | ---: | --- |
| Index | 10 | Enumerate, decode, parse, build the search index and resolve links |
| Parse largest | 100 | UTF-16 conversion, Blood parser and Swift token construction |
| Search | 100 | Rank and sort hits for the literal query `class` in the memory index |
| Quick switch | 100 | Rank and sort title matches for `re` |
| Layout | 30 | Compute deterministic positions from the already-resolved graph |

Repeated scans include filesystem cache effects. Search time excludes typing, scheduling and painting. Graph time excludes drawing. The first run is included. Small samples, especially the ten scans, give a noisy tail estimate. A round trip tests the codec and does not write notes to disk.

## Synthetic editing workload

```sh
./build.sh ui
build/ui-test --demo
```

This launches an isolated AppKit test window and generates linked field notes. After checking navigation and saves, it opens a 201,400-byte Markdown note. The harness inserts a character near the top 12 times and invokes parsing, style updates and indexing synchronously. It reports open time, median and maximum edit time. It excludes the normal 65 ms debounce, the next display refresh and disk saves. Keep these numbers separate from end-to-end keystroke latency.

The harness exercises a conflict by replacing a synthetic file between open and save. It checks that the new disk contents survive. It also checks image paste, link insertion, block suggestions, table formatting, source editing and undo.

## Comparing editors

Use independent disposable copies of one fixture. Verify contents before each trial. Compare the same visible result, such as launch to an editable note or typing to the first painted result. Separate first-launch and warm runs. Match plugins, viewport, font size and graph settings, and report differences. Internal parser measurements alone cannot establish that one application is faster than another.
