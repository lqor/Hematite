import Foundation

struct Token {
    enum Kind: UInt32 {
        case heading = 1
        case quote, bullet, task, code, fence, inlineCode, bold, italic, mark, strike
        case wiki, embed, link, image, tag, table, metadata, keyword, literal, comment
    }
    let kind: Kind
    let range: NSRange
    let inner: NSRange
    var isLink: Bool { [.wiki, .link, .embed, .image].contains(kind) }
    var isImage: Bool { kind == .image || kind == .embed }
    var isWiki: Bool { kind == .wiki || kind == .embed }
}

struct Failure: LocalizedError {
    let errorDescription: String?
    init(_ reason: String) { errorDescription = reason }
}

enum Core {
    static func parse(_ text: String) throws -> [Token] {
        try parse(units: Array(text.utf16))
    }
    static func parse(units s: [UInt16]) throws -> [Token] {
        var size = max(100, s.count / 2)
        while true {
            var out = [UInt32](repeating: 0, count: size)
            let result = Int(hem_parse(s, s.count, &out, size))
            guard result > 0 else { throw Failure("Blood could not parse this note. Its source is unchanged.") }
            let used = result - 1
            if used > size {
                size = used
                continue
            }
            var tokens = [Token]()
            tokens.reserveCapacity(used / 5)
            for i in stride(from: 0, to: used, by: 5) {
                let a = Int(out[i + 1])
                let b = Int(out[i + 2])
                let x = Int(out[i + 3])
                let y = Int(out[i + 4])
                guard let kind = Token.Kind(rawValue: out[i]), a <= x, x <= y, y <= b, b <= s.count else {
                    throw Failure("Invalid source range from Blood.")
                }
                tokens.append(
                    Token(
                        kind: kind, range: NSRange(location: a, length: b - a),
                        inner: NSRange(location: x, length: y - x)))
            }
            return tokens
        }
    }

    static func continuation(_ line: String) -> String? {
        let s = Array(line.utf16)
        let count = s.count + 5
        var out = [UInt16](repeating: 0, count: count)
        let n = Int(hem_continue(s, s.count, &out, count))
        if n == 0 { return nil }
        return String(decoding: out.prefix(n - 1), as: UTF16.self)
    }

    static func layout(count: Int, edges: [UInt32]) -> [CGPoint] {
        guard count > 0 else { return [] }
        var values = [Double](repeating: 0, count: 2 * count)
        guard hem_layout(edges, edges.count, &values, 2 * count) == 1 else { return [] }
        return stride(from: 0, to: 2 * count, by: 2).map { CGPoint(x: values[$0], y: values[$0 + 1]) }
    }

    static func folded(_ s: String) -> [UInt8] { Array(s.precomposedStringWithCanonicalMapping.lowercased().utf8) }
}

struct Document {
    let url: URL
    var original: Data
    let style: UInt64
    let mixed: Bool
    var text: String

    init(_ file: URL) throws {
        url = file
        let data = try Data(contentsOf: file)
        original = data
        let raw = Array(data)
        var output = [UInt8](repeating: 0, count: raw.count)
        let result = hem_decode(raw, raw.count, &output, raw.count)
        let size = Int(result & 0xFFFF_FFFF) - 1
        guard size >= 0, size <= output.count, let source = String(bytes: output.prefix(size), encoding: .utf8)
        else {
            throw Failure("Only UTF-8 text notes are supported.")
        }
        style = result >> 32
        mixed = (style & 14).nonzeroBitCount > 1
        text = source
    }

    func bytes(_ source: String) throws -> Data {
        let input = Array(source.utf8)
        let cap = input.count * ((style & 4) == 4 ? 2 : 1) + 3
        var output = [UInt8](repeating: 0, count: cap)
        let n = Int(hem_encode(input, input.count, style, &output, cap)) - 1
        guard n >= 0 && n <= output.count else { throw Failure("Cannot preserve this document’s encoding.") }
        return Data(output.prefix(n))
    }
}

final class Note {
    let path: String
    let title: String
    let key: [UInt8]
    var body: [UInt8] = []
    struct Target: Hashable {
        let path: String
        let wiki: Bool
    }
    var targets = Set<Target>()
    var tags = Set<String>()
    var outgoing = Set<String>()
    var modified: Date = .distantPast
    init(_ path: String) {
        self.path = path
        let stem = String(path.dropLast(3))
        title = (stem as NSString).lastPathComponent
        key = Core.folded(stem)
    }
    func update(_ text: String, _ tokens: [Token]) {
        body = Core.folded(text)
        let ns = text as NSString
        tags = Set(tokens.filter { $0.kind == .tag }.map { ns.substring(with: $0.range) })
        targets = Set(
            tokens.compactMap { t -> Target? in
                guard t.isLink else { return nil }
                let target = ns.substring(with: t.inner)
                guard !target.contains("://"), !target.hasPrefix("mailto:") else { return nil }
                return Target(path: target, wiki: t.isWiki)
            })
    }
}

final class Vault {
    let root: URL
    let recovery: URL
    let fm = FileManager.default
    var notes = [String: Note]()
    var files = [String]()
    private var orderedNotes: [String]?
    var manifest = [UInt8]()
    var skipped = 0
    var errors = [String]()
    var daily = [String: String]()
    var lineNumbers = true
    var dailyStartup = false

    static func discover() -> [URL] {
        let file = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(
            "Library/Application Support/obsidian/obsidian.json")
        guard let data = try? Data(contentsOf: file),
            let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
            let vaults = obj["vaults"] as? [String: [String: Any]]
        else { return [] }
        return vaults.values.sorted { ($0["ts"] as? Double ?? 0) > ($1["ts"] as? Double ?? 0) }
            .compactMap { ($0["path"] as? String).map { URL(fileURLWithPath: $0, isDirectory: true) } }
    }

    init(_ folder: URL, recovery: URL? = nil) {
        if let real = realpath(folder.path, nil) {
            root = URL(fileURLWithPath: String(cString: real), isDirectory: true)
            free(real)
        } else {
            root = folder.standardizedFileURL.resolvingSymlinksInPath()
        }
        self.recovery =
            recovery
            ?? FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(
                "Library/Application Support/Hematite/Recovery", isDirectory: true)
        func settings(_ name: String) -> [String: Any] {
            let url = root.appendingPathComponent(".obsidian/" + name + ".json")
            guard let actual = realpath(url.path, nil) else { return [:] }
            defer { free(actual) }
            guard String(cString: actual) == url.path, let data = try? Data(contentsOf: url),
                let dict = try? JSONSerialization.jsonObject(with: data) as? [String: Any]
            else { return [:] }
            return dict
        }
        let app = settings("app")
        lineNumbers = app["showLineNumber"] as? Bool ?? true
        dailyStartup = app["openBehavior"] as? String == "daily"
        daily = settings("daily-notes").compactMapValues { $0 as? String }
    }

    func checked(_ path: String) throws -> URL {
        let parts = path.split(separator: "/", omittingEmptySubsequences: false)
        guard !parts.isEmpty, parts.allSatisfy({ !$0.isEmpty && !$0.hasPrefix(".") && !$0.contains("\0") }) else {
            throw Failure("Choose a visible path inside the vault.")
        }
        guard let real = realpath(root.path, nil) else { throw Failure("Vault folder unavailable.") }
        defer { free(real) }
        guard String(cString: real) == root.path else { throw Failure("Vault folder moved.") }
        var url = root
        for part in parts {
            url.appendPathComponent(String(part))
            if (try? fm.destinationOfSymbolicLink(atPath: url.path)) != nil {
                throw Failure("Symbolic link refused.")
            }
        }
        guard url.path.hasPrefix(root.path + "/") else {
            throw Failure("Path outside this vault.")
        }
        return url
    }

    func scan() throws {
        let keys: [URLResourceKey] = [
            .isRegularFileKey, .isSymbolicLinkKey, .contentModificationDateKey, .fileSizeKey,
        ]
        errors = []
        guard
            let it = fm.enumerator(
                at: root, includingPropertiesForKeys: keys, options: [.skipsHiddenFiles, .skipsPackageDescendants],
                errorHandler: { _, err in
                    self.errors.append(err.localizedDescription)
                    return true
                })
        else {
            throw Failure("This folder is unavailable.")
        }
        var next = [String: Note]()
        var names = [String]()
        skipped = 0
        for case let file as URL in it {
            do {
                let info = try file.resourceValues(forKeys: Set(keys))
                if info.isSymbolicLink == true { continue }
                guard info.isRegularFile == true else { continue }
                guard file.path.hasPrefix(root.path + "/") else { throw Failure("Unexpected path") }
                let path = file.pathComponents.dropFirst(root.pathComponents.count).joined(separator: "/")
                names.append(path)
                guard file.pathExtension.lowercased() == "md" else { continue }
                guard (info.fileSize ?? 0) <= 16 * 1024 * 1024 else {
                    skipped += 1
                    continue
                }
                let note = Note(path)
                note.modified = info.contentModificationDate ?? .distantPast
                let doc = try Document(file)
                note.update(doc.text, try Core.parse(doc.text))
                next[path] = note
            } catch { skipped += 1 }
        }
        notes = next
        files = names.sorted()
        reindex()
    }

    func reindex() {
        orderedNotes = nil
        manifest = files.flatMap { Core.folded($0) + [0] }
        for note in notes.values { connect(note) }
    }

    /// Sorting paths in the localized file order only depends on the vault's file list.
    func fileOrder() -> [String] {
        if let orderedNotes { return orderedNotes }
        let paths = notes.keys.sorted { a, b in
            let x = a.split(separator: "/")
            let y = b.split(separator: "/")
            for i in 0..<min(x.count, y.count) {
                if (i == x.count - 1) != (i == y.count - 1) { return i != x.count - 1 }
                if x[i] != y[i] { return x[i].localizedStandardCompare(String(y[i])) == .orderedAscending }
            }
            return a < b
        }
        orderedNotes = paths
        return paths
    }

    func connect(_ note: Note) {
        note.outgoing = Set(
            note.targets.compactMap { target in
                guard let p = resolve(target.path, from: note.path, wiki: target.wiki), p != note.path,
                    notes[p] != nil
                else { return nil }
                return p
            })
    }

    func resolve(_ raw: String, from path: String, wiki: Bool) -> String? {
        var clean = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if clean.hasPrefix("<"), let end = clean.firstIndex(of: ">") {
            clean = String(clean[clean.index(after: clean.startIndex)..<end])
        }
        if let title = clean.range(of: " \"") { clean = String(clean[..<title.lowerBound]) }
        clean = String(clean.prefix { $0 != "#" })
        if clean.isEmpty { return raw.hasPrefix("#") ? path : nil }
        clean = clean.removingPercentEncoding ?? clean
        guard !clean.contains("://"), !clean.contains("\0") else { return nil }
        let parent = (path as NSString).deletingLastPathComponent
        func normalized(_ p: String) -> String {
            var parts = [String]()
            for part in p.split(separator: "/") {
                if part == ".." {
                    if parts.isEmpty { return "" }
                    parts.removeLast()
                } else if part != "." {
                    parts.append(String(part))
                }
            }
            return parts.joined(separator: "/")
        }
        let relative = normalized((clean.hasPrefix("/") ? "" : parent + "/") + clean)
        var target = normalized(clean)
        if target.isEmpty { target = relative }
        guard !target.isEmpty else { return nil }
        for suffix in target.lowercased().hasSuffix(".md") ? [""] : [".md", ""] {
            let t = Core.folded(target + suffix)
            let r = Core.folded(relative + suffix)
            let hit = Int(hem_resolve(manifest, manifest.count, t, t.count, r, r.count, wiki))
            if hit == 1 { return nil }
            if hit >= 2 && hit - 2 < files.count { return files[hit - 2] }
        }
        return nil
    }

    func search(_ query: String, quick: Bool = false) -> [Note] {
        let q = Core.folded(query.trimmingCharacters(in: .whitespacesAndNewlines))
        var hits = [(Note, UInt64)]()
        for n in notes.values {
            let score = hem_rank(n.key, n.key.count, n.body, n.body.count, q, q.count, quick)
            if score > 0 { hits.append((n, score)) }
        }
        hits.sort { a, b in a.1 == b.1 ? a.0.modified > b.0.modified : a.1 > b.1 }
        return hits.map { $0.0 }
    }

    func graph() -> ([String], [UInt32]) {
        let names = notes.keys.sorted()
        let ids = Dictionary(uniqueKeysWithValues: names.enumerated().map { ($1, UInt32($0)) })
        var edges = [UInt32]()
        for (i, p) in names.enumerated() {
            for target in notes[p]!.outgoing.sorted() {
                if let j = ids[target] {
                    edges.append(UInt32(i))
                    edges.append(j)
                }
            }
        }
        return (names, edges)
    }
}
