import AppKit

/// Moves chosen folders from ~/Library/Caches, ~/Library/Logs or old items in ~/Downloads to the Trash
/// (FileManager.trashItem, so they can be put back). The only thing that really deletes is emptying the
/// Trash, and only after the user confirms it in the page.
/// For testing, BOTIQUIN_TEST_ROOT points it at a fake folder instead of the real one: it acts as Library
/// (Caches, Logs), and also holds Downloads and .Trash.

struct CleanEntry: Identifiable {
    var id: String { url.path }
    let url: URL
    let size: Int64
    let appRunning: String?     // name of the open app that owns it, if any
    let protected: Bool         // com.apple.* or a link: never offered
    var date: Date? = nil       // Downloads and Trash: when it arrived
}

struct Skipped: Identifiable {
    var id: String { name }
    let name: String
    let reason: String
}

enum Cleaner {
    static var library: URL {
        if let t = ProcessInfo.processInfo.environment["BOTIQUIN_TEST_ROOT"], !t.isEmpty {
            return URL(fileURLWithPath: t, isDirectory: true)
        }
        return FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library", isDirectory: true)
    }
    static var isTest: Bool { ProcessInfo.processInfo.environment["BOTIQUIN_TEST_ROOT"]?.isEmpty == false }

    static var home: URL {
        isTest ? library : FileManager.default.homeDirectoryForCurrentUser
    }

    static func root(_ kind: String) -> URL {
        switch kind {
        case "logs": return library.appendingPathComponent("Logs", isDirectory: true)
        case "downloads": return home.appendingPathComponent("Downloads", isDirectory: true)
        case "trash": return home.appendingPathComponent(".Trash", isDirectory: true)
        default: return library.appendingPathComponent("Caches", isDirectory: true)
        }
    }

    static let downloadsAge: TimeInterval = 90 * 86_400

    /// When an item arrived in Downloads (or was last changed, if macOS doesn't know).
    /// In test mode the change date goes first, so old files can be faked with `touch -t`.
    static func arrived(_ u: URL) -> Date? {
        let v = try? u.resourceValues(forKeys: [.addedToDirectoryDateKey, .contentModificationDateKey])
        if isTest { return v?.contentModificationDate ?? v?.addedToDirectoryDate }
        return v?.addedToDirectoryDate ?? v?.contentModificationDate
    }

    static func entries(_ kind: String) -> [CleanEntry] {
        let dir = root(kind)
        let k: [URLResourceKey] = [.isSymbolicLinkKey, .addedToDirectoryDateKey, .contentModificationDateKey]
        let opts: FileManager.DirectoryEnumerationOptions = kind == "downloads" ? [.skipsHiddenFiles] : []
        let list = (try? FileManager.default.contentsOfDirectory(at: dir, includingPropertiesForKeys: k, options: opts)) ?? []
        if kind == "downloads" || kind == "trash" {
            let cutoff = Date().addingTimeInterval(-downloadsAge)
            return list.compactMap { u -> CleanEntry? in
                if u.lastPathComponent == ".DS_Store" || u.lastPathComponent == ".localized" { return nil }
                if kind == "downloads" { guard let d = arrived(u), d < cutoff else { return nil } }
                let link = (try? u.resourceValues(forKeys: [.isSymbolicLinkKey]))?.isSymbolicLink ?? false
                return CleanEntry(url: u, size: link ? 0 : SpaceScanner.folderSize(u).size, appRunning: nil,
                                  protected: false, date: arrived(u))
            }
            .sorted { $0.size > $1.size }
        }
        let running = NSWorkspace.shared.runningApplications
        return list.compactMap { u in
            let name = u.lastPathComponent
            if name == ".DS_Store" { return nil }
            let link = (try? u.resourceValues(forKeys: Set(k)))?.isSymbolicLink ?? false
            let owner = running.first { app in
                if let b = app.bundleIdentifier, name.lowercased().hasPrefix(b.lowercased()) { return true }
                if let n = app.localizedName, n.count > 2, name.lowercased() == n.lowercased() { return true }
                return false
            }
            return CleanEntry(url: u, size: link ? 0 : SpaceScanner.folderSize(u).size,
                              appRunning: owner?.localizedName,
                              protected: link || Cleaner.isApple(name))
        }
        .sorted { $0.size > $1.size }
    }

    /// Moves each entry to the Trash after checking it is still a direct child of the right folder.
    static func trash(_ items: [CleanEntry], kind: String) -> (moved: Int64, count: Int, skipped: [Skipped]) {
        let base = root(kind).standardizedFileURL.path + "/"
        var moved: Int64 = 0, count = 0
        var skipped: [Skipped] = []
        for e in items {
            let u = e.url.standardizedFileURL
            let name = u.lastPathComponent
            let link = (try? u.resourceValues(forKeys: [.isSymbolicLinkKey]))?.isSymbolicLink ?? false
            guard u.path.hasPrefix(base), !u.path.dropFirst(base.count).contains("/") else {
                skipped.append(Skipped(name: name, reason: L("outside the allowed folder"))); continue
            }
            if link { skipped.append(Skipped(name: name, reason: L("it is a link"))); continue }
            if kind != "downloads" && Cleaner.isApple(name) { skipped.append(Skipped(name: name, reason: L("belongs to macOS"))); continue }
            do {
                try moveToTrash(u)
                moved += e.size
                count += 1
                log("\(kind) → Trash: \(name) (\(e.size) bytes)")
            } catch {
                skipped.append(Skipped(name: name, reason: SpaceScanner.isPermission(error)
                                       ? L("macOS didn't allow it") : error.localizedDescription))
            }
        }
        log("\(kind): moved \(count) items, \(moved) bytes; skipped \(skipped.count)")
        return (moved, count, skipped)
    }

    /// The real Trash; in test mode the fake folder's .Trash, so tests never touch the user's own Trash.
    static func moveToTrash(_ u: URL) throws {
        guard isTest else { try FileManager.default.trashItem(at: u, resultingItemURL: nil); return }
        let t = root("trash")
        try FileManager.default.createDirectory(at: t, withIntermediateDirectories: true)
        var dest = t.appendingPathComponent(u.lastPathComponent)
        var i = 2
        while FileManager.default.fileExists(atPath: dest.path) {
            dest = t.appendingPathComponent("\(u.deletingPathExtension().lastPathComponent) \(i)")
                .appendingPathExtension(u.pathExtension)
            i += 1
        }
        try FileManager.default.moveItem(at: u, to: dest)
    }

    /// Empties the Trash for real: deletes what is in it right now. This cannot be undone, so it only runs
    /// after the user confirms in the page. Each item is checked to be directly inside the Trash folder.
    static func emptyTrash() -> (freed: Int64, count: Int, skipped: [Skipped]) {
        let dir = root("trash").standardizedFileURL
        let base = dir.path + "/"
        var freed: Int64 = 0, count = 0
        var skipped: [Skipped] = []
        let list: [URL]
        do {
            list = try FileManager.default.contentsOfDirectory(at: dir, includingPropertiesForKeys: [.isSymbolicLinkKey], options: [])
        } catch {
            return (0, 0, [Skipped(name: L("Trash"), reason: SpaceScanner.isPermission(error)
                                   ? L("macOS didn't allow it") : error.localizedDescription)])
        }
        for u in list {
            let u = u.standardizedFileURL
            let name = u.lastPathComponent
            if name == ".DS_Store" || name == ".localized" { continue }
            guard u.path.hasPrefix(base), !u.path.dropFirst(base.count).contains("/") else {
                skipped.append(Skipped(name: name, reason: L("outside the allowed folder"))); continue
            }
            let link = (try? u.resourceValues(forKeys: [.isSymbolicLinkKey]))?.isSymbolicLink ?? false
            let size = link ? 0 : SpaceScanner.folderSize(u).size
            do {
                try FileManager.default.removeItem(at: u)
                freed += size
                count += 1
            } catch {
                skipped.append(Skipped(name: name, reason: SpaceScanner.isPermission(error)
                                       ? L("macOS didn't allow it") : error.localizedDescription))
            }
        }
        log("trash emptied: deleted \(count) items, \(freed) bytes; skipped \(skipped.count)")
        return (freed, count, skipped)
    }

    /// One line per action in ~/Library/Application Support/Botiquin/actions.log. Stays on this Mac.
    static func log(_ line: String) {
        let url = HistoryStore.url.deletingLastPathComponent().appendingPathComponent("actions.log")
        try? FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        let text = ISO8601DateFormatter().string(from: Date()) + (isTest ? " [test] " : " ") + line + "\n"
        if let h = try? FileHandle(forWritingTo: url) {
            h.seekToEndOfFile(); h.write(text.data(using: .utf8)!); try? h.close()
        } else {
            try? text.data(using: .utf8)?.write(to: url)
        }
    }

    /// macOS's own caches: "com.apple.…", also when hidden with a leading dot.
    static func isApple(_ name: String) -> Bool {
        var n = Substring(name)
        while n.hasPrefix(".") { n = n.dropFirst() }
        return n.lowercased().hasPrefix("com.apple.")
    }

    /// The question asked in the page before anything moves (no pop-up dialog: it stays until you answer).
    static func question(count: Int, kind: String = "caches") -> String {
        if kind == "downloads" {
            return count == 1 ? L("Move 1 item to the Trash?") : L("Move %d items to the Trash?", count)
        }
        return count == 1 ? L("Move 1 folder to the Trash?") : L("Move %d folders to the Trash?", count)
    }
    static func questionDetail(total: Int64) -> String {
        L("%@ in total. Nothing is deleted yet: you can take them back out of the Trash.", bytesText(total))
    }

    static func openTrash() {
        NSWorkspace.shared.open(root("trash"))
    }
}
