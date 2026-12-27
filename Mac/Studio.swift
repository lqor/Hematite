import AppKit

class Panel: NSView {
    var fill: NSColor = .textBackgroundColor
    override var isFlipped: Bool { true }
    override func draw(_ dirtyRect: NSRect) {
        fill.setFill()
        bounds.fill()
    }
}

func label(_ text: String, _ size: CGFloat = 13, _ weight: NSFont.Weight = .regular) -> NSTextField {
    let v = NSTextField(labelWithString: text)
    v.font = .systemFont(ofSize: size, weight: weight)
    v.lineBreakMode = .byTruncatingTail
    v.maximumNumberOfLines = 1
    return v
}

final class Studio: NSObject, NSApplicationDelegate, NSWindowDelegate, NSTableViewDataSource, NSTableViewDelegate,
    NSTextViewDelegate, NSSearchFieldDelegate
{
    var window: NSWindow!
    let root = Panel(), sidebar = Panel(), header = Panel(), tabBar = Panel()
    let vaultTitle = label("Open a vault", 15, .semibold)
    let heading = label("FILES", 11, .semibold)
    let breadcrumb = label("Hematite", 13, .medium)
    let status = label("Choose a Markdown folder to begin", 12)
    let count = label("", 12)
    let sidebarCount = label("", 12)
    let search = NSSearchField()
    let list = NSTableView()
    let listScroll = NSScrollView()
    var scroll = NSScrollView()
    var editor = Editor(frame: NSRect(x: 0, y: 0, width: 750, height: 600))
    let graph = Graph()
    let picker = Switcher()
    var paneIndex = 0, modeIndex = 0
    let listHint = label("", 13)
    let rail = Panel(), tabCanvas = Panel()
    let tabsScroll = NSScrollView()
    let divider = Divider()
    var paneButtons = [Tool](), modeButtons = [Tool]()
    var chooseVaultButton: Tool!, backButton: Tool!, nextButton: Tool!, foldButton: Tool!, newButton: Tool!
    var sideWidth: CGFloat = 236
    var backStack = [String](), forwardStack = [String]()
    var cached = [String: (editor: Editor, scroll: NSScrollView, baseline: Data)]()
    var positions = [String: CGFloat]()
    var cacheOrder = [String]()
    let welcome = StartPage(), blank = StartPage()
    var vault: Vault?
    var doc: Document?
    var current = ""
    var tabs = [String]()
    var tabFaces = [TabFace]()
    var cursors = [String: NSRange]()
    var rows = [Row]()
    var collapsed = Set<String>()
    var resultIndex = 0
    var loading = false
    var dirty = false
    var conflict = false
    var busy = false
    var sidebarHidden = false
    var saveTimer: Timer?
    var parseTimer: Timer?
    var demo = false
    var pendingFile: URL?
    struct Row {
        let title: String
        let symbol: String
        let path: String
        var indent: Int = 0
        var offset: Int? = nil
        var detail: String? = nil
    }
    func applicationDidFinishLaunching(_ note: Notification) {
        if !demo { menu() }
        window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 1180, height: 770),
            styleMask: [.titled, .resizable, .closable, .miniaturizable], backing: .buffered, defer: false)
        window.title = "Hematite"
        window.titlebarAppearsTransparent = true
        window.isReleasedWhenClosed = false
        window.minSize = NSSize(width: 840, height: 500)
        window.contentView = root
        window.titleVisibility = .hidden
        window.backgroundColor = .shelf
        window.tabbingMode = .disallowed
        setupWorkspace()
        welcome.prepare(self, initial: true)
        blank.prepare(self, initial: false)
        window.delegate = self
        window.center()
        layout()
        #if TEST_UI
            precondition(!window.isVisible)
            runDemo()
            return
        #else
            window.makeKeyAndOrderFront(nil)
            if let file = pendingFile {
                openFile(file)
            } else if let i = CommandLine.arguments.firstIndex(of: "--vault"), i + 1 < CommandLine.arguments.count {
                loadVault(URL(fileURLWithPath: CommandLine.arguments[i + 1], isDirectory: true))
            } else if let p = UserDefaults.standard.string(forKey: "folder"),
                FileManager.default.fileExists(atPath: p)
            {
                loadVault(URL(fileURLWithPath: p, isDirectory: true))
            }
        #endif
    }

    func layout() {
        let w = root.bounds.width
        let h = root.bounds.height
        let sw = min(sideWidth, max(210, w - 550))
        let left: CGFloat = sidebarHidden ? 0 : sw + 42
        rail.isHidden = sidebarHidden
        sidebar.isHidden = sidebarHidden
        divider.isHidden = sidebarHidden
        rail.frame = NSRect(x: 0, y: 0, width: 42, height: h)
        chooseVaultButton.frame.origin.y = h - 39
        sidebar.frame = NSRect(x: 42, y: 0, width: sw, height: h)
        vaultTitle.frame = NSRect(x: 14, y: 12, width: sw - 60, height: 21)
        newButton.frame.origin.x = sw - 38
        search.frame = NSRect(x: 11, y: 46, width: sw - 22, height: 27)
        heading.frame = NSRect(x: 15, y: 88, width: sw - 55, height: 17)
        foldButton.frame.origin.x = sw - 34
        listScroll.frame = NSRect(x: 6, y: 113, width: sw - 12, height: max(0, h - 146))
        list.tableColumns[0].width = listScroll.contentSize.width
        listHint.frame = NSRect(x: 15, y: 125, width: sw - 30, height: 40)
        sidebarCount.frame = NSRect(x: 14, y: h - 24, width: sw - 23, height: 18)
        divider.frame = NSRect(x: left - 3, y: 0, width: 7, height: h)
        let content = w - left
        tabBar.frame = NSRect(x: left, y: 0, width: content, height: 42)
        tabsScroll.frame = NSRect(x: 44, y: 6, width: content - 82, height: 36)
        header.frame = NSRect(x: left, y: 42, width: content, height: 34)
        breadcrumb.frame = NSRect(x: 96, y: 9, width: content - 198, height: 18)
        for b in modeButtons { b.frame.origin.x = content - 100 + CGFloat(b.tag) * 30 }
        scroll.frame = NSRect(x: left, y: 76, width: content, height: h - 104)
        sizeEditor()
        graph.frame = scroll.frame
        welcome.frame = root.bounds
        blank.frame = scroll.frame
        status.frame = NSRect(x: left + 14, y: h - 22, width: content - 248, height: 17)
        count.frame = NSRect(x: w - 238, y: h - 22, width: 222, height: 17)
        drawTabs()
    }
    func sizeEditor() {
        let w = scroll.contentSize.width
        let inset = NSSize(width: max(editor.lineNumbers ? 48 : 30, (w - 720) / 2), height: 25)
        let size = NSSize(width: w, height: max(scroll.contentSize.height, editor.frame.height))
        if editor.textContainerInset != inset { editor.textContainerInset = inset }
        if editor.minSize != scroll.contentSize { editor.minSize = scroll.contentSize }
        if editor.frame.size != size { editor.setFrameSize(size) }
    }
    func windowDidResize(_ notification: Notification) { layout() }
    func windowDidEndLiveResize(_ notification: Notification) { editor.render(all: true) }
    @objc func toggleSidebar() {
        sidebarHidden.toggle()
        layout()
        editor.render(all: true)
    }
    @objc func tabClick(_ b: NSButton) { openNote(tabs[b.tag]) }
    @objc func closeTab() {
        if picker.superview != nil {
            picker.dismiss()
            return
        }
        guard flush(), let i = tabs.firstIndex(of: current) else { return }
        if !graph.isHidden {
            returnToEditor()
            return
        }
        let closing = current
        if tabs.count > 1 {
            let neighbor = tabs[i + 1 < tabs.count ? i + 1 : i - 1]
            openNote(neighbor)
            guard current == neighbor else { return }
        }
        tabs.remove(at: i)
        cached.removeValue(forKey: closing)
        cacheOrder.removeAll { $0 == closing }
        if tabs.isEmpty { clearNote() }
        drawTabs()
    }
    func clearNote() {
        parseTimer?.invalidate()
        saveTimer?.invalidate()
        current = ""
        doc = nil
        window.title = "Hematite"
        modeIndex = editor.live ? 0 : 1
        editor.isEditable = false
        loading = true
        editor.string = ""
        editor.undoManager?.removeAllActions()
        editor.rescan()
        loading = false
        graph.isHidden = true
        scroll.isHidden = false
        breadcrumb.stringValue = "Hematite"
        status.stringValue = "Select a note or press ⌘N"
        count.stringValue = ""
        refresh()
    }
    @objc func changeMode() {
        guard vault != nil else { return }
        picker.dismiss()
        defer { updateTools() }
        if modeIndex == 2 {
            showGraph(local: false)
        } else {
            let leavingGraph = !graph.isHidden
            graph.isHidden = true
            scroll.isHidden = false
            if leavingGraph {
                breadcrumb.stringValue =
                    current.isEmpty
                    ? "Hematite" : String(current.dropLast(3)).replacingOccurrences(of: "/", with: "   /   ")
                count.stringValue = ""
                indexEditor()
            }
            if editor.live != (modeIndex == 0) {
                editor.live = modeIndex == 0
                if !editor.fresh { editor.rescan() }
                editor.render(all: true)
                editor.scrollRangeToVisible(editor.selectedRange())
            }
            window.makeFirstResponder(editor)
        }
    }
    func showGraph(local: Bool) {
        guard let vault else { return }
        picker.dismiss()
        indexEditor()
        modeIndex = 2
        graph.configure(vault, focus: current, local: local)
        breadcrumb.stringValue =
            local && !current.isEmpty
            ? "Local graph   /   " + (vault.notes[current]?.title ?? current) : "Graph view"
        count.stringValue = "\(graph.paths.count) notes  ·  \(graph.edges.count/2) links"
        scroll.isHidden = true
        graph.isHidden = false
        graph.needsDisplay = true
        updateTools()
        window.makeFirstResponder(graph)
    }
    @objc func globalGraph() { showGraph(local: false) }
    @objc func localGraph() { showGraph(local: true) }
    @objc func changePane() {
        search.stringValue = ""
        resultIndex = 0
        refresh()
    }
    func refresh() {
        updateTools()
        rows = []
        guard let v = vault else {
            list.reloadData()
            return
        }
        sidebarCount.stringValue =
            "\(v.notes.count) notes  ·  \(v.files.count-v.notes.count) other files"
            + (v.skipped > 0 || !v.errors.isEmpty ? "  ⚠︎ \(v.skipped+v.errors.count)" : "")
        let query = search.stringValue
        if !query.isEmpty {
            rows = v.search(query).map {
                Row(title: $0.title, symbol: "doc.text", path: $0.path, detail: $0.path)
            }
            heading.stringValue = "RESULTS" + "   \(rows.count)"
        } else {
            heading.stringValue = ["FILES", "RECENT", "LINKS", "OUTLINE", "TAGS"][max(0, paneIndex)]
            switch paneIndex {
            case 1:
                rows = v.search("").prefix(60).map { Row(title: $0.title, symbol: "clock", path: $0.path) }
            case 2:
                for p in v.notes.keys.sorted() where v.notes[p]!.outgoing.contains(current) {
                    rows.append(
                        Row(title: v.notes[p]!.title, symbol: "arrow.down.left", path: p, detail: "Backlink"))
                }
                for p in v.notes[current]?.outgoing.sorted() ?? [] {
                    rows.append(
                        Row(title: v.notes[p]?.title ?? p, symbol: "arrow.up.right", path: p, detail: "Outgoing"))
                }
            case 3:
                let ns = editor.string as NSString
                for t in editor.tokens where t.kind == .heading && NSMaxRange(t.inner) <= ns.length {
                    rows.append(
                        Row(
                            title: ns.substring(with: t.inner), symbol: "number", path: current,
                            indent: max(0, t.inner.location - t.range.location - 2), offset: t.range.location))
                }
            case 4:
                let tags = Set(v.notes.values.flatMap { $0.tags })
                rows = tags.sorted().map { Row(title: $0, symbol: "number", path: "") }
            default:
                var seen = Set<String>()
                let paths = v.fileOrder()
                for p in paths {
                    let parts = p.split(separator: "/")
                    var folder = ""
                    var visible = true
                    for (i, part) in parts.dropLast().enumerated() {
                        folder += (folder.isEmpty ? "" : "/") + part
                        if seen.insert(folder).inserted {
                            rows.append(
                                Row(
                                    title: String(part),
                                    symbol: collapsed.contains(folder) ? "chevron.right" : "chevron.down",
                                    path: folder, indent: i))
                        }
                        if collapsed.contains(folder) {
                            visible = false
                            break
                        }
                    }
                    if visible {
                        rows.append(
                            Row(title: v.notes[p]!.title, symbol: "doc.text", path: p, indent: parts.count - 1))
                    }
                }
            }
        }
        listHint.stringValue =
            query.isEmpty
            ? [
                "This vault has no notes", "No recent notes", "No links for this note", "No headings in this note",
                "No tags in this vault",
            ][paneIndex] : "No matching notes"
        listHint.isHidden = !rows.isEmpty
        if !rows.indices.contains(resultIndex) { resultIndex = 0 }
        list.reloadData()
    }
    func numberOfRows(in tableView: NSTableView) -> Int { rows.count }
    func tableView(_ tableView: NSTableView, heightOfRow row: Int) -> CGFloat { rows[row].detail == nil ? 27 : 44 }
    func tableView(_ tableView: NSTableView, viewFor tableColumn: NSTableColumn?, row: Int) -> NSView? {
        let item = rows[row]
        let h: CGFloat = item.detail == nil ? 27 : 44
        let box = TreeRow(frame: NSRect(x: 0, y: 0, width: tableView.bounds.width, height: h))
        let depth = min(item.indent, 7)
        let x = CGFloat(depth * 15 + 7)
        let active = !current.isEmpty && current == item.path
        let focused = !search.stringValue.isEmpty && row == resultIndex
        box.depth = depth
        box.selected = (active && search.stringValue.isEmpty && item.offset == nil) || focused
        let folder = item.symbol.hasPrefix("chevron")
        let plain = item.symbol == "doc.text" && item.detail == nil
        if !plain {
            let icon = NSImageView(frame: NSRect(x: x, y: 6, width: 14, height: 15))
            icon.image = NSImage(systemSymbolName: item.symbol, accessibilityDescription: nil)?
                .withSymbolConfiguration(.init(pointSize: folder ? 10 : 12, weight: .medium))
            icon.contentTintColor = .secondaryLabelColor
            box.addSubview(icon)
        }
        let name = label(item.title, 13, active || folder ? .medium : .regular)
        let indent = x + (plain ? 6 : 20)
        name.frame = NSRect(x: indent, y: 6, width: max(20, box.bounds.width - indent - 7), height: 18)
        name.textColor = active || folder ? .labelColor : .surface(0.31, 0.75)
        name.autoresizingMask = [.width]
        box.addSubview(name)
        if let detail = item.detail {
            let sub = label(detail, 11)
            sub.textColor = .secondaryLabelColor
            sub.frame = NSRect(x: indent, y: 24, width: name.frame.width, height: 16)
            sub.autoresizingMask = [.width]
            box.addSubview(sub)
        }
        box.toolTip = item.path
        return box
    }
    @objc func clickedRow() {
        let i = list.clickedRow
        guard rows.indices.contains(i) else { return }
        let row = rows[i]
        if row.symbol.hasPrefix("chevron") {
            if !collapsed.insert(row.path).inserted { collapsed.remove(row.path) }
            refresh()
        } else if row.path.isEmpty {
            search.stringValue = row.title
            refresh()
        } else {
            selectResult(row)
        }
    }
    func selectResult(_ row: Row) {
        let q = search.stringValue
        openNote(row.path, replaceTab: NSApp.currentEvent?.modifierFlags.contains(.command) != true)
        guard current == row.path else { return }
        if let offset = row.offset {
            jump(NSRange(location: offset, length: 0))
        } else if !q.isEmpty {
            let r = (editor.string as NSString).range(of: q, options: .caseInsensitive)
            if r.location != NSNotFound { jump(r) }
        }
    }
    func jump(_ r: NSRange) {
        guard NSMaxRange(r) <= editor.string.utf16.count else { return }
        editor.setSelectedRange(r)
        editor.scrollRangeToVisible(r)
    }
    func controlTextDidChange(_ obj: Notification) {
        resultIndex = 0
        refresh()
    }
    @objc func searchReturn() {
        guard NSApp.currentEvent?.type == .keyDown, NSApp.currentEvent?.keyCode == 36 else { return }
        if rows.indices.contains(resultIndex) { selectResult(rows[resultIndex]) }
    }
    func control(_ control: NSControl, textView: NSTextView, doCommandBy commandSelector: Selector) -> Bool {
        guard control === search else { return false }
        if commandSelector == #selector(NSResponder.cancelOperation(_:)) {
            changePane()
            window.makeFirstResponder(editor)
            return true
        }
        guard !rows.isEmpty && !search.stringValue.isEmpty else { return false }
        if commandSelector == #selector(NSResponder.moveDown(_:))
            || commandSelector == #selector(NSResponder.moveUp(_:))
        {
            resultIndex =
                (resultIndex + rows.count + (commandSelector == #selector(NSResponder.moveDown(_:)) ? 1 : -1))
                % rows.count
            list.reloadData()
            list.scrollRowToVisible(resultIndex)
            return true
        }
        if commandSelector == #selector(NSResponder.insertNewline(_:)), rows.indices.contains(resultIndex) {
            selectResult(rows[resultIndex])
            return true
        }
        return false
    }
    @objc func switcher() { picker.present(self) }
    @objc func findVault() {
        guard vault != nil else { return }
        picker.dismiss()
        if sidebarHidden { toggleSidebar() }
        resultIndex = 0
        search.stringValue = ""
        refresh()
        window.makeFirstResponder(search)
    }
}
