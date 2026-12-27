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
    let scroll = NSScrollView()
    let editor = Editor(frame: NSRect(x: 0, y: 0, width: 750, height: 600))
    let graph = Graph()
    let mode = NSSegmentedControl(
        labels: ["Live", "Source", "Graph"], trackingMode: .selectOne, target: nil, action: nil)
    let panes = NSSegmentedControl(
        images: ["folder", "clock", "link", "list.bullet.indent", "number"].map {
            NSImage(systemSymbolName: $0, accessibilityDescription: $0)!
        }, trackingMode: .selectOne, target: nil, action: nil)
    let welcome = Panel()
    var vault: Vault?
    var doc: Document?
    var current = ""
    var tabs = [String]()
    var cursors = [String: NSRange]()
    var rows = [Row]()
    var collapsed = Set<String>()
    var quick = false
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
    @discardableResult
    func button(_ parent: NSView, _ icon: String, _ tip: String, _ action: Selector, _ x: CGFloat, _ y: CGFloat)
        -> NSButton
    {
        let b = NSButton(
            image: NSImage(systemSymbolName: icon, accessibilityDescription: tip)!, target: self, action: action)
        b.isBordered = false
        b.bezelStyle = .toolbar
        b.contentTintColor = .secondaryLabelColor
        b.toolTip = tip
        b.frame = NSRect(x: x, y: y, width: 30, height: 30)
        parent.addSubview(b)
        return b
    }
    func applicationDidFinishLaunching(_ note: Notification) {
        #if TEST_UI
            demo = CommandLine.arguments.contains("--demo")
        #endif
        menu()
        window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 1180, height: 770),
            styleMask: [.titled, .resizable, .closable, .miniaturizable], backing: .buffered, defer: false)
        window.title = "Hematite"
        window.titlebarAppearsTransparent = true
        window.isReleasedWhenClosed = false
        window.minSize = NSSize(width: 840, height: 500)
        window.contentView = root
        sidebar.fill = NSColor(name: nil) {
            $0.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
                ? NSColor(white: 0.105, alpha: 1) : NSColor(white: 0.965, alpha: 1)
        }
        header.fill = .textBackgroundColor
        tabBar.fill = .textBackgroundColor
        [sidebar, header, tabBar, scroll, graph, welcome, status, count].forEach(root.addSubview)
        [vaultTitle, heading, sidebarCount, search, panes, listScroll].forEach(sidebar.addSubview)
        button(sidebar, "square.and.pencil", "New note  ⌘N", #selector(newNote), 221, 10).contentTintColor = .iron
        button(sidebar, "folder.badge.plus", "Choose vault  ⇧⌘O", #selector(choose), 8, 10)
        button(sidebar, "calendar", "Daily note  ⇧⌘D", #selector(today), 188, 10)
        vaultTitle.frame = NSRect(x: 44, y: 15, width: 143, height: 22)
        search.frame = NSRect(x: 14, y: 52, width: 232, height: 29)
        search.placeholderString = "Search vault   ⇧⌘F"
        search.delegate = self
        search.target = self
        search.action = #selector(searchReturn)
        search.sendsSearchStringImmediately = true
        panes.frame = NSRect(x: 12, y: 92, width: 236, height: 28)
        panes.segmentStyle = .texturedRounded
        panes.selectedSegment = 0
        panes.target = self
        panes.action = #selector(changePane)
        for (i, s) in ["Files", "Recent", "Backlinks & outgoing", "Outline", "Tags"].enumerated() {
            panes.setToolTip(s, forSegment: i)
            panes.setWidth(44, forSegment: i)
        }
        heading.textColor = .secondaryLabelColor
        heading.frame = NSRect(x: 18, y: 137, width: 220, height: 17)
        sidebarCount.textColor = .secondaryLabelColor
        list.headerView = nil
        list.backgroundColor = .clear
        list.style = .plain
        list.intercellSpacing = NSSize(width: 0, height: 2)
        list.selectionHighlightStyle = .none
        let col = NSTableColumn(identifier: NSUserInterfaceItemIdentifier("notes"))
        col.width = 242
        list.addTableColumn(col)
        list.delegate = self
        list.dataSource = self
        list.target = self
        list.action = #selector(clickedRow)
        listScroll.drawsBackground = false
        listScroll.hasVerticalScroller = true
        listScroll.documentView = list
        header.addSubview(breadcrumb)
        header.addSubview(mode)
        button(header, "sidebar.left", "Toggle sidebar", #selector(toggleSidebar), 12, 9)
        mode.selectedSegment = 0
        mode.target = self
        mode.action = #selector(changeMode)
        mode.segmentStyle = .rounded
        status.textColor = .secondaryLabelColor
        count.textColor = .secondaryLabelColor
        count.alignment = .right
        scroll.hasVerticalScroller = true
        scroll.autohidesScrollers = true
        scroll.documentView = editor
        editor.owner = self
        editor.delegate = self
        editor.setup()
        graph.owner = self
        graph.isHidden = true
        welcomeView()
        window.delegate = self
        window.center()
        layout()
        window.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
        #if TEST_UI
            if demo {
                DispatchQueue.main.async { self.runDemo() }
                return
            }
        #endif
        if let file = pendingFile {
            openFile(file)
        } else if let i = CommandLine.arguments.firstIndex(of: "--vault"), i + 1 < CommandLine.arguments.count {
            loadVault(URL(fileURLWithPath: CommandLine.arguments[i + 1], isDirectory: true))
        } else if let p = UserDefaults.standard.string(forKey: "folder"), FileManager.default.fileExists(atPath: p)
        {
            loadVault(URL(fileURLWithPath: p, isDirectory: true))
        }
    }

    func welcomeView() {
        let title = label("Hematite", 36, .bold)
        let intro = label("Open a folder of Markdown notes. Your files stay where they are.", 15)
        intro.textColor = .secondaryLabelColor
        let open = NSButton(title: "Choose a folder…", target: self, action: #selector(choose))
        open.bezelStyle = .rounded
        open.controlSize = .large
        let known = NSButton(title: "Open Obsidian vault", target: self, action: #selector(discover))
        known.bezelStyle = .rounded
        known.controlSize = .large
        known.isHidden = Vault.discover().isEmpty
        [title, intro, open, known].forEach(welcome.addSubview)
        title.frame = NSRect(x: 42, y: 95, width: 350, height: 55)
        intro.frame = NSRect(x: 44, y: 157, width: 540, height: 34)
        open.frame = NSRect(x: 39, y: 210, width: 168, height: 40)
        known.frame = NSRect(x: 211, y: 210, width: 198, height: 40)
    }

    func layout() {
        let w = root.bounds.width
        let h = root.bounds.height
        let left: CGFloat = sidebarHidden ? 0 : 260
        sidebar.isHidden = sidebarHidden
        sidebar.frame = NSRect(x: 0, y: 0, width: 260, height: h)
        listScroll.frame = NSRect(x: 7, y: 161, width: 246, height: max(0, h - 197))
        sidebarCount.frame = NSRect(x: 18, y: h - 26, width: 228, height: 20)
        header.frame = NSRect(x: left, y: 0, width: w - left, height: 48)
        breadcrumb.frame = NSRect(x: 52, y: 16, width: max(60, w - left - 285), height: 21)
        mode.frame = NSRect(x: w - left - 214, y: 10, width: 202, height: 29)
        tabBar.frame = NSRect(x: left, y: 48, width: w - left, height: 34)
        scroll.frame = NSRect(x: left, y: 82, width: w - left, height: h - 114)
        editor.setFrameSize(
            NSSize(width: scroll.contentSize.width, height: max(scroll.contentSize.height, editor.frame.height)))
        editor.minSize = scroll.contentSize
        graph.frame = scroll.frame
        welcome.frame = NSRect(x: left, y: 48, width: w - left, height: h - 80)
        status.frame = NSRect(x: left + 20, y: h - 24, width: max(80, w - left - 244), height: 18)
        count.frame = NSRect(x: w - 236, y: h - 24, width: 215, height: 18)
        drawTabs()
    }
    func windowDidResize(_ notification: Notification) { layout() }
    func windowDidEndLiveResize(_ notification: Notification) { editor.render(all: true) }
    @objc func toggleSidebar() {
        sidebarHidden.toggle()
        layout()
        editor.render(all: true)
    }
    func drawTabs() {
        tabBar.subviews.forEach { $0.removeFromSuperview() }
        guard !tabs.isEmpty else { return }
        let width = min(185, (tabBar.bounds.width - 32) / CGFloat(tabs.count))
        for (i, path) in tabs.enumerated() {
            let b = NSButton(
                title: vault?.notes[path]?.title ?? path, target: self, action: #selector(tabClick(_:)))
            b.frame = NSRect(x: 16 + CGFloat(i) * width, y: 0, width: width - 4, height: 28)
            b.bezelStyle = .accessoryBarAction
            b.isBordered = path == current
            b.contentTintColor = path == current ? .iron : .secondaryLabelColor
            b.font = .systemFont(ofSize: 13, weight: path == current ? .semibold : .regular)
            b.cell?.lineBreakMode = .byTruncatingTail
            b.toolTip = path
            b.tag = i
            tabBar.addSubview(b)
        }
    }
    @objc func tabClick(_ b: NSButton) { openNote(tabs[b.tag]) }
    @objc func closeTab() {
        guard flush(), let i = tabs.firstIndex(of: current) else { return }
        tabs.remove(at: i)
        if tabs.isEmpty { clearNote() } else { openNote(tabs[min(i, tabs.count - 1)]) }
        drawTabs()
    }
    func clearNote() {
        current = ""
        doc = nil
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
        if mode.selectedSegment == 2 {
            showGraph(local: false)
        } else {
            graph.isHidden = true
            scroll.isHidden = false
            editor.live = mode.selectedSegment == 0
            editor.render(all: true)
            window.makeFirstResponder(editor)
        }
    }
    func showGraph(local: Bool) {
        guard let vault else { return }
        indexEditor()
        mode.selectedSegment = 2
        graph.configure(vault, focus: current, local: local)
        scroll.isHidden = true
        graph.isHidden = false
        graph.needsDisplay = true
        window.makeFirstResponder(nil)
    }
    @objc func globalGraph() { showGraph(local: false) }
    @objc func localGraph() { showGraph(local: true) }
    @objc func changePane() {
        search.stringValue = ""
        quick = false
        refresh()
    }
    func refresh() {
        rows = []
        guard let v = vault else {
            list.reloadData()
            return
        }
        sidebarCount.stringValue =
            "\(v.notes.count) notes  ·  \(v.files.count-v.notes.count) other files"
            + (v.skipped > 0 || !v.errors.isEmpty ? "  ⚠︎ \(v.skipped+v.errors.count)" : "")
        let query = search.stringValue
        if !query.isEmpty || quick {
            rows = v.search(query, quick: quick).map {
                Row(title: $0.title, symbol: "doc.text", path: $0.path, detail: $0.path)
            }
            heading.stringValue = (quick ? "QUICK OPEN" : "RESULTS") + "   \(rows.count)"
        } else {
            heading.stringValue = ["FILES", "RECENT", "LINKS", "OUTLINE", "TAGS"][max(0, panes.selectedSegment)]
            switch panes.selectedSegment {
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
                let paths = v.notes.keys.sorted { a, b in
                    let x = a.split(separator: "/")
                    let y = b.split(separator: "/")
                    for i in 0..<min(x.count, y.count) {
                        if (i == x.count - 1) != (i == y.count - 1) { return i != x.count - 1 }
                        if x[i] != y[i] { return x[i].localizedStandardCompare(String(y[i])) == .orderedAscending }
                    }
                    return a < b
                }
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
        list.reloadData()
    }
    func numberOfRows(in tableView: NSTableView) -> Int { rows.count }
    func tableView(_ tableView: NSTableView, heightOfRow row: Int) -> CGFloat { rows[row].detail == nil ? 29 : 44 }
    func tableView(_ tableView: NSTableView, viewFor tableColumn: NSTableColumn?, row: Int) -> NSView? {
        let item = rows[row]
        let box = NSView(frame: NSRect(x: 0, y: 0, width: 242, height: item.detail == nil ? 29 : 44))
        let x = CGFloat(min(item.indent, 7) * 13 + 10)
        let active = !current.isEmpty && current == item.path
        let focused = (quick || !search.stringValue.isEmpty) && row == resultIndex
        if active || focused {
            box.wantsLayer = true
            box.layer?.cornerRadius = 7
            box.layer?.backgroundColor =
                (focused
                ? NSColor.controlAccentColor.withAlphaComponent(0.18) : NSColor.mineral.withAlphaComponent(0.13))
                .cgColor
        }
        let icon = NSImageView(frame: NSRect(x: x, y: box.bounds.height - 22, width: 15, height: 15))
        icon.image = NSImage(systemSymbolName: item.symbol, accessibilityDescription: nil)
        icon.contentTintColor = active ? .iron : .secondaryLabelColor
        box.addSubview(icon)
        let name = label(item.title, 13, active || item.symbol.hasPrefix("chevron") ? .semibold : .regular)
        name.frame = NSRect(x: x + 22, y: box.bounds.height - 24, width: 208 - x, height: 19)
        if active { name.textColor = .iron }
        box.addSubview(name)
        if let detail = item.detail {
            let sub = label(detail, 11)
            sub.textColor = .secondaryLabelColor
            sub.frame = NSRect(x: x + 22, y: 2, width: 208 - x, height: 16)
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
        let q = quick ? "" : search.stringValue
        if quick {
            quick = false
            search.stringValue = ""
        }
        openNote(row.path)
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
        if search.stringValue.isEmpty { quick = false }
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
        guard !rows.isEmpty && (quick || !search.stringValue.isEmpty) else { return false }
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
    @objc func findVault() { startSearch(false) }
    @objc func switcher() { startSearch(true) }
    func startSearch(_ fast: Bool) {
        if sidebarHidden { toggleSidebar() }
        resultIndex = 0
        quick = fast
        search.stringValue = ""
        refresh()
        window.makeFirstResponder(search)
    }
}
