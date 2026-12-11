import AppKit

/// Moves chosen folders from ~/Library/Caches or ~/Library/Logs to the Trash.
/// Never deletes: everything goes through FileManager.trashItem, so it can be put back from the Trash.
/// For testing, BOTIQUIN_TEST_ROOT points it at a fake Library folder instead of the real one.

struct CleanEntry: Identifiable {
    var id: String { url.path }
    let url: URL
    let size: Int64
    let appRunning: String?     // name of the open app that owns it, if any
    let protected: Bool         // com.apple.* or a link: never offered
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

    static func root(_ kind: String) -> URL {
        library.appendingPathComponent(kind == "logs" ? "Logs" : "Caches", isDirectory: true)
    }

    static func entries(_ kind: String) -> [CleanEntry] {
        let dir = root(kind)
        let k: [URLResourceKey] = [.isSymbolicLinkKey]
        let list = (try? FileManager.default.contentsOfDirectory(at: dir, includingPropertiesForKeys: k, options: [])) ?? []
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
            if Cleaner.isApple(name) { skipped.append(Skipped(name: name, reason: L("belongs to macOS"))); continue }
            do {
                try FileManager.default.trashItem(at: u, resultingItemURL: nil)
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

    static func confirm(total: Int64, count: Int) -> Bool {
        let a = NSAlert()
        a.messageText = count == 1 ? L("Move 1 folder to the Trash?") : L("Move %d folders to the Trash?", count)
        a.informativeText = L("%@ in total. Nothing is deleted yet: you can take them back out of the Trash.", bytesText(total))
        a.addButton(withTitle: L("Move to Trash"))
        a.addButton(withTitle: L("Cancel"))
        return a.runModal() == .alertFirstButtonReturn
    }

    static func openTrash() {
        NSWorkspace.shared.open(FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".Trash"))
    }
}
