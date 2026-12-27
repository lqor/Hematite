import AppKit

extension NSColor {
    static func surface(_ day: CGFloat, _ night: CGFloat) -> NSColor {
        NSColor(name: nil) { appearance in
            NSColor(white: appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua ? night : day, alpha: 1)
        }
    }
    static let canvas = surface(1, 0.118)
    static let shelf = surface(0.963, 0.15)
    static let ribbon = surface(0.934, 0.132)
    static let hairline = surface(0.89, 0.205)
    static let selectedNote = surface(0.89, 0.223)
}

/// An icon with a generous hit target, a quiet resting state and named accessibility action.
final class Tool: NSButton {
    var chosen = false { didSet { needsDisplay = true } }
    var hover = false { didSet { needsDisplay = true } }

    var glyphSize: CGFloat = 15
    var area: NSTrackingArea?
    override var isFlipped: Bool { true }
    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let area { removeTrackingArea(area) }
        let t = NSTrackingArea(
            rect: .zero, options: [.activeInKeyWindow, .mouseEnteredAndExited, .inVisibleRect], owner: self)
        addTrackingArea(t)
        area = t
    }
    override func mouseEntered(with event: NSEvent) { hover = true }
    override func mouseExited(with event: NSEvent) { hover = false }
    override func draw(_ dirtyRect: NSRect) {
        if hover || isHighlighted || chosen {
            let color: NSColor = chosen ? .mineral : .labelColor
            color.withAlphaComponent(chosen ? 0.13 : (isHighlighted ? 0.13 : 0.065)).setFill()
            NSBezierPath(roundedRect: bounds.insetBy(dx: 1, dy: 1), xRadius: 6, yRadius: 6).fill()
        }
        let tint: NSColor = chosen ? .iron : (hover ? .labelColor : .surface(0.37, 0.7))
        let config = NSImage.SymbolConfiguration(pointSize: glyphSize, weight: .regular).applying(
            .init(paletteColors: [tint]))
        guard let symbol = image?.withSymbolConfiguration(config) else { return }
        let size = symbol.size
        symbol.draw(
            in: NSRect(
                x: round(bounds.midX - size.width / 2), y: round(bounds.midY - size.height / 2), width: size.width,
                height: size.height), from: .zero, operation: .sourceOver, fraction: isEnabled ? 1 : 0.35,
            respectFlipped: true, hints: nil)
    }
}

final class TreeRow: Panel {
    var depth = 0
    var selected = false
    var tracking: NSTrackingArea?
    var hover = false { didSet { needsDisplay = true } }
    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let tracking { removeTrackingArea(tracking) }
        let area = NSTrackingArea(
            rect: .zero, options: [.activeInKeyWindow, .mouseEnteredAndExited, .inVisibleRect], owner: self)
        addTrackingArea(area)
        tracking = area
    }
    override func mouseEntered(with event: NSEvent) { hover = true }
    override func mouseExited(with event: NSEvent) { hover = false }
    override func draw(_ dirtyRect: NSRect) {
        for level in 0..<depth {
            NSColor.hairline.setFill()
            NSRect(x: 14 + CGFloat(level) * 15, y: 0, width: 1, height: bounds.height).fill()
        }
        if selected || hover {
            (selected ? NSColor.selectedNote : .labelColor.withAlphaComponent(0.05)).setFill()
            NSBezierPath(roundedRect: bounds.insetBy(dx: 1, dy: 0.5), xRadius: 5, yRadius: 5).fill()
        }
    }
}

final class Divider: NSView {
    weak var owner: Studio?
    override func resetCursorRects() { addCursorRect(bounds, cursor: .resizeLeftRight) }
    override func draw(_ r: NSRect) {
        NSColor.hairline.setFill()
        NSRect(x: 3, y: 0, width: 1, height: bounds.height).fill()
    }
    override func mouseDragged(with event: NSEvent) {
        guard let owner else { return }
        owner.sideWidth = min(420, max(210, event.locationInWindow.x - 42))
        owner.layout()
    }
    override func mouseUp(with event: NSEvent) {
        guard let owner else { return }
        owner.editor.render(all: true)
        if !owner.demo { UserDefaults.standard.set(owner.sideWidth, forKey: "sideWidth") }
    }
}

final class TabFace: Panel {
    let name = NSButton()
    var closeButton: Tool!
    var chosen = false { didSet { if chosen != oldValue { needsDisplay = true } } }
    override func draw(_ r: NSRect) {
        if chosen {
            NSColor.canvas.setFill()
            NSBezierPath(
                roundedRect: NSRect(x: 0, y: 0, width: bounds.width, height: bounds.height + 10), xRadius: 9,
                yRadius: 9
            ).fill()
        } else {
            NSColor.hairline.setFill()
            NSRect(x: bounds.width - 1, y: 6, width: 1, height: bounds.height - 12).fill()
        }
    }
}

extension Studio {
    @discardableResult
    func tool(
        _ parent: NSView, _ icon: String, _ tip: String, _ action: Selector, _ x: CGFloat, _ y: CGFloat,
        _ dimension: CGFloat = 30
    ) -> Tool {
        let b = Tool(frame: NSRect(x: x, y: y, width: dimension, height: dimension))
        b.title = ""
        b.image = NSImage(systemSymbolName: icon, accessibilityDescription: tip)
        b.target = self
        b.action = action
        b.toolTip = tip
        b.isBordered = false
        b.setAccessibilityLabel(tip)
        parent.addSubview(b)
        return b
    }
    func setupWorkspace() {
        root.fill = .canvas
        sidebar.fill = .shelf
        rail.fill = .ribbon
        header.fill = .canvas
        tabBar.fill = .shelf
        tabCanvas.fill = .shelf
        divider.owner = self
        [rail, sidebar, header, tabBar, scroll, graph, blank, status, count, divider, welcome].forEach(
            root.addSubview)
        [vaultTitle, heading, sidebarCount, search, listScroll, listHint].forEach(sidebar.addSubview)
        listHint.textColor = .secondaryLabelColor
        listHint.isHidden = true
        listHint.maximumNumberOfLines = 2
        listHint.lineBreakMode = .byWordWrapping
        let icons = ["folder", "clock", "link", "list.bullet.indent", "number"]
        let titles = ["Files", "Recent notes", "Backlinks and outgoing links", "Outline", "Tags"]
        for i in icons.indices {
            let b = tool(rail, icons[i], titles[i], #selector(choosePane(_:)), 5, CGFloat(9 + 38 * i), 32)
            b.tag = i
            paneButtons.append(b)
        }
        tool(rail, "calendar", "Daily note  ⇧⌘D", #selector(today), 5, 215, 32)
        tool(rail, "point.3.connected.trianglepath.dotted", "Vault graph  ⌘G", #selector(globalGraph), 5, 253, 32)
        chooseVaultButton = tool(rail, "folder.badge.plus", "Choose vault  ⇧⌘O", #selector(choose), 5, 0, 32)
        paneIndex = 0
        newButton = tool(sidebar, "square.and.pencil", "New note  ⌘N", #selector(newNote), 0, 6)
        foldButton = tool(
            sidebar, "arrow.up.left.and.arrow.down.right", "Collapse or expand folders", #selector(foldAll), 0, 83,
            24)
        foldButton.glyphSize = 12
        vaultTitle.font = .systemFont(ofSize: 14, weight: .semibold)
        search.placeholderString = "Search vault"
        search.delegate = self
        search.target = self
        search.action = #selector(searchReturn)
        search.sendsSearchStringImmediately = true
        search.focusRingType = .none
        search.font = .systemFont(ofSize: 13)
        heading.textColor = .secondaryLabelColor
        sidebarCount.textColor = .secondaryLabelColor
        list.headerView = nil
        list.backgroundColor = .clear
        list.style = .plain
        list.intercellSpacing = .zero
        list.selectionHighlightStyle = .none
        list.columnAutoresizingStyle = .lastColumnOnlyAutoresizingStyle
        let col = NSTableColumn(identifier: NSUserInterfaceItemIdentifier("notes"))
        col.minWidth = 80
        list.addTableColumn(col)
        list.delegate = self
        list.dataSource = self
        list.target = self
        list.action = #selector(clickedRow)
        listScroll.drawsBackground = false
        listScroll.hasVerticalScroller = true
        listScroll.autohidesScrollers = true
        listScroll.documentView = list
        tabsScroll.drawsBackground = false
        tabsScroll.documentView = tabCanvas
        tabsScroll.hasHorizontalScroller = true
        tabsScroll.autohidesScrollers = true
        tabsScroll.scrollerStyle = .overlay
        tabBar.addSubview(tabsScroll)
        tool(tabBar, "sidebar.left", "Toggle sidebar  ⌘0", #selector(toggleSidebar), 7, 6)
        tool(tabBar, "plus", "New note  ⌘N", #selector(newNote), 0, 6).identifier = NSUserInterfaceItemIdentifier(
            "plus")
        header.addSubview(breadcrumb)
        breadcrumb.alignment = .center
        breadcrumb.textColor = .secondaryLabelColor
        breadcrumb.font = .systemFont(ofSize: 12, weight: .medium)
        breadcrumb.lineBreakMode = .byTruncatingMiddle
        backButton = tool(header, "chevron.left", "Go back  ⌘[", #selector(goBack), 10, 4, 26)
        nextButton = tool(header, "chevron.right", "Go forward  ⌘]", #selector(goForward), 38, 4, 26)
        backButton.glyphSize = 12
        nextButton.glyphSize = 12
        modeIndex = 0
        for (i, pair) in [
            ("pencil.line", "Live Preview  ⌘1"), ("chevron.left.forwardslash.chevron.right", "Source  ⌘2"),
            ("point.3.connected.trianglepath.dotted", "Graph  ⌘G"),
        ].enumerated() {
            let b = tool(header, pair.0, pair.1, #selector(pickMode(_:)), 0, 3, 28)
            b.glyphSize = 13
            b.tag = i
            modeButtons.append(b)
        }
        status.textColor = .secondaryLabelColor
        count.textColor = .secondaryLabelColor
        count.alignment = .right
        setupScroll()
        editor.owner = self
        editor.delegate = self
        editor.setup()
        graph.owner = self
        graph.isHidden = true
        graph.addControls(self)
        if !demo {
            let saved = UserDefaults.standard.double(forKey: "sideWidth")
            if saved >= 210 && saved <= 420 { sideWidth = saved }
        }
        updateTools()
    }
    func setupScroll() {
        scroll.hasVerticalScroller = true
        scroll.autohidesScrollers = true
        scroll.backgroundColor = .canvas
        scroll.documentView = editor
    }
    func updateTools() {
        blank.isHidden = vault == nil || !current.isEmpty || !graph.isHidden
        for b in paneButtons { b.chosen = paneIndex == b.tag && search.stringValue.isEmpty }
        for b in modeButtons { b.chosen = modeIndex == b.tag }
        backButton.isEnabled = !backStack.isEmpty || !graph.isHidden
        nextButton.isEnabled = !forwardStack.isEmpty
        foldButton.isHidden = paneIndex != 0 || !search.stringValue.isEmpty
    }
    @objc func pickMode(_ sender: Tool) {
        modeIndex = sender.tag
        changeMode()
    }
    @objc func choosePane(_ sender: Tool) {
        paneIndex = sender.tag
        changePane()
    }
    @objc func foldAll() {
        guard let vault else { return }
        let folders = Set(
            vault.notes.keys.compactMap { p -> String? in
                guard p.contains("/") else { return nil }
                return String(p.prefix(while: { $0 != "/" }))
            })
        collapsed = folders.isSubset(of: collapsed) ? [] : folders
        refresh()
    }
    func revealPath(_ path: String) {
        var folder = ""
        for part in path.split(separator: "/").dropLast() {
            folder += (folder.isEmpty ? "" : "/") + part
            collapsed.remove(folder)
        }
    }
    @objc func goBack() {
        if !graph.isHidden {
            returnToEditor()
            return
        }
        travel(back: true)
    }
    @objc func goForward() { travel(back: false) }
    func travel(back: Bool) {
        guard let v = vault, flush() else { return }
        let previous = current
        while let p = back ? backStack.last : forwardStack.last {
            if back { backStack.removeLast() } else { forwardStack.removeLast() }
            guard v.notes[p] != nil, p != current else { continue }
            openNote(p, record: false, replaceTab: true)
            if current == p && !previous.isEmpty {
                if back { forwardStack.append(previous) } else { backStack.append(previous) }
            }
            break
        }
        updateTools()
    }
    func returnToEditor() {
        modeIndex = editor.live ? 0 : 1
        changeMode()
    }
    func drawTabs() {
        guard backButton != nil else { return }
        let width: CGFloat = min(180, max(125, (tabsScroll.bounds.width - 2) / CGFloat(max(1, tabs.count))))
        tabCanvas.frame = NSRect(
            x: 0, y: 0, width: max(tabsScroll.bounds.width, width * CGFloat(tabs.count)), height: 36)
        while tabFaces.count > tabs.count { tabFaces.removeLast().removeFromSuperview() }
        for (i, path) in tabs.enumerated() {
            if i >= tabFaces.count {
                let face = TabFace()
                let b = face.name
                b.target = self
                b.action = #selector(tabClick(_:))
                b.tag = i
                b.isBordered = false
                b.alignment = .left
                b.cell?.lineBreakMode = .byTruncatingTail
                face.addSubview(b)
                face.closeButton = tool(face, "xmark", "Close tab", #selector(closeSpecific(_:)), width - 28, 6, 23)
                face.closeButton.tag = i
                face.closeButton.glyphSize = 10
                tabFaces.append(face)
                tabCanvas.addSubview(face)
            }
            let face = tabFaces[i]
            face.frame = NSRect(x: CGFloat(i) * width, y: 0, width: width, height: 36)
            let b = face.name
            b.frame = NSRect(x: 11, y: 3, width: width - 39, height: 29)
            face.closeButton.frame.origin.x = width - 28
            if face.chosen != (path == current) || b.toolTip != path {
                face.chosen = path == current
                b.toolTip = path
                let title = vault?.notes[path]?.title ?? path
                b.attributedTitle = NSAttributedString(
                    string: title,
                    attributes: [
                        .foregroundColor: face.chosen ? NSColor.labelColor : NSColor.secondaryLabelColor,
                        .font: NSFont.systemFont(ofSize: 13, weight: face.chosen ? .medium : .regular),
                    ])
                face.closeButton.toolTip = "Close " + title
                face.closeButton.setAccessibilityLabel("Close " + title)
            }
            if face.chosen { tabCanvas.scrollToVisible(face.frame) }
        }
        if let plus = tabBar.subviews.first(where: { $0.identifier?.rawValue == "plus" }) {
            plus.frame.origin.x = min(tabBar.bounds.width - 34, width * CGFloat(tabs.count) + 48)
        }
        updateTools()
    }
    @objc func closeSpecific(_ button: Tool) {
        guard tabs.indices.contains(button.tag) else { return }
        let path = tabs[button.tag]
        if path == current {
            closeTab()
            return
        }
        tabs.remove(at: button.tag)
        cached.removeValue(forKey: path)
        cacheOrder.removeAll { $0 == path }
        drawTabs()
    }
    @objc func tabNext() { cycle(1) }
    @objc func tabPrevious() { cycle(-1) }
    func cycle(_ step: Int) {
        guard tabs.count > 1, let i = tabs.firstIndex(of: current) else { return }
        openNote(tabs[(i + tabs.count + step) % tabs.count])
    }
}
