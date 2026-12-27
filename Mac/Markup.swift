import AppKit

extension Editor {
    /// Source tokens remain untouched until the next Blood parse. Offsets after
    /// the paragraph being edited move together by the UTF-16 length delta.
    func displayIndex(_ original: Int) -> Int {
        guard projectingLine, !fresh, original >= NSMaxRange(active), let storage = textStorage else {
            return original
        }
        return original + storage.length - lastSource.count
    }
    // All decorations are anchored to UTF-16 offsets in the original document.
    // Text storage always contains the Markdown, including delimiters.
    func rebuildDecorations() {
        blocks.removeAll(keepingCapacity: true)
        tasks.removeAll(keepingCapacity: true)
        var start: Int?
        var bullet: NSRange?
        for t in tokens {
            switch t.kind {
            case .fence:
                if let a = start {
                    blocks.append(NSRange(location: a, length: NSMaxRange(t.range) - a))
                    start = nil
                } else {
                    start = t.range.location
                }
            case .bullet: bullet = t.range
            case .task:
                let a =
                    bullet.flatMap { NSMaxRange($0) == t.range.location ? $0.location : nil } ?? t.range.location
                tasks.append((a, t))
            default: break
            }
        }
        if let a = start, let length = textStorage?.length, length > a {
            blocks.append(NSRange(location: a, length: length - a))
        }
    }

    override func drawBackground(in rect: NSRect) {
        super.drawBackground(in: rect)
        guard live, fresh || projectingLine, !blocks.isEmpty, let lm = layoutManager, let container = textContainer,
            let storage = textStorage
        else { return }
        let origin = textContainerOrigin
        let visible = lm.glyphRange(forBoundingRect: rect.offsetBy(dx: -origin.x, dy: -origin.y), in: container)
        let range = lm.characterRange(forGlyphRange: visible, actualGlyphRange: nil)
        for original in blocks {
            let firstIndex = displayIndex(original.location)
            let end = displayIndex(NSMaxRange(original))
            guard firstIndex >= 0, end > firstIndex, end <= storage.length else { continue }
            let block = NSRange(location: firstIndex, length: end - firstIndex)
            guard NSIntersectionRange(range, block).length > 0 else { continue }
            let first = lm.glyphIndexForCharacter(at: block.location)
            let last = lm.glyphIndexForCharacter(at: NSMaxRange(block) - 1)
            let a = lm.lineFragmentRect(forGlyphAt: first, effectiveRange: nil)
            let b = lm.lineFragmentRect(forGlyphAt: last, effectiveRange: nil)
            let frame = NSRect(
                x: origin.x + 3, y: origin.y + a.minY - 3, width: max(1, container.size.width - 6),
                height: b.maxY - a.minY + 6)
            NSColor.surface(0.963, 0.158).setFill()
            NSBezierPath(roundedRect: frame, xRadius: 7, yRadius: 7).fill()
        }
    }

    func taskBox(_ index: Int) -> NSRect? {
        guard let lm = layoutManager, let storage = textStorage, index < storage.length else { return nil }
        let g = lm.glyphIndexForCharacter(at: index)
        let line = lm.lineFragmentUsedRect(forGlyphAt: g, effectiveRange: nil)
        let pt = lm.location(forGlyphAt: g)
        let side = round(baseSize * 0.9)
        return NSRect(
            x: round(textContainerOrigin.x + line.minX + pt.x) + 0.5,
            y: round(textContainerOrigin.y + line.midY - side / 2 - 1) + 0.5, width: side, height: side)
    }
    func drawTasks(_ chars: NSRange) {
        guard live, let storage = textStorage else { return }
        for (original, t) in tasks where NSIntersectionRange(t.range, active).length == 0 {
            let start = displayIndex(original)
            let check = displayIndex(t.inner.location)
            guard NSLocationInRange(start, chars), check >= 0, check < storage.length, let frame = taskBox(start)
            else { continue }
            let checked = (storage.string as NSString).character(at: check) != 32
            let box = NSBezierPath(roundedRect: frame, xRadius: 3, yRadius: 3)
            if checked {
                NSColor.mineral.setFill()
                box.fill()
                let check = NSBezierPath()
                check.move(to: NSPoint(x: frame.minX + frame.width * 0.2, y: frame.midY))
                check.line(to: NSPoint(x: frame.minX + frame.width * 0.41, y: frame.minY + frame.height * 0.72))
                check.line(to: NSPoint(x: frame.minX + frame.width * 0.8, y: frame.minY + frame.height * 0.28))
                check.lineCapStyle = .round
                check.lineJoinStyle = .round
                check.lineWidth = 1.6
                NSColor.white.setStroke()
                check.stroke()
            } else {
                NSColor.surface(0.56, 0.54).setStroke()
                box.lineWidth = 1.3
                box.stroke()
            }
        }
    }
    func clickTask(at point: NSPoint, index: Int) -> Bool {
        guard live, isEditable, let storage = textStorage else { return false }
        for (start, t) in tasks where index >= max(0, start - 1) && index <= NSMaxRange(t.range) + 1 {
            guard NSIntersectionRange(active, t.range).length == 0, let frame = taskBox(start),
                frame.insetBy(dx: -4, dy: -4).contains(point)
            else { continue }
            let saved = selectedRange()
            replace(t.inner, (storage.string as NSString).character(at: t.inner.location) == 32 ? "x" : " ")
            setSelectedRange(saved)
            return true
        }
        return false
    }
}
