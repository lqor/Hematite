#if TEST_UI
    import AppKit

    extension Studio {
        func runDemo() {
            let fm = FileManager.default
            let dir = fm.temporaryDirectory.appendingPathComponent(UUID().uuidString)
            let sample = dir.appendingPathComponent("Fieldwork")
            let out = URL(fileURLWithPath: fm.currentDirectoryPath).appendingPathComponent("build")
            defer { try? fm.removeItem(at: dir) }
            func shot(_ name: String) throws {
                window.contentView?.layoutSubtreeIfNeeded()
                window.displayIfNeeded()
                let image = root.bitmapImageRepForCachingDisplay(in: root.bounds)!
                root.cacheDisplay(in: root.bounds, to: image)
                try image.representation(using: .png, properties: [:])!.write(
                    to: out.appendingPathComponent(name + ".png"))
            }
            do {
                try fm.createDirectory(at: sample, withIntermediateDirectories: true)
                let sampleVault = Vault(sample, recovery: dir.appendingPathComponent("Recovery"))
                let main = "Expeditions/The red ridge.md"
                let text = """
                    # The red ridge

                    At first light, the whole ridge looked black. Then Mara found a **thin red seam** in the shale near the old footpath.

                    We marked the spot on [[Survey map]] and walked north to [[Station 04]]. The next sample left a red streak, just like the one in [[Hematite]].

                    ## Back at camp

                    - [x] Label samples from the east face
                    - [ ] Compare the streaks with [[Magnetite]]
                    - [ ] Add coordinates to the field log

                    ## Sample index

                    ```js
                    const samples = ridge.filter(rock => rock.streak === "red")
                    ```

                    #geology  #fieldwork
                    """
                try sampleVault.create(main, data: Data(text.utf8))
                let paths = [
                    "Atlas/Hematite", "Atlas/Magnetite", "Atlas/Quartz", "Atlas/Red sandstone", "Atlas/Slate",
                    "Expeditions/First light", "Expeditions/Survey map", "Expeditions/Station 04",
                    "Expeditions/West pass", "Field notes/Equipment", "Field notes/Photo log",
                    "Field notes/Reading list", "Field notes/Water sources", "Field notes/Weather", "Packing list",
                    "Summer plans",
                ]
                for (i, p) in paths.enumerated() {
                    let name = (p as NSString).lastPathComponent
                    let other = (paths[(i + 3) % paths.count] as NSString).lastPathComponent
                    let content =
                        "# " + name + "\n\nSee [[" + other + "]] and [["
                        + ((i % 3 == 0) ? "Hematite" : "Survey map") + "]].\n"
                    try sampleVault.create(p + ".md", data: Data(content.utf8))
                }
                window.appearance = NSAppearance(named: .aqua)
                loadVault(sample, select: "Atlas/Hematite.md")
                vault = sampleVault
                openNote("Expeditions/Survey map.md")
                openNote(main)
                jump(NSRange(location: text.utf16.count, length: 0))
                editor.scrollToBeginningOfDocument(nil)
                guard editor.string == text, editor.tokens.contains(where: { $0.kind == .task }),
                    sampleVault.notes[main]?.outgoing.count == 4
                else { throw Failure("Open or parse failed.") }
                try shot("live")
                source()
                try shot("source")
                globalGraph()
                guard graph.nodes.count == 17 else { throw Failure("Graph failed.") }
                try shot("graph")
                live()
                window.appearance = NSAppearance(named: .darkAqua)
                try shot("dark")
                window.appearance = NSAppearance(named: .aqua)
                panes.selectedSegment = 2
                changePane()
                guard rows.count == 4 else { throw Failure("Links pane failed.") }
                panes.selectedSegment = 3
                changePane()
                guard rows.count == 3 else { throw Failure("Outline failed.") }
                startSearch(true)
                search.stringValue = "hemat"
                refresh()
                guard rows.first?.title == "Hematite" else { throw Failure("Quick open failed.") }
                selectResult(rows[0])
                guard current == "Atlas/Hematite.md" else { throw Failure("Note selection failed.") }
                openNote(main)
                window.makeFirstResponder(editor)
                let cursor = editor.string.utf16.count
                editor.replace(NSRange(location: cursor, length: 0), "\n- [x] collect")
                editor.insertNewline(nil)
                guard dirty else { throw Failure("No pending edit.") }
                RunLoop.current.run(until: Date().addingTimeInterval(1.0))
                guard editor.string.hasSuffix("\n- [ ] "), !dirty, !conflict else {
                    throw Failure("Editor save failed: " + status.stringValue)
                }
                guard try Document(sampleVault.checked(main)).text == editor.string else {
                    throw Failure("File mismatch.")
                }
                editor.breakUndoCoalescing()
                editor.undoManager?.removeAllActions()
                let before = editor.string
                editor.setSelectedRange(NSRange(location: 2, length: 3))
                bold()
                guard editor.string.hasPrefix("# **The**") else { throw Failure("Format shortcut failed.") }
                editor.undoManager?.undo()
                guard editor.string == before else {
                    throw Failure(
                        "Undo failed. length " + String(editor.string.count) + " expected " + String(before.count))
                }
                guard flush() else { throw Failure("Flush failed.") }
                let scratch = "Scratch.md"
                try sampleVault.create(scratch, data: Data())
                openNote(scratch)
                editor.insertText("[[Hema", replacementRange: editor.selectedRange())
                RunLoop.current.run(until: Date().addingTimeInterval(0.15))
                guard editor.choices.first?.title == "Atlas/Hematite.md" else {
                    throw Failure("Link completion failed.")
                }
                editor.accept(0)
                guard editor.string == "[[Hematite]]" else { throw Failure("Wrong wiki insertion.") }
                editor.replace(editor.selectedRange(), "\n/tab")
                indexEditor()
                editor.suggest()
                guard editor.choices.first?.title == "Table" else { throw Failure("Block picker failed.") }
                editor.accept(0)
                indexEditor()
                formatTable()
                guard editor.string.contains("| Name | Value |"), flush() else { throw Failure("Table failed.") }
                let image = NSImage(contentsOf: out.appendingPathComponent("live.png"))!
                editor.replace(editor.selectedRange(), "\n")
                pasteImage(image)
                editor.replace(editor.selectedRange(), "\nAfter image")
                indexEditor()
                guard editor.pictures.count == 1, flush() else { throw Failure("Image paste failed.") }
                try shot("embedded")
                let large = String(repeating: text + "\n", count: 380)
                try sampleVault.create("Large.md", data: Data(large.utf8))
                let started = DispatchTime.now().uptimeNanoseconds
                openNote("Large.md")
                let elapsed = Double(DispatchTime.now().uptimeNanoseconds - started) / 1e6
                print("Synthetic note bytes", large.utf8.count, "open ms", elapsed)
                var durations = [Double]()
                for _ in 0..<12 {
                    let t = DispatchTime.now().uptimeNanoseconds
                    editor.replace(NSRange(location: 32, length: 0), "a")
                    indexEditor()
                    durations.append(Double(DispatchTime.now().uptimeNanoseconds - t) / 1e6)
                }
                print("Edit + reindex ms median", durations.sorted()[6], "max", durations.max()!)
                guard flush() else { throw Failure("Large note save failed.") }
                openNote(main)
                try Data("External".utf8).write(to: sampleVault.checked(main))
                editor.replace(NSRange(location: 0, length: 0), "Draft")
                guard !flush(), conflict, try Document(sampleVault.checked(main)).text == "External" else {
                    throw Failure("Conflict detection failed.")
                }
                print(
                    "PASS UI: tabs, Live Preview, Source, graph, links, outline, quick open, numbering, write, undo and conflict"
                )
            } catch {
                FileHandle.standardError.write(Data(("UI test failed: " + error.localizedDescription + "\n").utf8))
                try? fm.removeItem(at: dir)
                exit(1)
            }
            try? fm.removeItem(at: dir)
            exit(0)
        }
    }
#endif
