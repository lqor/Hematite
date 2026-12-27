import AppKit
import ImageIO

extension NSColor {
    static let mineral = NSColor(calibratedRed: 0.87, green: 0.29, blue: 0.25, alpha: 1)
    static let iron = NSColor(name: nil) { appearance in
        appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
            ? NSColor(calibratedRed: 1, green: 0.51, blue: 0.44, alpha: 1)
            : NSColor(calibratedRed: 0.70, green: 0.18, blue: 0.14, alpha: 1)
    }
}

final class Editor: NSTextView {
    private let history = UndoManager()
    override var undoManager: UndoManager? { history }
    weak var owner: Studio?
    var choices = [Choice]()
    var choiceIndex = 0
    let overlay = Panel()
    var tokens = [Token]()
    var blocks = [NSRange]()
    var tasks = [(Int, Token)]()
    var lineStarts = [0]
    var live = true
    var lineNumbers = true
    var styling = false
    var active = NSRange(location: NSNotFound, length: 0)
    var fresh = false
    var projectingLine = false
    var lastSource = [UInt16]()
    let thumbnails = NSCache<NSString, NSImage>()
    struct Picture {
        let index: Int
        let image: NSImage
        let size: NSSize
    }
    var pictures = [Int: Picture]()
    var baseSize: CGFloat = 16
    var regular: NSFont { .systemFont(ofSize: baseSize) }
    var mono: NSFont { .monospacedSystemFont(ofSize: baseSize - 2, weight: .regular) }
    var baseStyle: NSParagraphStyle {
        let p = NSMutableParagraphStyle()
        p.lineSpacing = 5
        p.paragraphSpacing = 1
        p.defaultTabInterval = 30
        p.tabStops = []
        return p
    }
    var normal: [NSAttributedString.Key: Any] {
        [.font: live ? regular : mono, .foregroundColor: NSColor.textColor, .paragraphStyle: baseStyle]
    }

    func setup() {
        backgroundColor = .canvas
        isRichText = true
        importsGraphics = false
        allowsUndo = true
        isAutomaticQuoteSubstitutionEnabled = false
        isAutomaticDashSubstitutionEnabled = false
        isAutomaticTextReplacementEnabled = false
        isAutomaticSpellingCorrectionEnabled = false
        isContinuousSpellCheckingEnabled = false
        isAutomaticLinkDetectionEnabled = false
        isAutomaticDataDetectionEnabled = false
        usesFindBar = true
        isVerticallyResizable = true
        isHorizontallyResizable = false
        autoresizingMask = [.width]
        textContainer?.widthTracksTextView = true
        maxSize = NSSize(width: CGFloat.greatestFiniteMagnitude, height: CGFloat.greatestFiniteMagnitude)
        textContainerInset = NSSize(width: 54, height: 28)
        insertionPointColor = .mineral
        selectedTextAttributes = [.backgroundColor: NSColor.mineral.withAlphaComponent(0.23)]
        thumbnails.totalCostLimit = 64 * 1024 * 1024
        typingAttributes = normal
    }

    func load(_ doc: Document) {
        dismissSuggestions()
        styling = true
        undoManager?.disableUndoRegistration()
        lastSource = []
        active = NSRange(location: NSNotFound, length: 0)
        string = doc.text
        setSelectedRange(NSRange(location: 0, length: 0))
        undoManager?.enableUndoRegistration()
        undoManager?.removeAllActions()
        isEditable = !doc.mixed
        styling = false
        rescan()
        scrollToBeginningOfDocument(nil)
    }

    func rescan() {
        if hasMarkedText() { return }
        fresh = false
        projectingLine = false
        do {
            let units = Array(string.utf16)
            tokens = try Core.parse(units: units)
            rebuildDecorations()
            lineStarts.removeAll(keepingCapacity: true)
            lineStarts.append(0)
            for (i, c) in units.enumerated() where c == 10 { lineStarts.append(i + 1) }
            fresh = true
            var dirty = [UInt64](repeating: 0, count: 2)
            let cursor = selectedRange()
            let prior = lastSource
            lastSource = units
            if !prior.isEmpty, active.location != NSNotFound, cursor.length == 0,
                hem_damage(
                    prior, prior.count, units, units.count, UInt64(active.location), UInt64(cursor.location),
                    &dirty, 2) == 1,
                dirty[1] <= units.count, dirty[0] <= dirty[1]
            {
                let range = NSRange(location: Int(dirty[0]), length: Int(dirty[1] - dirty[0]))
                let shift = units.count - prior.count
                var retained = [Int: Picture]()
                for (i, pic) in pictures {
                    if i < range.location {
                        retained[i] = pic
                    } else if i >= NSMaxRange(range) - shift {
                        retained[i + shift] = Picture(index: i + shift, image: pic.image, size: pic.size)
                    }
                }
                pictures = retained
                render(all: false, damage: range)
            } else {
                render(all: true)
            }
        } catch { owner?.status.stringValue = error.localizedDescription }
    }

    func image(_ token: Token, _ ns: NSString) -> Picture? {
        guard let owner, let vault = owner.vault else { return nil }
        let raw = ns.substring(with: token.inner)
        let key = (owner.current + "\0" + raw) as NSString
        let image: NSImage
        if let cached = thumbnails.object(forKey: key) {
            image = cached
        } else {
            guard let p = vault.resolve(raw, from: owner.current, wiki: token.isWiki),
                ["png", "jpg", "jpeg", "webp", "gif", "heic"].contains((p as NSString).pathExtension.lowercased()),
                let url = try? vault.checked(p),
                let source = CGImageSourceCreateWithURL(url as CFURL, nil),
                let cg = CGImageSourceCreateThumbnailAtIndex(
                    source, 0,
                    [
                        kCGImageSourceCreateThumbnailFromImageAlways: true,
                        kCGImageSourceCreateThumbnailWithTransform: true,
                        kCGImageSourceThumbnailMaxPixelSize: 1400,
                    ] as CFDictionary)
            else { return nil }
            image = NSImage(cgImage: cg, size: NSSize(width: cg.width, height: cg.height))
            thumbnails.setObject(image, forKey: key, cost: cg.width * cg.height * 4)
        }
        let suffix = ns.substring(
            with: NSRange(
                location: NSMaxRange(token.inner), length: NSMaxRange(token.range) - NSMaxRange(token.inner)))
        let requested = Int(suffix.dropFirst().prefix(while: { $0.isNumber })) ?? 680
        let w = min(
            CGFloat(max(40, requested)), max(120, bounds.width - 2 * textContainerInset.width - 12),
            image.size.width)
        let scale = min(w / image.size.width, 500 / image.size.height)
        return Picture(
            index: token.range.location, image: image,
            size: NSSize(width: image.size.width * scale, height: image.size.height * scale))
    }

    func render(all: Bool, damage: NSRange? = nil) {
        guard fresh, !styling, !hasMarkedText(), let storage = textStorage else { return }
        let ns = string as NSString
        let selection = selectedRange()
        guard NSMaxRange(selection) <= ns.length else { return }
        let here = ns.lineRange(for: selection)
        if damage == nil && !all && (here == active || !live) { return }
        let ranges = damage.map { [$0] } ?? (all ? [NSRange(location: 0, length: ns.length)] : [active, here])
        active = here
        styling = true
        defer { styling = false }
        if all { pictures.removeAll() }
        storage.beginEditing()
        let plain = normal
        for r in ranges where r.location != NSNotFound && NSMaxRange(r) <= ns.length {
            storage.setAttributes(plain, range: r)
        }
        let codeBG = NSColor.labelColor.withAlphaComponent(0.065)
        let hidden: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: 0.1), .foregroundColor: NSColor.clear,
        ]
        let codeFont = mono
        let secondary = NSColor.secondaryLabelColor
        var bullet: NSRange?
        for t in tokens {
            let r = t.range
            if !all && !ranges.contains(where: { NSIntersectionRange($0, r).length > 0 }) { continue }
            guard NSMaxRange(r) <= ns.length else { continue }
            let conceal = live && NSIntersectionRange(here, r).length == 0
            func attr(_ key: NSAttributedString.Key, _ val: Any) { storage.addAttribute(key, value: val, range: r) }
            func hide(_ a: Int, _ b: Int) {
                guard conceal, b > a else { return }
                storage.addAttributes(hidden, range: NSRange(location: a, length: b - a))
            }
            func delimiters() {
                hide(r.location, t.inner.location)
                hide(NSMaxRange(t.inner), NSMaxRange(r))
            }
            switch t.kind {
            case .heading:
                let depth = ns.substring(with: r).prefix(while: { $0 == "#" }).count
                attr(
                    .font,
                    NSFont.systemFont(
                        ofSize: live ? baseSize + [14, 9, 6, 3, 2, 1][min(5, max(0, depth - 1))] : baseSize,
                        weight: .semibold))
                let p = baseStyle.mutableCopy() as! NSMutableParagraphStyle
                p.paragraphSpacingBefore = depth == 1 ? 2 : 6
                p.paragraphSpacing = 4
                attr(.paragraphStyle, p)
                delimiters()
            case .quote: attr(.foregroundColor, secondary)
            case .bullet:
                bullet = r
                attr(.foregroundColor, NSColor.secondaryLabelColor)
            case .task:
                if conceal {
                    let a = bullet.flatMap { NSMaxRange($0) == r.location ? $0.location : nil } ?? r.location
                    let prefix = NSRange(location: a, length: NSMaxRange(r) - a)
                    storage.addAttributes(
                        [
                            .foregroundColor: NSColor.clear,
                            .font: NSFont.monospacedSystemFont(ofSize: baseSize * 0.43, weight: .regular),
                        ], range: prefix)
                    if ns.character(at: t.inner.location) != 32 {
                        let end = NSMaxRange(ns.lineRange(for: r))
                        let rest = NSRange(location: NSMaxRange(r), length: end - NSMaxRange(r))
                        storage.addAttribute(.foregroundColor, value: secondary, range: rest)
                        storage.addAttribute(.strikethroughStyle, value: 1, range: rest)
                    }
                } else {
                    attr(.foregroundColor, NSColor.iron)
                    attr(.font, codeFont)
                }
            case .fence, .code, .table, .metadata:
                attr(.font, codeFont)
                if t.kind == .table || t.kind == .metadata { attr(.backgroundColor, codeBG) }
                if t.kind == .fence || t.kind == .metadata { attr(.foregroundColor, secondary) }
                if t.kind == .fence && conceal {
                    attr(.font, NSFont.monospacedSystemFont(ofSize: 11, weight: .medium))
                    hide(r.location, t.inner.location)
                }
                let p = NSMutableParagraphStyle()
                if live && (t.kind == .fence || t.kind == .code) {
                    p.firstLineHeadIndent = 14
                    p.headIndent = 14
                }
                p.lineSpacing = 3
                p.paragraphSpacing = 1
                attr(.paragraphStyle, p)
            case .inlineCode:
                attr(.font, codeFont)
                attr(.backgroundColor, codeBG)
                attr(.foregroundColor, NSColor.iron)
                delimiters()
            case .bold:
                let font = storage.attribute(.font, at: t.inner.location, effectiveRange: nil) as? NSFont ?? regular
                attr(.font, NSFont.boldSystemFont(ofSize: font.pointSize))
                delimiters()
            case .italic:
                attr(.obliqueness, 0.18)
                delimiters()
            case .mark:
                attr(.backgroundColor, NSColor.systemYellow.withAlphaComponent(0.35))
                delimiters()
            case .strike:
                attr(.strikethroughStyle, 1)
                delimiters()
            case .wiki, .link:
                attr(.foregroundColor, NSColor.iron)
                attr(.underlineStyle, NSUnderlineStyle.single.rawValue)
                if t.isWiki {
                    let alias = NSMaxRange(t.inner) + 1
                    hide(r.location, alias < NSMaxRange(r) - 2 ? alias : t.inner.location)
                    hide(NSMaxRange(r) - 2, NSMaxRange(r))
                } else if t.inner.location > r.location + 3 {
                    hide(r.location, r.location + 1)
                    hide(t.inner.location - 2, NSMaxRange(r))
                }
            case .embed, .image:
                pictures.removeValue(forKey: r.location)
                attr(.foregroundColor, secondary)
                attr(.font, codeFont)
                if conceal {
                    if let picture = image(t, ns) {
                        pictures[r.location] = picture
                        let p = baseStyle.mutableCopy() as! NSMutableParagraphStyle
                        p.paragraphSpacing = picture.size.height + 16
                        storage.addAttribute(.paragraphStyle, value: p, range: ns.lineRange(for: r))
                        hide(r.location, NSMaxRange(r))
                    } else {
                        attr(.underlineStyle, NSUnderlineStyle.patternDot.rawValue | 1)
                        attr(.foregroundColor, NSColor.systemOrange)
                    }
                }
            case .tag:
                attr(.foregroundColor, NSColor.iron)
                attr(.backgroundColor, NSColor.mineral.withAlphaComponent(0.09))
            case .keyword:
                attr(
                    .foregroundColor,
                    NSColor(name: nil) {
                        $0.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
                            ? .init(red: 0.80, green: 0.65, blue: 0.99, alpha: 1)
                            : .init(red: 0.45, green: 0.22, blue: 0.68, alpha: 1)
                    })
            case .literal:
                attr(
                    .foregroundColor,
                    NSColor(name: nil) {
                        $0.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
                            ? .init(red: 0.63, green: 0.79, blue: 0.56, alpha: 1)
                            : .init(red: 0.15, green: 0.44, blue: 0.28, alpha: 1)
                    })
            case .comment: attr(.foregroundColor, secondary)
            }
        }
        storage.endEditing()
        typingAttributes = plain
        needsDisplay = true
    }

    override func draw(_ dirtyRect: NSRect) {
        NSGraphicsContext.saveGraphicsState()
        super.draw(dirtyRect)
        NSGraphicsContext.restoreGraphicsState()
        guard fresh || projectingLine, let lm = layoutManager, let tc = textContainer, lm.numberOfGlyphs > 0 else {
            return
        }
        let origin = textContainerOrigin
        let rect = dirtyRect.offsetBy(dx: -origin.x, dy: -origin.y).insetBy(dx: 0, dy: -520)
        let glyphs = lm.glyphRange(forBoundingRect: rect, in: tc)
        let chars = lm.characterRange(forGlyphRange: glyphs, actualGlyphRange: nil)
        drawTasks(chars)
        if lineNumbers {
            let style: [NSAttributedString.Key: Any] = [
                .font: NSFont.monospacedDigitSystemFont(ofSize: 11, weight: .regular),
                .foregroundColor: NSColor.surface(0.57, 0.46),
            ]
            for (i, original) in lineStarts.enumerated() {
                let start = displayIndex(original)
                if start < chars.location { continue }
                if start >= NSMaxRange(chars) { break }
                let glyph = lm.glyphIndexForCharacter(at: start)
                let line = lm.lineFragmentUsedRect(forGlyphAt: glyph, effectiveRange: nil)
                let label = String(i + 1) as NSString
                label.draw(
                    at: NSPoint(
                        x: origin.x - 16 - label.size(withAttributes: style).width, y: origin.y + line.midY - 7),
                    withAttributes: style)
            }
        }
        for pic in pictures.values {
            let index = displayIndex(pic.index)
            guard NSLocationInRange(index, chars) else { continue }
            let g = lm.glyphIndexForCharacter(at: index)
            let line = lm.lineFragmentUsedRect(forGlyphAt: g, effectiveRange: nil)
            let frame = NSRect(origin: NSPoint(x: origin.x + 5, y: origin.y + line.maxY + 5), size: pic.size)
            pic.image.draw(
                in: frame, from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: true, hints: nil)
        }
    }

    override func shouldChangeText(in affectedCharRange: NSRange, replacementString: String?) -> Bool {
        let ok = super.shouldChangeText(in: affectedCharRange, replacementString: replacementString)
        if ok, let replacementString {
            // While parsing is deferred, preserve line numbers and previews outside
            // the active paragraph for ordinary single-line typing and deletion.
            if let storage = textStorage, fresh || projectingLine, live || lineNumbers,
                storage.length >= 32000, active.location != NSNotFound, active.length > 0,
                affectedCharRange.location >= active.location,
                NSMaxRange(affectedCharRange)
                    <= min(storage.length, NSMaxRange(active) + storage.length - lastSource.count),
                replacementString.rangeOfCharacter(from: .newlines) == nil,
                (storage.string as NSString).rangeOfCharacter(
                    from: .newlines, options: [], range: affectedCharRange
                ).location == NSNotFound
            {
                projectingLine = true
            } else {
                projectingLine = false
            }
            fresh = false
        }
        return ok
    }
    func replace(_ range: NSRange, _ replacement: String) {
        guard isEditable, shouldChangeText(in: range, replacementString: replacement) else { return }
        fresh = false
        textStorage?.replaceCharacters(in: range, with: replacement)
        setSelectedRange(NSRange(location: range.location + replacement.utf16.count, length: 0))
        didChangeText()
    }

    func wrap(_ delimiter: String) {
        guard isEditable else { return }
        let r = selectedRange()
        let ns = string as NSString
        let n = delimiter.utf16.count
        if r.location >= n && NSMaxRange(r) + n <= ns.length
            && ns.substring(with: NSRange(location: r.location - n, length: n)) == delimiter
            && ns.substring(with: NSRange(location: NSMaxRange(r), length: n)) == delimiter
        {
            replace(NSRange(location: r.location - n, length: r.length + 2 * n), ns.substring(with: r))
            setSelectedRange(NSRange(location: r.location - n, length: r.length))
        } else {
            replace(r, delimiter + ns.substring(with: r) + delimiter)
            setSelectedRange(NSRange(location: r.location + n, length: r.length))
        }
    }

    override func insertNewline(_ sender: Any?) {
        let ns = string as NSString
        let r = selectedRange()
        let line = ns.lineRange(for: r)
        let before = NSRange(location: line.location, length: r.location - line.location)
        if !fresh { rescan() }
        guard r.length == 0,
            !tokens.contains(where: { $0.kind == .code && NSIntersectionRange($0.range, line).length > 0 }),
            let prefix = Core.continuation(ns.substring(with: before))
        else {
            super.insertNewline(sender)
            return
        }
        if prefix.isEmpty && (r.location == ns.length || ns.character(at: r.location) == 10) {
            replace(before, "")
        } else {
            replace(r, "\n" + prefix)
        }
    }

    override func insertTab(_ sender: Any?) {
        guard isEditable else { return }
        let ns = string as NSString
        let r = selectedRange()
        let lines = ns.lineRange(for: r)
        if r.length > 0
            || tokens.contains(where: { $0.kind == .bullet && NSIntersectionRange($0.range, lines).length > 0 })
        {
            indent(lines, remove: false)
        } else {
            replace(r, "    ")
        }
    }
    override func insertBacktab(_ sender: Any?) {
        if isEditable { indent((string as NSString).lineRange(for: selectedRange()), remove: true) }
    }
    func indent(_ lines: NSRange, remove: Bool) {
        let selection = selectedRange()
        let raw = (string as NSString).substring(with: lines)
        var parts = raw.components(separatedBy: "\n")
        for i in parts.indices {
            if i == parts.count - 1 && parts[i].isEmpty && raw.hasSuffix("\n") { break }
            if remove {
                if parts[i].hasPrefix("\t") {
                    parts[i].removeFirst()
                } else {
                    parts[i] = String(parts[i].dropFirst(parts[i].prefix(4).prefix(while: { $0 == " " }).count))
                }
            } else {
                parts[i] = "    " + parts[i]
            }
        }
        let replacement = parts.joined(separator: "\n")
        replace(lines, replacement)
        if selection.length == 0 {
            setSelectedRange(
                NSRange(
                    location: max(lines.location, selection.location + replacement.utf16.count - lines.length),
                    length: 0))
        } else {
            setSelectedRange(NSRange(location: lines.location, length: replacement.utf16.count))
        }
    }
    override func paste(_ sender: Any?) {
        let pb = NSPasteboard.general
        if let text = pb.string(forType: .string) {
            replace(
                selectedRange(),
                text.replacingOccurrences(of: "\r\n", with: "\n").replacingOccurrences(of: "\r", with: "\n"))
        } else if let image = NSImage(pasteboard: pb) {
            owner?.pasteImage(image)
        }
    }
    override func mouseDown(with event: NSEvent) {
        dismissSuggestions()
        let point = convert(event.locationInWindow, from: nil)
        let index = characterIndexForInsertion(at: point)
        if fresh && clickTask(at: point, index: index) { return }
        if fresh,
            let t = tokens.first(where: {
                ($0.isLink || $0.kind == .task || $0.kind == .tag) && NSLocationInRange(index, $0.range)
            })
        {
            if t.kind == .task && live && NSIntersectionRange(active, t.range).length > 0 {
                replace(t.inner, (string as NSString).substring(with: t.inner) == " " ? "x" : " ")
                return
            }
            if event.modifierFlags.contains(.command)
                || (live && NSIntersectionRange(active, t.range).length == 0 && t.kind == .wiki)
            {
                owner?.follow(t, newTab: event.modifierFlags.contains(.command))
                return
            }
        }
        super.mouseDown(with: event)
    }
}
