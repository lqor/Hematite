import CryptoKit
import Foundation

extension Vault {
    /// Each note has its own recovery directory. Keep the last 20 saves.
    /// A failed save never clears the separate pending draft.
    func versions(_ path: String) -> URL {
        let hash = SHA256.hash(data: Data((root.path + "/" + path).utf8))
        return recovery.appendingPathComponent(hash.map { String(format: "%02x", $0) }.joined(), isDirectory: true)
    }

    @discardableResult
    func snapshot(_ data: Data, path: String, draft: Bool) throws -> URL {
        let dir = versions(path)
        try fm.createDirectory(at: dir, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        let filename =
            draft
            ? "Pending.md" : String(Int(Date().timeIntervalSince1970 * 1000)) + "-" + UUID().uuidString + ".md"
        let url = dir.appendingPathComponent(filename)
        if draft, let previous = try? Data(contentsOf: url), previous != data {
            try snapshot(previous, path: path, draft: false)
        }
        try data.write(to: url, options: .atomic)
        if !draft, let files = try? fm.contentsOfDirectory(atPath: dir.path) {
            for old in files.filter({ $0.hasSuffix(".md") && $0 != "Pending.md" }).sorted().dropLast(20) {
                try? fm.removeItem(at: dir.appendingPathComponent(old))
            }
        }
        return url
    }

    func create(_ path: String, data: Data) throws {
        let url = try checked(path)
        guard !fm.fileExists(atPath: url.path) else { throw Failure("A file with this name exists.") }
        try fm.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try data.write(to: try checked(path), options: .withoutOverwriting)
        if !files.contains(path) { files.append(path) }
        if path.lowercased().hasSuffix(".md") {
            let note = Note(path)
            let doc = try Document(url)
            note.update(doc.text, try Core.parse(doc.text))
            note.modified = Date()
            notes[path] = note
        }
        reindex()
    }

    func save(_ path: String, doc: inout Document, text: String) throws {
        guard !doc.mixed else { throw Failure("Mixed line endings. Save a copy to preserve the original.") }
        let url = try checked(path)
        guard url == doc.url else { throw Failure("The active note changed.") }
        let next = try doc.bytes(text)
        if next == doc.original { return }
        let draft = try snapshot(next, path: path, draft: true)
        let baseline = doc.original
        var error: NSError?
        var failure: Error?
        var done = false
        NSFileCoordinator().coordinate(writingItemAt: url, options: .forReplacing, error: &error) { target in
            do {
                guard target.path == url.path, try self.checked(path) == target else {
                    throw Failure("The note moved.")
                }
                let disk = try Data(contentsOf: target)
                let before = Array(baseline)
                let current = Array(disk)
                let after = Array(next)
                switch hem_save(before, before.count, current, current.count, after, after.count) {
                case 1: done = true
                case 2:
                    try self.snapshot(disk, path: path, draft: false)
                    guard try Data(contentsOf: target) == disk else { throw Failure("File changed during save.") }
                    try next.write(to: target, options: .atomic)
                    guard try Data(contentsOf: target) == next else { throw Failure("Save verification failed.") }
                    done = true
                default:
                    throw Failure(
                        "The note changed on disk. Your edits are in Recovery. Save a copy or reload the disk version."
                    )
                }
            } catch { failure = error }
        }
        if let e = failure ?? error { throw e }
        guard done else { throw Failure("Save did not complete.") }
        doc.original = next
        doc.text = text
        try? fm.removeItem(at: draft)
        notes[path]?.modified = Date()
    }

    func today(_ now: Date = Date()) throws -> (String, String?) {
        let formats = [
            "DD.MM.YYYY": "dd.MM.yyyy", "YYYY-MM-DD": "yyyy-MM-dd", "YYYY/MM/DD": "yyyy/MM/dd",
            "YYYY.MM.DD": "yyyy.MM.dd",
        ]
        guard let format = formats[daily["format"] ?? "YYYY-MM-DD"] else {
            throw Failure("Unsupported daily date format.")
        }
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = format
        let date = formatter.string(from: now)
        let folder = (daily["folder"] ?? "").trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        let path = (folder.isEmpty ? "" : folder + "/") + date + ".md"
        _ = try checked(path)
        if notes[path] != nil { return (path, nil) }
        var template = (daily["template"] ?? "").trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        if template.isEmpty { return (path, "") }
        if !template.lowercased().hasSuffix(".md") { template += ".md" }
        guard let doc = try? Document(checked(template)) else { return (path, nil) }
        let body = doc.text.replacingOccurrences(of: "{{date}}", with: date).replacingOccurrences(
            of: "{{title}}", with: date)
        return (path, body)
    }
}
