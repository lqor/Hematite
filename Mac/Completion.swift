import AppKit

extension Editor {
    struct Choice {
        let title: String
        let insertion: String
        let range: NSRange
        var retreat = 0
    }

    func suggest() {
        dismissSuggestions()
        guard let owner, let vault = owner.vault, !hasMarkedText(), isEditable, selectedRange().length == 0,
            let host = owner.window.contentView, let window, window.firstResponder === self
        else { return }
        let cursor = selectedRange().location
        let ns = string as NSString
        let line = ns.lineRange(for: selectedRange())
        let prefix = ns.substring(with: NSRange(location: line.location, length: cursor - line.location))
        if prefix.utf16.count > 500 { return }
        let units = Array(prefix.utf16)
        let start = Int(hem_completion(units, units.count))
        if start > 0 {
            let query = String(decoding: units.dropFirst(start), as: UTF16.self)
            let after = NSMaxRange(line) - cursor
            let closed = after >= 2 && ns.substring(with: NSRange(location: cursor, length: 2)) == "]]"
            let r = NSRange(location: line.location + start, length: units.count - start + (closed ? 2 : 0))
            for note in vault.search(query, quick: true).prefix(7) {
                let name =
                    vault.resolve(note.title, from: owner.current, wiki: true) == note.path
                    ? note.title : String(note.path.dropLast(3))
                choices.append(Choice(title: note.path, insertion: name + "]]", range: r))
            }
        } else if prefix.hasPrefix("/") && !prefix.contains(" ") {
            let blocks = [
                "Heading", "Subheading", "Task", "Bullet list", "Numbered list", "Quote", "Code block", "Table",
                "Note callout", "Front matter",
            ]
            let q = String(prefix.dropFirst())
            for (i, title) in blocks.enumerated() where q.isEmpty || title.localizedCaseInsensitiveContains(q) {
                var out = [UInt8](repeating: 0, count: 256)
                let size = Int(hem_block(UInt64(i + 1), &out, 256))
                if size > 0 {
                    choices.append(
                        Choice(
                            title: title, insertion: String(decoding: out.prefix(size), as: UTF8.self),
                            range: NSRange(location: line.location, length: units.count), retreat: i == 6 ? 4 : 0))
                }
            }
        }
        guard !choices.isEmpty else { return }
        let caret = firstRect(forCharacterRange: selectedRange(), actualRange: nil)
        let local = host.convert(window.convertFromScreen(caret), from: nil)
        let height = CGFloat(choices.count * 26 + 12)
        let y = local.maxY + height + 8 > host.bounds.height ? local.minY - height - 4 : local.maxY + 4
        overlay.frame = NSRect(
            x: max(0, min(local.minX, host.bounds.width - 336)), y: max(0, y), width: 324, height: height)
        overlay.wantsLayer = true
        overlay.layer?.backgroundColor = NSColor.controlBackgroundColor.cgColor
        overlay.layer?.borderWidth = 1
        overlay.layer?.borderColor = NSColor.separatorColor.cgColor
        overlay.layer?.cornerRadius = 9
        host.addSubview(overlay)
        for (i, c) in choices.enumerated() {
            let button = NSButton(title: "  " + c.title, target: self, action: #selector(pick(_:)))
            button.isBordered = false
            button.alignment = .left
            button.cell?.lineBreakMode = .byTruncatingMiddle
            button.tag = i
            button.frame = NSRect(x: 6, y: 6 + 26 * i, width: 312, height: 26)
            overlay.addSubview(button)
        }
        highlight()
    }
    func highlight() {
        for (i, b) in overlay.subviews.enumerated() {
            b.wantsLayer = true
            b.layer?.cornerRadius = 5
            b.layer?.backgroundColor =
                (i == choiceIndex ? NSColor.mineral.withAlphaComponent(0.18) : .clear).cgColor
        }
    }
    func dismissSuggestions() {
        choices = []
        choiceIndex = 0
        overlay.subviews.forEach { $0.removeFromSuperview() }
        overlay.removeFromSuperview()
    }
    @objc func pick(_ sender: NSButton) { accept(sender.tag) }
    func accept(_ index: Int) {
        guard choices.indices.contains(index) else { return }
        let item = choices[index]
        dismissSuggestions()
        guard NSMaxRange(item.range) <= string.utf16.count else { return }
        replace(item.range, item.insertion)
        if item.retreat > 0 {
            setSelectedRange(NSRange(location: NSMaxRange(selectedRange()) - item.retreat, length: 0))
        }
    }
    override func keyDown(with event: NSEvent) {
        if !choices.isEmpty {
            switch event.keyCode {
            case 53:
                dismissSuggestions()
                return
            case 36, 48:
                accept(choiceIndex)
                return
            case 125, 126:
                choiceIndex = (choiceIndex + choices.count + (event.keyCode == 125 ? 1 : -1)) % choices.count
                highlight()
                return
            default: dismissSuggestions()
            }
        }
        super.keyDown(with: event)
    }
    override func resignFirstResponder() -> Bool {
        dismissSuggestions()
        return super.resignFirstResponder()
    }
}

extension Studio {
    @objc func formatTable() {
        guard !current.isEmpty, editor.isEditable else { return }
        if !editor.fresh { editor.rescan() }
        let ns = editor.string as NSString
        let here = ns.lineRange(for: editor.selectedRange())
        let lines = editor.tokens.filter { $0.kind == .table }.map { ns.lineRange(for: $0.range) }
        guard let i = lines.firstIndex(where: { NSIntersectionRange(here, $0).length > 0 }) else {
            status.stringValue = "Place the cursor inside a pipe table"
            return
        }
        var a = i
        var b = i
        while a > 0 && NSMaxRange(lines[a - 1]) == lines[a].location { a -= 1 }
        while b + 1 < lines.count && NSMaxRange(lines[b]) == lines[b + 1].location { b += 1 }
        let range = NSUnionRange(lines[a], lines[b])
        let source = Array(ns.substring(with: range).utf16)
        let cap = min(source.count * 8 + 128, 4_000_000)
        var buffer = [UInt16](repeating: 0, count: cap)
        let n = Int(hem_table(source, source.count, &buffer, cap))
        guard n > 0 else {
            status.stringValue = "Use equal columns, enclosing pipes and a separator row"
            return
        }
        editor.replace(range, String(decoding: buffer.prefix(n), as: UTF16.self))
    }
}
