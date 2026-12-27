# Hematite v0.1

Build a local macOS editor for an existing Markdown folder. Use a compiled Blood core with AppKit for the native window, text system, file coordination and drawing. Keep the file format authoritative. No account, server, import, plugin evaluation or custom database.

1. Audit Markdown structure and editor state without copying note content into the project. Prioritize Live Preview, line numbers, folders, open tabs, lists, headings, fenced code, tables, links and embedded screenshots. Distinguish configuration from actual usage.
2. Build the Blood engine. Produce typed source spans, handle Markdown and wiki links, rank search results, resolve ambiguous paths conservatively, plan editing operations and compute graph geometry. Test Unicode and malformed input before using vault data.
3. Build the native host. Discover or choose a folder, skip hidden files and symlinks, keep a memory index, present the editor and navigation. Source and Live Preview must operate on the same plain text. Open files without rewriting them.
4. Protect updates. Debounce saves, compare original bytes under file coordination, keep recovery snapshots outside the vault, use atomic writes, preserve line endings and BOM, and block on conflict. Never silently discard edits. Explicitly create notes and attachments. Do not silently create missing daily folders or templates.
5. Exercise a synthetic vault, then scan a real vault read-only. Verify saves, conflicts, search, graph and navigation on temporary data. Benchmark release builds with repeatable workloads and report limitations. Publish only source, documentation and synthetic fixtures.

Deferred until separately validated: full plugin compatibility, sync, automatic multi-file rename, canvases and advanced Markdown dialects. Prefer leaving the source intact over guessing.
