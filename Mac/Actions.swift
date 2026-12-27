import AppKit

extension Studio {
    func fail(_ error: Error) {
        status.stringValue = error.localizedDescription
        status.toolTip = error.localizedDescription
        if !demo { NSAlert(error: error).runModal() }
    }
    func confirm(_ title: String, _ message: String, _ action: String) -> Bool {
        let alert = NSAlert()
        alert.messageText = title
        alert.informativeText = message
        alert.addButton(withTitle: action)
        alert.addButton(withTitle: "Cancel")
        return alert.runModal() == .alertFirstButtonReturn
    }

    @objc func choose() {
        picker.dismiss()
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.prompt = "Open vault"
        if panel.runModal() == .OK, let url = panel.url { loadVault(url) }
    }
    @objc func discover() {
        let known = Vault.discover()
        if known.isEmpty {
            choose()
            return
        }
        if known.count == 1, let folder = known.first {
            loadVault(folder)
            return
        }
        let menu = NSMenu()
        for folder in known {
            let item = menu.addItem(
                withTitle: folder.lastPathComponent, action: #selector(openKnown(_:)), keyEquivalent: "")
            item.representedObject = folder
            item.target = self
            item.toolTip = folder.path
        }
        menu.addItem(.separator())
        let chooseFolder = menu.addItem(
            withTitle: "Choose another folder…", action: #selector(choose), keyEquivalent: "")
        chooseFolder.target = self
        menu.popUp(positioning: nil, at: NSPoint(x: 41, y: 226), in: welcome.group)
    }
    @objc func openKnown(_ item: NSMenuItem) {
        if let folder = item.representedObject as? URL { loadVault(folder) }
    }
    func application(_ sender: NSApplication, open urls: [URL]) {
        guard let file = urls.first else { return }
        if window == nil { pendingFile = file } else { openFile(file) }
    }
    func openFile(_ file: URL) {
        var dir = file.deletingLastPathComponent()
        while dir.path != "/"
            && !FileManager.default.fileExists(atPath: dir.appendingPathComponent(".obsidian").path)
        {
            dir = dir.deletingLastPathComponent()
        }
        if dir.path == "/" { dir = file.deletingLastPathComponent() }
        loadVault(dir, select: file.pathComponents.dropFirst(dir.pathComponents.count).joined(separator: "/"))
    }
    func loadVault(_ url: URL, select: String? = nil) {
        guard flush(), !busy else { return }
        busy = true
        defer { busy = false }
        do {
            let v = Vault(url)
            try v.scan()
            guard v.errors.isEmpty || !v.notes.isEmpty else {
                throw Failure("Cannot read this folder. Check access in System Settings.")
            }
            vault = v
            if !demo { UserDefaults.standard.set(v.root.path, forKey: "folder") }
            tabs = []
            positions = [:]
            cached = [:]
            cacheOrder = []
            backStack = []
            forwardStack = []
            paneIndex = 0
            cursors = [:]
            collapsed =
                demo
                ? []
                : Set(
                    v.notes.keys.compactMap { p -> String? in
                        guard p.contains("/") else { return nil }
                        return String(p.prefix(while: { $0 != "/" }))
                    })
            search.stringValue = ""
            picker.dismiss()
            vaultTitle.stringValue = v.root.lastPathComponent
            vaultTitle.toolTip = v.root.path
            welcome.isHidden = true
            editor.thumbnails.removeAllObjects()
            editor.lineNumbers = v.lineNumbers
            clearNote()
            let daily = v.dailyStartup ? (try? v.today())?.0 : nil
            let previous = demo ? nil : UserDefaults.standard.string(forKey: "note:" + v.root.path)
            let first = [select, daily, previous, v.search("").first?.path].compactMap { $0 }.first {
                v.notes[$0] != nil
            }
            if let first {
                openNote(first)
            } else {
                drawTabs()
                refresh()
            }
        } catch { fail(error) }
    }
    @objc func rescanVault() {
        guard let v = vault, flush() else { return }
        do {
            try v.scan()
            editor.thumbnails.removeAllObjects()
            cached.removeAll()
            cacheOrder.removeAll()
            tabs.removeAll { v.notes[$0] == nil }
            if v.notes[current] != nil {
                openNote(current, reload: true)
            } else {
                clearNote()
                drawTabs()
            }
        } catch { fail(error) }
    }

    func openNote(_ path: String, reload: Bool = false, record: Bool = true, replaceTab: Bool = false) {
        guard let v = vault, v.notes[path] != nil else { return }
        if !reload && current == path {
            returnToEditor()
            refresh()
            return
        }
        if !reload && !flush() { return }
        do {
            let next = try Document(v.checked(path))
            parseTimer?.invalidate()
            saveTimer?.invalidate()
            loading = true
            let previous = current
            if !previous.isEmpty {
                cursors[previous] = editor.selectedRange()
                positions[previous] = scroll.contentView.bounds.origin.y
                if previous != path, let d = doc {
                    if record {
                        backStack.append(previous)
                        forwardStack = []
                    }
                    editor.dismissSuggestions()
                    editor.breakUndoCoalescing()
                    if !editor.fresh { editor.rescan() }
                    editor.delegate = nil
                    // Save a Copy can leave a different buffer behind. Compare the parsed
                    // UTF-16 units exactly, without transcoding the live NSTextView to UTF-8.
                    if tabs.contains(previous) && d.original.count <= 1_048_576 && editor.pictures.count <= 3
                        && editor.fresh && editor.lastSource == Array(d.text.utf16)
                    {
                        cached[previous] = (editor, scroll, d.original)
                        cacheOrder.removeAll { $0 == previous }
                        cacheOrder.append(previous)
                    }
                }
            }
            if !tabs.contains(path) {
                if replaceTab, let i = tabs.firstIndex(of: previous) { tabs[i] = path } else { tabs.append(path) }
            }
            current = path
            doc = next
            dirty = false
            conflict = false
            window.title = (v.notes[path]?.title ?? path) + " — Hematite"
            window.isDocumentEdited = false
            breadcrumb.stringValue = String(path.dropLast(3)).replacingOccurrences(of: "/", with: "   /   ")
            breadcrumb.toolTip = path
            let old = editor
            let oldScroll = scroll
            let stored = cached.removeValue(forKey: path)
            cacheOrder.removeAll { $0 == path }
            while cacheOrder.count > 5 { cached.removeValue(forKey: cacheOrder.removeFirst()) }
            let reuse = !reload && stored?.baseline == next.original
            if reuse, let stored {
                editor = stored.editor
                scroll = stored.scroll
            } else if previous != path && !previous.isEmpty {
                editor = Editor(frame: NSRect(origin: .zero, size: scroll.contentSize))
                editor.setup()
                scroll = NSScrollView(frame: oldScroll.frame)
                setupScroll()
            }
            editor.owner = self
            editor.delegate = self
            // Keep the text view in its own scroll view. Reparenting the text view
            // can invalidate layout for the entire note, even at the same width.
            let resized = scroll.frame.size != oldScroll.frame.size
            let restyle =
                editor.baseSize != old.baseSize || editor.live != old.live
                || ((!editor.pictures.isEmpty) && (resized || editor.lineNumbers != old.lineNumbers))
            let relayout = !reuse || resized || editor.lineNumbers != old.lineNumbers
            editor.baseSize = old.baseSize
            editor.live = old.live
            editor.lineNumbers = old.lineNumbers
            if scroll !== oldScroll {
                if scroll.frame != oldScroll.frame { scroll.frame = oldScroll.frame }
                root.replaceSubview(oldScroll, with: scroll)
            }
            if relayout { sizeEditor() }
            if !reuse {
                editor.load(next)
                if let saved = cursors[path], NSMaxRange(saved) <= next.text.utf16.count { jump(saved) }
            } else if restyle {
                editor.render(all: true)
            }
            if relayout || restyle, let y = positions[path] {
                editor.layoutManager?.ensureLayout(
                    forBoundingRect: NSRect(
                        x: 0, y: y, width: scroll.contentSize.width, height: scroll.contentSize.height),
                    in: editor.textContainer!)
                scroll.contentView.scroll(
                    to: NSPoint(x: 0, y: max(0, min(editor.frame.height - scroll.contentSize.height, y))))
                scroll.reflectScrolledClipView(scroll.contentView)
            }
            revealPath(path)
            let wasGraph = !graph.isHidden
            returnToEditor()
            if !wasGraph {
                if reuse, let note = v.notes[path] {
                    count.stringValue =
                        "\(editor.lineStarts.count) lines  ·  \(note.outgoing.count) links  ·  UTF-8"
                } else {
                    indexEditor()
                }
            }
            loading = false
            drawTabs()
            refresh()
            if let i = rows.firstIndex(where: { $0.path == current }) { list.scrollRowToVisible(i) }
            let pending = v.versions(path).appendingPathComponent("Pending.md")
            status.stringValue = next.mixed ? "Read-only · Mixed line endings" : "Saved"
            status.toolTip = nil
            if !demo {
                UserDefaults.standard.set(path, forKey: "note:" + v.root.path)
                if let data = try? Data(contentsOf: pending), data != next.original {
                    if confirm(
                        "A draft is available",
                        "A previous save did not complete. Review or copy the draft before editing this note.",
                        "Show draft")
                    {
                        NSWorkspace.shared.activateFileViewerSelecting([pending])
                    }
                }
            }
        } catch { fail(error) }
    }

    func textDidChange(_ notification: Notification) {
        guard !loading, !editor.styling, doc != nil else { return }
        editor.fresh = false
        dirty = true
        window.isDocumentEdited = true
        status.stringValue = conflict ? "Conflict · Save a copy or reload" : "Editing…"
        parseTimer?.invalidate()
        saveTimer?.invalidate()
        // Keep short notes styled in the same event cycle. Avoid blocking long-note input.
        if (editor.textStorage?.length ?? 0) < 32_000 && !editor.hasMarkedText() { editor.rescan() }
        parseTimer = Timer.scheduledTimer(withTimeInterval: 0.045, repeats: false) { [weak self] _ in
            self?.indexEditor()
            self?.editor.suggest()
        }
        if !conflict {
            saveTimer = Timer.scheduledTimer(withTimeInterval: 0.65, repeats: false) { [weak self] _ in
                _ = self?.flush(interactive: false)
            }
        }
    }
    func textViewDidChangeSelection(_ notification: Notification) {
        if !loading && !editor.styling {
            editor.dismissSuggestions()
            editor.render(all: false)
        }
    }
    func indexEditor() {
        guard let v = vault, let note = v.notes[current], !editor.hasMarkedText() else { return }
        if !editor.fresh { editor.rescan() }
        guard editor.fresh else { return }
        let previous = note.targets
        note.update(editor.string, editor.tokens)
        if note.targets != previous { v.connect(note) }
        if graph.isHidden {
            count.stringValue = "\(editor.lineStarts.count) lines  ·  \(note.outgoing.count) links  ·  UTF-8"
        }
        if !loading && (paneIndex >= 2 || !search.stringValue.isEmpty) { refresh() }
    }
    @discardableResult
    func flush(interactive: Bool = true) -> Bool {
        saveTimer?.invalidate()
        guard dirty else { return true }
        guard var d = doc, let v = vault, !editor.hasMarkedText() else { return false }
        do {
            try v.save(current, doc: &d, text: editor.string)
            doc = d
            dirty = false
            conflict = false
            window.isDocumentEdited = false
            status.stringValue = "Saved"
            status.toolTip = nil
            indexEditor()
            return true
        } catch {
            conflict = true
            status.stringValue = "Save blocked · ⌘⇧S to save a copy"
            status.toolTip = error.localizedDescription
            if interactive { fail(error) }
            return false
        }
    }
    @objc func save() { flush() }
    @objc func reload() {
        guard !current.isEmpty else { return }
        if dirty
            && !confirm("Reload from disk?", "Your edits will be copied to Recovery before reloading.", "Reload")
        {
            return
        }
        do {
            if dirty, let v = vault, let doc {
                try v.snapshot(doc.bytes(editor.string), path: current, draft: false)
            }
            openNote(current, reload: true)
        } catch { fail(error) }
    }
    @objc func recovery() {
        guard let v = vault, doc != nil else { return }
        let dir = v.versions(current)
        if v.fm.fileExists(atPath: dir.path) {
            NSWorkspace.shared.open(dir)
        } else {
            status.stringValue = "No recovery copies yet"
        }
    }
    @objc func reveal() {
        if let doc { NSWorkspace.shared.activateFileViewerSelecting([doc.url]) }
    }
    func windowShouldClose(_ sender: NSWindow) -> Bool { flush() }
    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        flush() ? .terminateNow : .terminateCancel
    }
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }
    func applicationDidBecomeActive(_ notification: Notification) {
        guard !demo, !loading, !busy, !dirty, let d = doc else { return }
        if let data = try? Data(contentsOf: d.url) {
            if data != d.original { openNote(current, reload: true) }
        } else {
            status.stringValue = "Note unavailable on disk"
        }
    }

    @objc func newNote() { promptNote(copy: false) }
    @objc func saveCopy() { promptNote(copy: true) }
    func promptNote(copy: Bool, initial: String = "") {
        picker.dismiss()
        guard let v = vault else {
            choose()
            return
        }
        if !copy && !flush() { return }
        let alert = NSAlert()
        alert.messageText = copy ? "Save a copy" : "New note"
        alert.informativeText = "Enter a name or folder/name inside this vault."
        let field = NSTextField(frame: NSRect(x: 0, y: 0, width: 330, height: 26))
        field.stringValue = copy ? String(current.dropLast(3)) + " copy" : initial
        field.placeholderString = "Note title"
        alert.accessoryView = field
        alert.window.initialFirstResponder = field
        alert.addButton(withTitle: "Create")
        alert.addButton(withTitle: "Cancel")
        guard alert.runModal() == .alertFirstButtonReturn else { return }
        var p = field.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !p.isEmpty else { return }
        if !p.lowercased().hasSuffix(".md") { p += ".md" }
        do {
            try v.create(p, data: copy ? Data(editor.string.utf8) : Data())
            if copy {
                if let original = try? Document(v.checked(current)), let note = v.notes[current],
                    let tokens = try? Core.parse(original.text)
                {
                    note.update(original.text, tokens)
                    v.connect(note)
                }
                dirty = false
                conflict = false
            }
            changePane()
            openNote(p)
        } catch { fail(error) }
    }
    @objc func today() {
        guard let v = vault, flush() else { return }
        do {
            let (path, body) = try v.today()
            if v.notes[path] == nil {
                let info =
                    body == nil
                    ? "The configured template is missing. Create a blank note at \(path)?" : "Create \(path)?"
                guard confirm("Daily note", info, "Create") else { return }
                try v.create(path, data: Data((body ?? "").utf8))
            }
            openNote(path)
        } catch { fail(error) }
    }
    func pasteImage(_ image: NSImage) {
        guard let v = vault, let d = doc, editor.isEditable, let tiff = image.tiffRepresentation,
            let bitmap = NSBitmapImageRep(data: tiff),
            let data = bitmap.representation(using: .png, properties: [:])
        else { return }
        let name = "Pasted image " + String(UUID().uuidString.prefix(12)) + ".png"
        let path = (current as NSString).deletingLastPathComponent
        do {
            try v.create(path.isEmpty ? name : path + "/" + name, data: data)
            if doc?.url == d.url { editor.replace(editor.selectedRange(), "![[\(name)]]") }
        } catch { fail(error) }
    }
    func follow(_ t: Token, newTab: Bool = false) {
        guard let v = vault else { return }
        let ns = editor.string as NSString
        if t.kind == .tag {
            findVault()
            search.stringValue = ns.substring(with: t.range)
            refresh()
            return
        }
        let target = ns.substring(with: t.inner)
        if let url = URL(string: target), let scheme = url.scheme?.lowercased(),
            ["https", "http", "mailto"].contains(scheme)
        {
            NSWorkspace.shared.open(url)
            return
        }
        guard let p = v.resolve(target, from: current, wiki: t.isWiki) else {
            status.stringValue = "Missing or ambiguous target"
            if t.kind == .wiki && !target.contains("#") { promptNote(copy: false, initial: target) }
            return
        }
        if v.notes[p] != nil {
            if p != current { openNote(p, replaceTab: !newTab) }
            guard current == p, let hash = target.firstIndex(of: "#") else { return }
            let fragment = String(target[target.index(after: hash)...]).removingPercentEncoding ?? ""
            let body = editor.string as NSString
            if let heading = editor.tokens.first(where: {
                $0.kind == .heading
                    && body.substring(with: $0.inner).caseInsensitiveCompare(fragment) == .orderedSame
            }) {
                jump(NSRange(location: heading.range.location, length: 0))
            }
        } else if let url = try? v.checked(p) {
            NSWorkspace.shared.activateFileViewerSelecting([url])
        }
    }

    @objc func bold() { editor.wrap("**") }
    @objc func italic() { editor.wrap("*") }
    @objc func code() { editor.wrap("`") }
    @objc func toggleNumbers() {
        editor.lineNumbers.toggle()
        sizeEditor()
        editor.needsDisplay = true
    }
    @objc func zoomIn() {
        editor.baseSize = min(32, editor.baseSize + 1)
        editor.render(all: true)
    }
    @objc func zoomOut() {
        editor.baseSize = max(11, editor.baseSize - 1)
        editor.render(all: true)
    }
    @objc func live() {
        modeIndex = 0
        changeMode()
    }
    @objc func source() {
        modeIndex = 1
        changeMode()
    }
    func menu() {
        let bar = NSMenu()
        NSApp.mainMenu = bar
        func group(_ s: String) -> NSMenu {
            let item = bar.addItem(withTitle: s, action: nil, keyEquivalent: "")
            let m = NSMenu(title: s)
            item.submenu = m
            return m
        }
        @discardableResult
        func add(
            _ m: NSMenu, _ title: String, _ action: Selector, _ key: String = "",
            _ mods: NSEvent.ModifierFlags = .command, _ responder: Bool = false
        ) -> NSMenuItem {
            let item = m.addItem(withTitle: title, action: action, keyEquivalent: key)
            item.keyEquivalentModifierMask = mods
            if !responder { item.target = self }
            return item
        }
        let shift: NSEvent.ModifierFlags = [.shift, .command]
        let app = group("Hematite")
        add(app, "About Hematite", #selector(NSApplication.orderFrontStandardAboutPanel(_:)), "", .command, true)
        app.addItem(.separator())
        add(app, "Hide Hematite", #selector(NSApplication.hide(_:)), "h", .command, true)
        add(app, "Quit Hematite", #selector(NSApplication.terminate(_:)), "q", .command, true)
        let file = group("File")
        add(file, "New Note…", #selector(newNote), "n")
        add(file, "Open Vault…", #selector(choose), "o", shift)
        add(file, "Quick Open", #selector(switcher), "o")
        add(file, "Daily Note", #selector(today), "d", shift)
        add(file, "Close Tab", #selector(closeTab), "w")
        file.addItem(.separator())
        add(file, "Save", #selector(save), "s")
        add(file, "Save a Copy…", #selector(saveCopy), "s", shift)
        add(file, "Reload from Disk", #selector(reload))
        add(file, "Rescan Vault", #selector(rescanVault), "r")
        add(file, "Show Recovery Copies", #selector(recovery))
        add(file, "Reveal in Finder", #selector(reveal))
        let edit = group("Edit")
        add(edit, "Undo", Selector(("undo:")), "z", .command, true)
        add(edit, "Redo", Selector(("redo:")), "z", shift, true)
        edit.addItem(.separator())
        for (s, key, action) in [
            ("Cut", "x", "cut:"), ("Copy", "c", "copy:"), ("Paste", "v", "paste:"),
            ("Select All", "a", "selectAll:"),
        ] {
            add(edit, s, Selector(action), key, .command, true)
        }
        add(edit, "Find…", #selector(NSTextView.performFindPanelAction(_:)), "f", .command, true).tag =
            NSTextFinder.Action.showFindInterface.rawValue
        add(edit, "Search Vault", #selector(findVault), "f", shift)
        let format = group("Format")
        add(format, "Bold", #selector(bold), "b")
        add(format, "Italic", #selector(italic), "i")
        add(format, "Inline Code", #selector(code), "e")
        add(format, "Format Table", #selector(formatTable), "t", shift)
        let view = group("View")
        add(view, "Back", #selector(goBack), "[")
        add(view, "Forward", #selector(goForward), "]")
        add(view, "Previous Tab", #selector(tabPrevious), "[", shift)
        add(view, "Next Tab", #selector(tabNext), "]", shift)
        view.addItem(.separator())
        add(view, "Live Preview", #selector(live), "1")
        add(view, "Source", #selector(source), "2")
        add(view, "Graph", #selector(globalGraph), "g")
        add(view, "Local Graph", #selector(localGraph), "g", shift)
        add(view, "Toggle Sidebar", #selector(toggleSidebar), "0")
        add(view, "Toggle Line Numbers", #selector(toggleNumbers))
        add(view, "Increase Text Size", #selector(zoomIn), "=")
        add(view, "Decrease Text Size", #selector(zoomOut), "-")
    }
}
