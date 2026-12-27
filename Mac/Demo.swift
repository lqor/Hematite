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
                try shot("welcome")
                loadVault(sample, select: "Atlas/Hematite.md")
                vault = sampleVault
                closeTab()
                guard tabs.isEmpty, !blank.isHidden else { throw Failure("Empty workspace failed.") }
                try shot("blank")
                openNote("Atlas/Hematite.md")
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
                let graphAnchor = graph.positions()[3]
                graph.scaleView(1.7, around: graphAnchor)
                guard graph.target(graphAnchor) == 3 else { throw Failure("Graph zoom lost focus.") }
                graph.resetView()
                let pt = graph.convert(graph.positions()[0], to: nil)
                func dragEvent(_ kind: NSEvent.EventType, _ point: NSPoint) -> NSEvent {
                    NSEvent.mouseEvent(
                        with: kind, location: point, modifierFlags: [], timestamp: 0,
                        windowNumber: window.windowNumber, context: nil, eventNumber: 1, clickCount: 1, pressure: 1)!
                }
                let destination = NSPoint(x: pt.x + 18, y: pt.y + 10)
                graph.mouseDown(with: dragEvent(.leftMouseDown, pt))
                graph.mouseDragged(with: dragEvent(.leftMouseDragged, destination))
                graph.mouseUp(with: dragEvent(.leftMouseUp, destination))
                guard !graph.isHidden, current == main, graph.offset.x == 18 else {
                    throw Failure("Panning opened a note.")
                }
                toggleGraphScope()
                guard graph.local, graph.paths.count < 17, graph.paths.contains(main) else {
                    throw Failure("Local graph failed.")
                }
                toggleGraphScope()
                guard graph.paths.count == 17, graph.zoom == 1 else { throw Failure("Graph reset failed.") }
                live()
                window.appearance = NSAppearance(named: .darkAqua)
                try shot("dark")
                window.appearance = NSAppearance(named: .aqua)
                guard !window.isVisible, !NSApp.isActive else { throw Failure("Offscreen test became visible.") }
                guard let (check, _) = editor.tasks.first, let box = editor.taskBox(check) else {
                    throw Failure("Task layout failed.")
                }
                let inside = NSPoint(x: box.midX, y: box.midY)
                let caret = editor.selectedRange()
                guard editor.clickTask(at: inside, index: check), editor.string.contains("- [ ] Label samples"),
                    editor.selectedRange() == caret, editor.clickTask(at: inside, index: check),
                    editor.string == text, flush()
                else { throw Failure("Task toggle changed the wrong text or cursor.") }
                let originalTabs = tabs
                let quartz = "Atlas/Quartz.md"
                openNote(quartz, replaceTab: true)
                guard tabs.count == originalTabs.count, current == quartz, !tabs.contains(main) else {
                    throw Failure("Replace tab failed.")
                }
                goBack()
                guard current == main, tabs == originalTabs, editor.selectedRange() == caret else {
                    throw Failure("Back failed.")
                }
                goForward()
                guard current == quartz else { throw Failure("Forward failed.") }
                goBack()
                guard
                    let wiki = editor.tokens.first(where: {
                        $0.kind == .wiki && (editor.string as NSString).substring(with: $0.inner) == "Station 04"
                    })
                else { throw Failure("Missing wiki link.") }
                follow(wiki, newTab: true)
                guard tabs.count == originalTabs.count + 1, current == "Expeditions/Station 04.md" else {
                    throw Failure("Open in new tab failed.")
                }
                tabPrevious()
                guard current == main else { throw Failure("Previous tab failed.") }
                tabNext()
                closeTab()
                guard tabs == originalTabs, current == main else { throw Failure("Tab close failed.") }
                openNote(quartz)
                openNote(main)
                try Data("Updated on disk".utf8).write(to: sampleVault.checked(quartz))
                openNote(quartz)
                guard editor.string == "Updated on disk", editor.undoManager?.canUndo == false else {
                    throw Failure("Stale tab after external edit.")
                }
                // A successfully saved copy no longer needs a flush to its source.
                // Its changed text must never be reused as the original note.
                editor.replace(editor.selectedRange(), "Copy only")
                try sampleVault.create("Copy.md", data: Data(editor.string.utf8))
                dirty = false
                openNote("Copy.md")
                guard cached[quartz] == nil, editor.string.contains("Copy only") else {
                    throw Failure("Cached a copy over its source.")
                }
                closeTab()
                guard current == quartz, editor.string == "Updated on disk" else {
                    throw Failure("Restored the wrong buffer after saving a copy.")
                }
                closeTab()
                window.setContentSize(NSSize(width: 840, height: 500))
                layout()
                try shot("compact")
                guard !window.isVisible, scroll.bounds.width > 500, scroll.bounds.maxX <= root.bounds.maxX else {
                    throw Failure("Compact layout failed.")
                }
                window.setContentSize(NSSize(width: 1180, height: 770))
                layout()
                paneIndex = 2
                changePane()
                guard rows.count == 4 else { throw Failure("Links pane failed.") }
                paneIndex = 3
                changePane()
                guard rows.count == 3 else { throw Failure("Outline failed.") }
                toggleSidebar()
                switcher()
                picker.field.stringValue = "hemat"
                picker.updateResults()
                guard sidebarHidden, picker.matches.first?.title == "Hematite" else {
                    throw Failure("Quick open failed.")
                }
                picker.field.stringValue = "noSuchNote"
                picker.updateResults()
                guard picker.matches.isEmpty, !picker.empty.isHidden else { throw Failure("Empty results failed.") }
                picker.dismiss()
                guard sidebarHidden, paneIndex == 3, current == main else {
                    throw Failure("Quick Open changed the workspace.")
                }
                toggleSidebar()
                switcher()
                picker.field.stringValue = "s"
                picker.updateResults()
                try shot("switcher")
                guard
                    picker.control(
                        picker.field, textView: editor, doCommandBy: #selector(NSResponder.moveDown(_:))),
                    picker.index == 1,
                    picker.control(picker.field, textView: editor, doCommandBy: #selector(NSResponder.moveUp(_:))),
                    picker.index == 0
                else { throw Failure("Switcher arrows failed.") }
                picker.field.stringValue = "hemat"
                picker.updateResults()
                picker.choose(0, newTab: false)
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
                let instance = editor
                let selection = editor.selectedRange()
                openNote("Atlas/Hematite.md")
                guard editor !== instance, editor.undoManager?.canUndo == false else {
                    throw Failure("Shared undo across notes.")
                }
                openNote(main)
                guard editor === instance, editor.undoManager?.canUndo == true, editor.selectedRange() == selection
                else { throw Failure("Lost undo or selection while switching tabs.") }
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
                print("Edit + reindex ms upper median", durations.sorted()[6], "max", durations.max()!)
                guard flush() else { throw Failure("Large note save failed.") }
                jump(NSRange(location: large.utf16.count / 2, length: 0))
                editor.layoutManager?.ensureLayout(for: editor.textContainer!)
                scroll.contentView.scroll(to: NSPoint(x: 0, y: 800))
                let savedOffset = scroll.contentView.bounds.origin.y
                openNote(main)
                openNote("Large.md")
                guard savedOffset > 0, abs(scroll.contentView.bounds.origin.y - savedOffset) < 2 else {
                    throw Failure("Scroll restoration failed.")
                }
                paneIndex = 0
                changePane()
                let largeEditor = editor
                var switches = [Double]()
                for i in 0..<30 {
                    let path = i % 2 == 0 ? main : "Large.md"
                    let start = DispatchTime.now().uptimeNanoseconds
                    openNote(path)
                    switches.append(Double(DispatchTime.now().uptimeNanoseconds - start) / 1e6)
                    guard current == path, (editor === largeEditor) == (path == "Large.md") else {
                        throw Failure("Warm tab switch failed.")
                    }
                }
                print("Warm tab switch ms upper median", switches.sorted()[15], "p95", switches.sorted()[28])
                jump(NSRange(location: 32, length: 0))
                editor.render(all: false)
                let oldTask = editor.tasks.first!.0
                editor.replace(editor.selectedRange(), "🪨")
                guard !editor.fresh, editor.projectingLine, editor.displayIndex(oldTask) == oldTask + 2 else {
                    throw Failure("Long-note decorations moved while typing.")
                }
                indexEditor()
                guard editor.fresh, editor.tasks.first?.0 == oldTask + 2, flush() else {
                    throw Failure("Decoration offsets differed from parser.")
                }
                for p in paths.prefix(8) { openNote(p + ".md") }
                guard cached.count <= 5 else { throw Failure("Unbounded editor cache.") }
                openNote(main)
                guard !window.isVisible else { throw Failure("Test window was ordered on screen.") }
                try Data("External".utf8).write(to: sampleVault.checked(main))
                editor.replace(NSRange(location: 0, length: 0), "Draft")
                guard !flush(), conflict, try Document(sampleVault.checked(main)).text == "External" else {
                    throw Failure("Conflict detection failed.")
                }
                print(
                    "PASS offscreen UI: tabs, history, scroll, Live Preview, tasks, source, graph, links, outline, switcher, write, undo, external edits and conflict"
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
