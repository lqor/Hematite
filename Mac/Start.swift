import AppKit

/// The first launch and the last closed tab share keyboard-friendly actions.
final class StartPage: Panel {
    let group = Panel(frame: NSRect(x: 0, y: 0, width: 430, height: 300))

    func prepare(_ studio: Studio, initial: Bool) {
        fill = .canvas
        group.fill = .canvas
        addSubview(group)
        let icon = NSImageView(frame: NSRect(x: 174, y: 0, width: 82, height: 82))
        icon.imageScaling = .scaleProportionallyUpOrDown
        if initial {
            #if TEST_UI
                icon.image = NSImage(contentsOfFile: "docs/assets/hematite.svg")
            #else
                icon.image = NSApp.applicationIconImage
            #endif
        } else {
            icon.image = NSImage(systemSymbolName: "doc.text", accessibilityDescription: nil)?
                .withSymbolConfiguration(.init(pointSize: 35, weight: .light))
            icon.contentTintColor = .tertiaryLabelColor
            icon.imageScaling = .scaleNone
        }
        let title = label(initial ? "Hematite" : "Open a note", initial ? 32 : 23, .semibold)
        title.alignment = .center
        title.frame = NSRect(x: 0, y: 89, width: 430, height: 40)
        let subtitle = label(
            initial
                ? "Work directly in a folder of Markdown files." : "Choose a note in the sidebar or start here.", 14
        )
        subtitle.alignment = .center
        subtitle.frame = NSRect(x: 0, y: 136, width: 430, height: 22)
        subtitle.textColor = .secondaryLabelColor
        [icon, title, subtitle].forEach(group.addSubview)
        var row: CGFloat = 184
        func item(_ name: String, _ symbol: String, _ keys: String, _ selector: Selector) {
            let b = StartAction(frame: NSRect(x: 41, y: row, width: 348, height: 42))
            b.target = studio
            b.action = selector
            b.title = name
            b.setAccessibilityLabel(name)
            b.image = NSImage(systemSymbolName: symbol, accessibilityDescription: nil)
            b.shortcut = keys
            b.isBordered = false
            group.addSubview(b)
            row += 46
        }
        if initial {
            if studio.demo || !Vault.discover().isEmpty {
                item("Open Obsidian vault", "square.stack.3d.up", "", #selector(Studio.discover))
            }
            item("Choose a folder…", "folder", "⇧⌘O", #selector(Studio.choose))
        } else {
            item("Quick Open", "magnifyingglass", "⌘O", #selector(Studio.switcher))
            item("New note", "square.and.pencil", "⌘N", #selector(Studio.newNote))
            item("Daily note", "calendar", "⇧⌘D", #selector(Studio.today))
        }
        group.frame.size.height = row
        centerGroup()
    }
    private func centerGroup() {
        group.frame.origin = NSPoint(
            x: round(bounds.midX - group.frame.width / 2),
            y: max(4, round((bounds.height - group.frame.height) * 0.43)))
    }
    override func resizeSubviews(withOldSize oldSize: NSSize) {
        super.resizeSubviews(withOldSize: oldSize)
        centerGroup()
    }
}

final class StartAction: NSButton {
    var shortcut = ""
    var tracking: NSTrackingArea?
    var hover = false { didSet { needsDisplay = true } }
    override var isFlipped: Bool { true }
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
        let color: NSColor = (hover || isHighlighted) ? .iron : .labelColor
        (hover || isHighlighted ? NSColor.mineral.withAlphaComponent(0.1) : .shelf).setFill()
        NSBezierPath(roundedRect: bounds, xRadius: 9, yRadius: 9).fill()
        let symbol = image?.withSymbolConfiguration(
            NSImage.SymbolConfiguration(pointSize: 16, weight: .regular).applying(.init(paletteColors: [.iron])))
        if let symbol {
            let size = symbol.size
            symbol.draw(
                in: NSRect(
                    x: round(26 - size.width / 2), y: round(bounds.midY - size.height / 2), width: size.width,
                    height: size.height), from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: true,
                hints: nil)
        }
        let text: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: 14, weight: .medium), .foregroundColor: color,
        ]
        (title as NSString).draw(at: NSPoint(x: 46, y: 12), withAttributes: text)
        let keys: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: 13), .foregroundColor: NSColor.secondaryLabelColor,
        ]
        (shortcut as NSString).draw(
            at: NSPoint(x: bounds.width - 16 - (shortcut as NSString).size(withAttributes: keys).width, y: 13),
            withAttributes: keys)
    }
}
