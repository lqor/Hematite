import AppKit

final class Graph: NSView {
    weak var owner: Studio?
    var paths = [String]()
    var edges = [UInt32]()
    var nodes = [CGPoint]()
    var degrees = [Int]()
    var zoom: CGFloat = 1
    var offset = CGPoint.zero
    var last: CGPoint?
    var hover: Int?
    var local = false
    var tracked: NSTrackingArea?
    override var isFlipped: Bool { true }
    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let tracked { removeTrackingArea(tracked) }
        let area = NSTrackingArea(
            rect: .zero, options: [.activeInKeyWindow, .mouseMoved, .mouseEnteredAndExited, .inVisibleRect],
            owner: self)
        addTrackingArea(area)
        tracked = area
    }
    func configure(_ vault: Vault, focus: String, local: Bool) {
        self.local = local
        let (names, links) = vault.graph()
        paths = names
        edges = links
        if local, let selected = names.firstIndex(of: focus) {
            var near = Set<Int>([selected])
            for i in stride(from: 0, to: links.count, by: 2) {
                let a = Int(links[i])
                let b = Int(links[i + 1])
                if selected == a || selected == b {
                    near.insert(a)
                    near.insert(b)
                }
            }
            let ids = near.sorted()
            paths = ids.map { names[$0] }
            edges = []
            for i in stride(from: 0, to: links.count, by: 2) {
                if let a = ids.firstIndex(of: Int(links[i])), let b = ids.firstIndex(of: Int(links[i + 1])) {
                    edges += [UInt32(a), UInt32(b)]
                }
            }
        }
        degrees = Array(repeating: 0, count: paths.count)
        for id in edges { degrees[Int(id)] += 1 }
        nodes = Core.layout(count: paths.count, edges: edges)
        zoom = 1
        offset = .zero
        hover = nil
        needsDisplay = true
    }
    func positions() -> [CGPoint] {
        let w = nodes.map { abs($0.x) }.max() ?? 1
        let h = nodes.map { abs($0.y) }.max() ?? 1
        let scale = min((bounds.width - 170) / max(1, 2 * w), (bounds.height - 140) / max(1, 2 * h)) * zoom
        return nodes.map {
            CGPoint(x: bounds.midX + $0.x * scale + offset.x, y: bounds.midY + $0.y * scale + offset.y)
        }
    }
    override func draw(_ dirtyRect: NSRect) {
        NSColor.textBackgroundColor.setFill()
        bounds.fill()
        let pts = positions()
        var highlighted = Set<Int>()
        for i in stride(from: 0, to: edges.count, by: 2) {
            let a = Int(edges[i])
            let b = Int(edges[i + 1])
            guard pts.indices.contains(a), pts.indices.contains(b) else { continue }
            let active = hover == a || hover == b
            if active {
                highlighted.insert(a)
                highlighted.insert(b)
            }
            (active ? NSColor.mineral : NSColor.secondaryLabelColor.withAlphaComponent(0.35)).setStroke()
            let line = NSBezierPath()
            line.lineWidth = active ? 2 : 1
            line.move(to: pts[a])
            line.line(to: pts[b])
            line.stroke()
        }
        var labels = [NSRect]()
        let priority = pts.indices.sorted { a, b in
            func score(_ i: Int) -> Int { i == hover ? 100000 : (paths[i] == owner?.current ? 50000 : degrees[i]) }
            return score(a) > score(b)
        }
        for i in priority {
            let pt = pts[i]
            let active = paths[i] == owner?.current || hover == i
            let radius = active ? 8.0 : 3.8 + min(6, sqrt(Double(degrees[i])))
            let color: NSColor =
                active || highlighted.contains(i) ? .mineral : (degrees[i] > 0 ? .labelColor : .tertiaryLabelColor)
            color.setFill()
            NSBezierPath(ovalIn: NSRect(x: pt.x - radius, y: pt.y - radius, width: radius * 2, height: radius * 2))
                .fill()
            let title = owner?.vault?.notes[paths[i]]?.title ?? paths[i]
            let text = (title.count > 30 && hover != i ? String(title.prefix(28)) + "…" : title) as NSString
            let attr: [NSAttributedString.Key: Any] = [
                .font: NSFont.systemFont(ofSize: active ? 14 : 12, weight: active ? .semibold : .regular),
                .foregroundColor: active ? NSColor.iron : NSColor.secondaryLabelColor,
                .backgroundColor: NSColor.textBackgroundColor.withAlphaComponent(0.95),
            ]
            let size = text.size(withAttributes: attr)
            let rect = NSRect(
                x: max(2, min(bounds.width - size.width - 4, pt.x - size.width / 2)), y: pt.y + radius + 4,
                width: size.width, height: size.height)
            if !labels.contains(where: { $0.intersects(rect) })
                && (active || degrees[i] > 0 || zoom > 1.5 || pts.count < 50)
            {
                text.draw(in: rect, withAttributes: attr)
                labels.append(rect.insetBy(dx: -4, dy: -2))
            }
        }
        let hint =
            "\(paths.count) notes    ·    \(edges.count/2) links    ·    Scroll to zoom    ·    Drag to pan    ·    Click a note to open"
        (hint as NSString).draw(
            at: CGPoint(x: 24, y: bounds.height - 32),
            withAttributes: [.font: NSFont.systemFont(ofSize: 12), .foregroundColor: NSColor.secondaryLabelColor])
    }
    func target(_ p: CGPoint) -> Int? {
        positions().firstIndex { hypot($0.x - p.x, $0.y - p.y) < 14 }
    }
    override func mouseMoved(with event: NSEvent) {
        let next = target(convert(event.locationInWindow, from: nil))
        if next != hover {
            hover = next
            needsDisplay = true
        }
    }
    override func mouseExited(with event: NSEvent) {
        hover = nil
        needsDisplay = true
    }
    override func mouseDown(with event: NSEvent) { last = convert(event.locationInWindow, from: nil) }
    override func mouseDragged(with event: NSEvent) {
        if let start = last {
            let pt = convert(event.locationInWindow, from: nil)
            offset.x += pt.x - start.x
            offset.y += pt.y - start.y
            last = pt
            needsDisplay = true
        }
    }
    override func mouseUp(with event: NSEvent) {
        if let i = target(convert(event.locationInWindow, from: nil)) { owner?.openNote(paths[i]) }
        last = nil
    }
    override func scrollWheel(with event: NSEvent) {
        zoom = min(8, max(0.3, zoom * exp(event.scrollingDeltaY * 0.01)))
        needsDisplay = true
    }
    override func magnify(with event: NSEvent) {
        zoom = min(8, max(0.3, zoom * (1 + event.magnification)))
        needsDisplay = true
    }
}
