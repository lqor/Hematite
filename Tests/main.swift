import Foundation

func expect(_ value: @autoclosure () throws -> Bool, _ why: String) rethrows {
    if try !value() { fatalError(why) }
}
func refuses(_ block: () throws -> Void) {
    do {
        try block()
        fatalError("Operation unexpectedly succeeded")
    } catch {}
}

func integration() throws {
    let fm = FileManager.default
    let scratch = fm.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
    let root = scratch.appendingPathComponent("vault", isDirectory: true)
    try fm.createDirectory(at: root.appendingPathComponent(".obsidian"), withIntermediateDirectories: true)
    defer { try? fm.removeItem(at: scratch) }
    try Data(#"{"format":"DD.MM.YYYY","folder":"Daily","template":"/Templates/Missing"}"#.utf8).write(
        to: root.appendingPathComponent(".obsidian/daily-notes.json"))
    let v = Vault(root, recovery: scratch.appendingPathComponent("backups"))
    let p = "A/Note.md"
    let bytes = Data([239, 187, 191]) + Data("# 🗻\r\n[[Other|See]]\r\n".utf8)
    try v.create(p, data: bytes)
    try v.create("B/Other.md", data: Data("Редактор [go](../A/Note.md)".utf8))
    try v.create("Pics/a b.png", data: Data())
    try fm.createSymbolicLink(at: root.appendingPathComponent("jump"), withDestinationURL: scratch)
    try v.scan()
    expect(
        v.notes.count == 2 && v.files.count == 3,
        "Unexpected file count \(v.files) notes \(v.notes.count) skipped \(v.skipped)")
    expect(v.notes[p]?.outgoing == ["B/Other.md"], "Alias \(v.files) \(v.root) \(v.notes[p]?.targets ?? [])")
    expect(v.notes["B/Other.md"]?.outgoing == [p], "Relative link")
    expect(v.resolve("Pics/a%20b.png#width", from: p, wiki: false) == "Pics/a b.png", "Image")
    expect(v.search("редактор").count == 1, "Unicode search")
    let (paths, edges) = v.graph()
    expect(Core.layout(count: paths.count, edges: edges).count == 2 && edges.count == 4, "Graph")
    var doc = try Document(v.checked(p))
    try expect(doc.bytes(doc.text) == bytes, "BOM and CRLF")
    let t = try Core.parse(doc.text)
    expect((doc.text as NSString).substring(with: t[1].inner) == "Other", "UTF-16 indexing")
    expect(Core.continuation("  99. Item") == "  100. ", "Numbering")
    expect(Core.continuation("- [x] ship") == "- [ ] ", "Checkbox")
    try v.save(p, doc: &doc, text: doc.text + "Done\n")
    try expect(Data(contentsOf: doc.url) == bytes + Data("Done\r\n".utf8), "Save failed")
    let external = Data("External".utf8)
    try external.write(to: doc.url)
    refuses { try v.save(p, doc: &doc, text: "My draft") }
    try expect(Data(contentsOf: doc.url) == external, "Conflict overwrote external changes")
    try expect(
        Data(contentsOf: v.versions(p).appendingPathComponent("Pending.md")).suffix(8) == Data("My draft".utf8),
        "Draft missing")
    refuses { try v.create(p, data: Data()) }
    for path in ["../outside.md", "jump/bad.md", "/absolute.md", ".obsidian/preferences.md", "A//empty.md"] {
        refuses { try v.create(path, data: Data()) }
    }
    let daily = try v.today()
    expect(daily.0.hasPrefix("Daily/") && daily.1 == nil, "Daily settings")
    expect(!fm.fileExists(atPath: root.appendingPathComponent("Daily").path), "Daily note created without consent")
    try v.create("C/Other.md", data: Data("Unrelated".utf8))
    expect(v.resolve("Other", from: p, wiki: true) == nil, "Ambiguity")
    try fm.removeItem(at: doc.url)
    refuses { try v.save(p, doc: &doc, text: "Do not resurrect") }
    expect(!fm.fileExists(atPath: doc.url.path), "Deleted note recreated")
    for raw in ["", "a\r", "e\u{301}🌙\n", "a\r\nb\r\n", "αβγ\n\n"] {
        let path = root.appendingPathComponent("Codec.md")
        try Data(raw.utf8).write(to: path)
        let decoded = try Document(path)
        try expect(decoded.bytes(decoded.text) == Data(raw.utf8), "Encoding changed")
    }
    let mixed = root.appendingPathComponent("Mixed.md")
    try Data("a\nb\r\nc".utf8).write(to: mixed)
    var mixedDoc = try Document(mixed)
    expect(mixedDoc.mixed, "Mixed detection")
    refuses { try v.save("Mixed.md", doc: &mixedDoc, text: "other") }
    print(
        "PASS integration: discovery, navigation, editing, search, graph, save, recovery, conflicts and path isolation"
    )
}

func bench(_ label: String, _ count: Int, _ work: () throws -> Int) rethrows {
    var values = [Double]()
    var check = 0
    for _ in 0..<count {
        let start = DispatchTime.now().uptimeNanoseconds
        check += try work()
        values.append(Double(DispatchTime.now().uptimeNanoseconds - start) / 1e6)
    }
    values.sort()
    print(
        label,
        String(
            format: "n=%d median=%.3f ms p95=%.3f ms", count, values[count / 2],
            values[Int(ceil(Double(count) * 0.95)) - 1]), "check=\(check)")
}

func audit(_ root: URL) throws {
    let vault = Vault(root)
    try bench("Index", 10) {
        try vault.scan()
        return vault.notes.count
    }
    let (paths, edges) = vault.graph()
    let linked = Set(edges)
    print(
        "files", vault.files.count, "notes", paths.count, "skipped", vault.skipped, "errors", vault.errors.count,
        "directed links", edges.count / 2, "linked notes", linked.count)
    var images = 0
    var resolved = 0
    var largest = ""
    var roundtrips = 0
    var tokens = [Token.Kind: Int]()
    for path in paths {
        let doc = try Document(vault.checked(path))
        if try doc.original == doc.bytes(doc.text) { roundtrips += 1 }
        if doc.text.utf8.count > largest.utf8.count { largest = doc.text }
        let ns = doc.text as NSString
        for t in try Core.parse(doc.text) {
            tokens[t.kind, default: 0] += 1
            if t.isImage {
                images += 1
                if vault.resolve(ns.substring(with: t.inner), from: path, wiki: t.isWiki) != nil { resolved += 1 }
            }
        }
    }
    print("byte-identical", roundtrips, "images", images, "resolved", resolved, "largest", largest.utf8.count)
    print(tokens.sorted { $0.key.rawValue < $1.key.rawValue })
    try bench("Parse largest", 100) { try Core.parse(largest).count }
    bench("Search", 100) { vault.search("class").count }
    bench("Quick switch", 100) { vault.search("re", quick: true).count }
    bench("Layout", 30) { Core.layout(count: paths.count, edges: edges).count }
}
if CommandLine.arguments.count == 3 && CommandLine.arguments[1] == "--audit" {
    try audit(URL(fileURLWithPath: CommandLine.arguments[2], isDirectory: true))
} else {
    try integration()
}

func stressParser() throws {
    // Deterministic corpus. Include combining characters, unmatched delimiters,
    // astral scalars and short documents that exercise every end-of-input case.
    var state: UInt64 = 171
    let alphabet = Array("[]!*~_=>|():-+09# \\✓\t\nαé🦊e\u{301}`")
    for _ in 0..<5000 {
        state = state &* 6_364_136_223_846_793_005 &+ 1
        let size = Int((state >> 32) % 320)
        var source = ""
        for _ in 0..<size {
            state = state &* 6_364_136_223_846_793_005 &+ 1
            source.append(alphabet[Int((state >> 32) % UInt64(alphabet.count))])
        }
        let tokens = try Core.parse(source)
        let ns = source as NSString
        for t in tokens {
            expect(NSMaxRange(t.range) <= ns.length, "Range outside source")
            _ = ns.substring(with: t.inner)
        }
    }
    print("PASS 5,000 deterministic parser stress cases")
}
if CommandLine.arguments.count == 1 { try stressParser() }
