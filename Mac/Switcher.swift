import AppKit

/// Quick Open has its own field so opening or cancelling it leaves the sidebar alone.
final class Switcher: Panel, NSSearchFieldDelegate, NSTableViewDataSource, NSTableViewDelegate {
    weak var owner: Studio?
    let card = Panel()
    let field = NSSearchField()
    let results = NSTableView()
    let viewport = NSScrollView()
    let empty = label("No matching notes", 14)
    let hint = label("↑ ↓  Navigate       ↩  Open       ⌘ ↩  Open in new tab       Esc  Close", 12)
    var matches = [Note]()
    var index = 0

    func present(_ studio: Studio) {
        guard studio.vault != nil else { return }
        if owner == nil { setup(studio) }
        field.stringValue = ""
        studio.root.addSubview(self)
        frame = studio.root.bounds
        updateResults()
        studio.window.makeFirstResponder(field)
    }

    private func setup(_ studio: Studio) {
        owner = studio
        autoresizingMask = [.width, .height]
        fill = .black.withAlphaComponent(0.32)
        card.fill = .canvas
        card.wantsLayer = true
        card.layer?.cornerRadius = 13
        card.layer?.masksToBounds = true
        card.layer?.borderWidth = 1
        card.layer?.borderColor = NSColor.gray.withAlphaComponent(0.25).cgColor
        addSubview(card)
        [field, viewport, empty, hint].forEach(card.addSubview)
        field.delegate = self
        field.placeholderString = "Find a note…"
        field.focusRingType = .none
        field.controlSize = .large
        field.font = .systemFont(ofSize: 16)
        field.setAccessibilityLabel("Quick Open")
        hint.textColor = .secondaryLabelColor
        empty.textColor = .secondaryLabelColor
        empty.alignment = .center
        results.headerView = nil
        results.style = .plain
        results.selectionHighlightStyle = .none
        results.backgroundColor = .clear
        results.intercellSpacing = .zero
        results.columnAutoresizingStyle = .lastColumnOnlyAutoresizingStyle
        results.rowHeight = 38
        results.addTableColumn(NSTableColumn(identifier: NSUserInterfaceItemIdentifier("matches")))
        results.delegate = self
        results.dataSource = self
        results.target = self
        results.action = #selector(pickRow)
        viewport.hasVerticalScroller = true
        viewport.autohidesScrollers = true
        viewport.drawsBackground = false
        viewport.documentView = results
    }
    override func resizeSubviews(withOldSize oldSize: NSSize) {
        super.resizeSubviews(withOldSize: oldSize)
        if owner != nil { placeCard() }
    }
    private func placeCard() {
        let w = min(570, bounds.width - 48)
        let h = min(bounds.height - 70, 106 + 38 * CGFloat(min(7, max(2, matches.count))))
        let y = min(round(bounds.height * 0.19), (bounds.height - h) / 2)
        card.frame = NSRect(x: round((bounds.width - w) / 2), y: y, width: w, height: h)
        field.frame = NSRect(x: 16, y: 16, width: w - 32, height: 34)
        viewport.frame = NSRect(x: 10, y: 61, width: w - 20, height: h - 106)
        results.tableColumns.first?.width = viewport.contentSize.width
        empty.frame = NSRect(x: 20, y: viewport.frame.midY - 11, width: w - 40, height: 22)
        hint.frame = NSRect(x: 22, y: h - 32, width: w - 44, height: 19)
    }
    func updateResults() {
        matches = owner?.vault?.search(field.stringValue, quick: true) ?? []
        index = 0
        empty.isHidden = !matches.isEmpty
        placeCard()
        results.reloadData()
        if !matches.isEmpty { results.scrollRowToVisible(0) }
    }
    func dismiss() {
        guard superview != nil else { return }
        removeFromSuperview()
        matches.removeAll()
        results.reloadData()
        if let studio = owner {
            studio.window.makeFirstResponder(studio.graph.isHidden ? studio.editor : studio.graph)
        }
    }
    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        if event.type == .keyDown && (event.keyCode == 36 || event.keyCode == 76)
            && event.modifierFlags.contains(.command)
            && (field.currentEditor() as? NSTextView)?.hasMarkedText() != true
        {
            choose(index, newTab: true)
            return true
        }
        return super.performKeyEquivalent(with: event)
    }
    override func mouseDown(with event: NSEvent) {
        if !card.frame.contains(convert(event.locationInWindow, from: nil)) { dismiss() }
    }
    func controlTextDidChange(_ obj: Notification) { updateResults() }
    func control(_ control: NSControl, textView: NSTextView, doCommandBy command: Selector) -> Bool {
        switch command {
        case #selector(NSResponder.cancelOperation(_:)):
            dismiss()
        case #selector(NSResponder.moveDown(_:)), #selector(NSResponder.moveUp(_:)):
            guard !matches.isEmpty else { return true }
            let delta = command == #selector(NSResponder.moveDown(_:)) ? 1 : -1
            index = (index + matches.count + delta) % matches.count
            results.reloadData()
            results.scrollRowToVisible(index)
        case #selector(NSResponder.insertNewline(_:)):
            choose(index, newTab: NSApp.currentEvent?.modifierFlags.contains(.command) == true)
        default: return false
        }
        return true
    }
    func numberOfRows(in tableView: NSTableView) -> Int { matches.count }
    func tableView(_ tableView: NSTableView, viewFor tableColumn: NSTableColumn?, row: Int) -> NSView? {
        let note = matches[row]
        let box = TreeRow(frame: NSRect(x: 0, y: 0, width: tableView.bounds.width, height: 38))
        box.selected = row == index
        let image = NSImageView(frame: NSRect(x: 13, y: 11, width: 16, height: 16))
        image.image = NSImage(systemSymbolName: "doc.text", accessibilityDescription: nil)
        image.contentTintColor = box.selected ? .iron : .secondaryLabelColor
        let title = label(note.title, 14, box.selected ? .medium : .regular)
        let folder = label((note.path as NSString).deletingLastPathComponent, 12)
        folder.textColor = .secondaryLabelColor
        folder.alignment = .right
        folder.lineBreakMode = .byTruncatingHead
        let length = min(box.bounds.width * 0.39, folder.intrinsicContentSize.width + 5)
        title.frame = NSRect(x: 40, y: 9, width: max(1, box.bounds.width - 70 - length), height: 20)
        title.autoresizingMask = [.width]
        folder.frame = NSRect(x: box.bounds.width - 13 - length, y: 10, width: length, height: 18)
        folder.autoresizingMask = [.minXMargin]
        [image, title, folder].forEach(box.addSubview)
        box.toolTip = note.path
        return box
    }
    @objc func pickRow() {
        choose(results.clickedRow, newTab: NSApp.currentEvent?.modifierFlags.contains(.command) == true)
    }
    func choose(_ row: Int, newTab: Bool) {
        guard matches.indices.contains(row) else { return }
        let note = matches[row]
        dismiss()
        owner?.openNote(note.path, replaceTab: !newTab)
    }
}
