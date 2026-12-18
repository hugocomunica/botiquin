import SwiftUI
import AppKit

// MARK: - What the Free-up-space page measures. It only measures: nothing is deleted or moved.

struct SpaceItem: Identifiable {
    let id: String
    let title: String
    let symbol: String
    let color: Color
    let what: String          // "What is it"
    let will: String          // "What it will do"
    var size: Int64 = 0
    var detail: String = ""   // e.g. "12 items" or "Needs Full Disk Access"
    var needsAccess = false
    var missing = false       // the folder does not exist on this Mac
    var reveal: [URL] = []    // what "Show in Finder" opens
    var countsAsRecoverable = true
}

struct BigFile: Identifiable {
    var id: String { url.path }
    let url: URL
    let size: Int64
    let date: Date?
}

enum SpaceScanner {
    static let home = FileManager.default.homeDirectoryForCurrentUser
    private static let keys: [URLResourceKey] = [.totalFileAllocatedSizeKey, .fileAllocatedSizeKey, .isRegularFileKey,
                                                 .contentModificationDateKey]

    /// Size on disk of a folder. `denied` is true when macOS refused to let us look inside.
    static func folderSize(_ url: URL) -> (size: Int64, denied: Bool, exists: Bool) {
        var isDir: ObjCBool = false
        guard FileManager.default.fileExists(atPath: url.path, isDirectory: &isDir) else { return (0, false, false) }
        if !isDir.boolValue {
            let v = try? url.resourceValues(forKeys: Set(keys))
            return (Int64(v?.totalFileAllocatedSize ?? v?.fileAllocatedSize ?? 0), false, true)
        }
        do { _ = try FileManager.default.contentsOfDirectory(atPath: url.path) } catch {
            return (0, isPermission(error), true)
        }
        var total: Int64 = 0
        let e = FileManager.default.enumerator(at: url, includingPropertiesForKeys: keys, options: [],
                                               errorHandler: { _, _ in true })
        while let f = e?.nextObject() as? URL {
            guard let v = try? f.resourceValues(forKeys: Set(keys)), v.isRegularFile == true else { continue }
            total += Int64(v.totalFileAllocatedSize ?? v.fileAllocatedSize ?? 0)
        }
        return (total, false, true)
    }

    static func isPermission(_ error: Error) -> Bool {
        let e = error as NSError
        if e.domain == NSCocoaErrorDomain && (e.code == NSFileReadNoPermissionError) { return true }
        if let u = e.userInfo[NSUnderlyingErrorKey] as? NSError, u.domain == NSPOSIXErrorDomain,
           u.code == Int(EPERM) || u.code == Int(EACCES) { return true }
        return false
    }

    static func folderItem(_ id: String, _ title: String, _ symbol: String, _ color: Color,
                           what: String, will: String, paths: [URL]) -> SpaceItem {
        var item = SpaceItem(id: id, title: title, symbol: symbol, color: color, what: what, will: will)
        var anyExists = false
        for p in paths {
            let r = folderSize(p)
            item.size += r.size
            if r.denied { item.needsAccess = true }
            if r.exists { anyExists = true; item.reveal.append(p) }
        }
        item.missing = !anyExists
        return item
    }

    static func oldDownloads() -> SpaceItem {
        let dir = Cleaner.root("downloads")
        var item = SpaceItem(id: "downloads", title: L("Old downloads"), symbol: "arrow.down.circle", color: Palette.blue,
                             what: L("Files in Downloads that arrived more than 90 days ago. Installers and things you already used often stay there."),
                             will: L("It will move the ones you choose to the Trash. You pick them one by one."))
        item.reveal = [dir]
        let k: [URLResourceKey] = [.addedToDirectoryDateKey, .contentModificationDateKey]
        let list: [URL]
        do {
            list = try FileManager.default.contentsOfDirectory(at: dir, includingPropertiesForKeys: k, options: [.skipsHiddenFiles])
        } catch {
            item.needsAccess = isPermission(error)
            item.missing = !item.needsAccess
            return item
        }
        let cutoff = Date().addingTimeInterval(-Cleaner.downloadsAge)
        var n = 0
        for u in list {
            guard let d = Cleaner.arrived(u), d < cutoff else { continue }
            item.size += folderSize(u).size
            n += 1
        }
        item.detail = n == 1 ? L("1 item") : L("%d items", n)
        return item
    }

    static func snapshots() -> SpaceItem {
        var item = SpaceItem(id: "snapshots", title: L("Time Machine local snapshots"), symbol: "clock.arrow.circlepath",
                             color: Palette.green,
                             what: L("Copies of your disk that Time Machine keeps on the Mac itself between backups."),
                             will: L("Nothing: macOS deletes them on its own when it needs room. Botiquín only tells you they are there."))
        item.countsAsRecoverable = false
        let out = run("/usr/bin/tmutil", ["listlocalsnapshots", "/"]) ?? ""
        let n = out.split(separator: "\n").filter { $0.contains("com.apple") }.count
        item.missing = n == 0
        item.detail = n == 1 ? L("1 snapshot · macOS doesn't say its size") : L("%d snapshots · macOS doesn't say their size", n)
        return item
    }

    /// Files of 1 GB or more in the home folder (Library left out), biggest first.
    static func bigFiles(limit: Int = 20) -> (files: [BigFile], denied: Bool) {
        let skip: Set<String> = ["Library", ".Trash"]
        var found: [BigFile] = []
        var denied = false
        let top = (try? FileManager.default.contentsOfDirectory(at: home, includingPropertiesForKeys: nil, options: [.skipsHiddenFiles])) ?? []
        for dir in top where !skip.contains(dir.lastPathComponent) {
            let e = FileManager.default.enumerator(at: dir, includingPropertiesForKeys: keys, options: [.skipsHiddenFiles],
                                                   errorHandler: { _, err in
                                                       if isPermission(err) { denied = true }
                                                       return true
                                                   })
            if e == nil { continue }
            if let v = try? dir.resourceValues(forKeys: Set(keys)), v.isRegularFile == true {
                let s = Int64(v.totalFileAllocatedSize ?? v.fileAllocatedSize ?? 0)
                if s >= 1_000_000_000 { found.append(BigFile(url: dir, size: s, date: v.contentModificationDate)) }
                continue
            }
            while let f = e?.nextObject() as? URL {
                guard let v = try? f.resourceValues(forKeys: Set(keys)), v.isRegularFile == true else { continue }
                let s = Int64(v.totalFileAllocatedSize ?? v.fileAllocatedSize ?? 0)
                if s >= 1_000_000_000 { found.append(BigFile(url: f, size: s, date: v.contentModificationDate)) }
            }
        }
        return (Array(found.sorted { $0.size > $1.size }.prefix(limit)), denied)
    }

    static func categories() -> [SpaceItem] {
        let lib = home.appendingPathComponent("Library")
        var list: [SpaceItem] = [
            folderItem("trash", L("Trash"), "trash", Palette.gray,
                       what: L("Files you already threw away. They still take up room until the Trash is emptied."),
                       will: L("It will empty the Trash, after asking you."),
                       paths: [Cleaner.root("trash")]),
            oldDownloads(),
            folderItem("caches", L("App caches"), "shippingbox", Palette.purple,
                       what: L("Temporary copies apps keep to go faster. Apps make them again when they need them."),
                       will: L("You choose which ones and they go to the Trash, after asking you. Open apps are left unticked. Some apps may be a bit slower the first time."),
                       paths: [Cleaner.root("caches")]),
            folderItem("logs", L("Logs"), "doc.text", Palette.teal,
                       what: L("Notes apps write about what they do. Useful only when something fails."),
                       will: L("You choose which ones and they go to the Trash, after asking you."),
                       paths: [Cleaner.root("logs")]),
            folderItem("mobile", L("iPhone and iPad backups"), "iphone", Palette.indigo,
                       what: L("Copies of your iPhone or iPad made on this Mac. If you use iCloud backup you may not need them."),
                       will: L("It will move the ones you choose to the Trash. You pick them one by one."),
                       paths: [lib.appendingPathComponent("Application Support/MobileSync/Backup")]),
            folderItem("xcode", L("Xcode leftovers"), "hammer", Palette.orange,
                       what: L("Build files, archives and simulators from Xcode, Apple's tool for making apps."),
                       will: L("It will move build files to the Trash. Archives and simulators only if you choose them."),
                       paths: [lib.appendingPathComponent("Developer/Xcode/DerivedData"),
                               lib.appendingPathComponent("Developer/Xcode/Archives"),
                               lib.appendingPathComponent("Developer/CoreSimulator/Devices")]),
            snapshots(),
        ]
        for i in list.indices where list[i].id != "downloads" && list[i].id != "snapshots" && list[i].detail.isEmpty {
            list[i].detail = list[i].needsAccess ? "" : (list[i].missing ? L("Not on this Mac") : "")
        }
        return list
    }
}

@MainActor
final class SpaceModel: ObservableObject {
    @Published var items: [SpaceItem] = []
    @Published var bigFiles: [BigFile] = []
    @Published var bigDenied = false
    @Published var scanningBig = false
    @Published var loading = false
    @Published var open: Set<String> = []     // rows showing "What is it / What it will do"

    var recoverable: Int64 { items.filter { $0.countsAsRecoverable }.reduce(0) { $0 + $1.size } }

    func refresh() {
        guard !loading else { return }
        loading = true
        scanningBig = true
        Task.detached(priority: .userInitiated) {
            let c = SpaceScanner.categories()
            await MainActor.run { self.items = c; self.loading = false }
            let b = SpaceScanner.bigFiles()
            await MainActor.run { self.bigFiles = b.files; self.bigDenied = b.denied; self.scanningBig = false }
        }
    }

    func toggle(_ id: String) { if open.contains(id) { open.remove(id) } else { open.insert(id) } }

    // MARK: Cleaning caches and logs (only when the user presses the button)

    @Published var cleanOpen: String? = nil            // "caches" or "logs" while its list is shown
    @Published var cleanEntries: [CleanEntry] = []
    @Published var cleanChecked: Set<String> = []
    @Published var cleanLoading = false
    @Published var cleanAsking = false
    @Published var cleanResult: [String: (moved: Int64, count: Int, skipped: [Skipped])] = [:]

    func showClean(_ kind: String) {
        cleanAsking = false
        if cleanOpen == kind { cleanOpen = nil; return }
        cleanOpen = kind
        cleanEntries = []
        cleanLoading = true
        Task.detached(priority: .userInitiated) {
            let list = Cleaner.entries(kind)
            await MainActor.run {
                self.cleanEntries = list
                switch kind {
                case "downloads": self.cleanChecked = []          // your own files: you tick them yourself
                case "trash": self.cleanChecked = Set(list.map(\.id))
                default: self.cleanChecked = Set(list.filter { !$0.protected && $0.appRunning == nil && $0.size > 0 }.map(\.id))
                }
                self.cleanLoading = false
            }
        }
    }

    var cleanSelection: [CleanEntry] { cleanEntries.filter { cleanChecked.contains($0.id) && !$0.protected } }

    func checkAll(_ on: Bool) {
        cleanAsking = false
        cleanChecked = on ? Set(cleanEntries.filter { !$0.protected }.map(\.id)) : []
    }

    @Published var emptying = false

    func runEmptyTrash() {
        cleanAsking = false
        emptying = true
        Task.detached(priority: .userInitiated) {
            let r = Cleaner.emptyTrash()
            await MainActor.run {
                self.cleanResult["trash"] = (r.freed, r.count, r.skipped)
                self.emptying = false
                self.cleanOpen = nil
                self.loading = false
                self.refresh()
            }
        }
    }

    func checkToggle(_ id: String) {
        cleanAsking = false
        if cleanChecked.contains(id) { cleanChecked.remove(id) } else { cleanChecked.insert(id) }
    }

    func runClean() {
        guard let kind = cleanOpen else { return }
        let sel = cleanSelection
        cleanAsking = false
        guard !sel.isEmpty else { return }
        let r = Cleaner.trash(sel, kind: kind)
        cleanResult[kind] = r
        cleanOpen = nil
        loading = false
        refresh()
    }
}

// MARK: - Page

struct SpaceView: View {
    @StateObject private var model = SpaceModel()

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack(alignment: .firstTextBaseline) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(L("Free up space")).font(.system(size: 26, weight: .heavy))
                    Text(subtitle).font(.system(size: 13)).foregroundColor(Palette.sub)
                }
                Spacer()
                PillButton(title: L("Check again")) { model.refresh() }
                    .frame(width: 170).disabled(model.loading)
            }
            Text(L("Nothing is deleted: what you choose to clean goes to the Trash, and you can take it back out."))
                .font(.system(size: 12)).foregroundColor(Palette.sub)

            ForEach(model.items) { item in SpaceRow(item: item, model: model) }

            Text(L("Big files in your folder")).font(.system(size: 15, weight: .bold)).padding(.top, 6)
            Card {
                VStack(alignment: .leading, spacing: 10) {
                    if model.scanningBig {
                        HStack(spacing: 8) { ProgressView().controlSize(.small); Text(L("Looking for files of 1 GB or more…")) }
                            .font(.system(size: 12)).foregroundColor(Palette.sub)
                    } else if model.bigFiles.isEmpty {
                        Text(L("No files of 1 GB or more outside Library.")).font(.system(size: 12)).foregroundColor(Palette.sub)
                    }
                    ForEach(model.bigFiles) { BigFileLine(file: $0) }
                    if model.bigDenied {
                        Text(L("Some folders could not be read. Give Botiquín Full Disk Access to see everything."))
                            .font(.system(size: 12)).foregroundColor(Palette.pillText(.warn))
                    }
                    Text(L("These are your own files: Botiquín will never suggest deleting them, only show where they are."))
                        .font(.system(size: 12)).foregroundColor(Palette.sub)
                }
            }
        }
        .onAppear { model.refresh() }
    }

    private var subtitle: String {
        if model.loading { return L("Measuring…") }
        let v = try? URL(fileURLWithPath: "/").resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey])
        let free = v?.volumeAvailableCapacityForImportantUsage ?? 0
        return L("Free now: %@ · Could be recovered: about %@", bytesText(free), bytesText(model.recoverable))
    }
}

struct SpaceRow: View {
    let item: SpaceItem
    @ObservedObject var model: SpaceModel

    var body: some View {
        Card {
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 12) {
                    IconTile(symbol: item.symbol, color: item.missing ? Palette.gray : item.color, size: 34)
                    VStack(alignment: .leading, spacing: 3) {
                        Text(item.title).font(.system(size: 14, weight: .bold))
                        Text(subtitle).font(.system(size: 12))
                            .foregroundColor(item.needsAccess ? Palette.pillText(.warn) : Palette.sub)
                    }
                    Spacer()
                    if !item.missing && !item.needsAccess && item.countsAsRecoverable {
                        Text(bytesText(item.size)).font(.system(size: 15, weight: .heavy)).monospacedDigit()
                    }
                    SmallButton(symbol: "info.circle", title: nil) { model.toggle(item.id) }
                        .accessibilityLabel(L("What is it"))
                    if !item.reveal.isEmpty {
                        SmallButton(symbol: "folder", title: L("Show in Finder")) {
                            NSWorkspace.shared.activateFileViewerSelecting(item.reveal)
                        }
                    }
                    if item.id == "trash" && !item.missing && !item.needsAccess {
                        SmallButton(symbol: "trash", title: model.cleanOpen == item.id ? L("Close") : L("See and empty")) {
                            model.showClean(item.id)
                        }
                    } else if ["caches", "logs", "downloads"].contains(item.id) && !item.missing && !item.needsAccess {
                        SmallButton(symbol: "checklist", title: model.cleanOpen == item.id ? L("Close") : L("Choose and clean")) {
                            model.showClean(item.id)
                        }
                    } else if item.countsAsRecoverable && !item.missing {
                        SmallButton(symbol: "trash", title: L("Soon (will go to the Trash)"), enabled: false) {}
                    }
                }
                if let r = model.cleanResult[item.id] { CleanResultView(result: r, emptied: item.id == "trash") }
                if model.cleanOpen == item.id { CleanList(model: model) }
                if model.open.contains(item.id) {
                    VStack(alignment: .leading, spacing: 6) {
                        (Text(L("What is it: ")).bold() + Text(item.what))
                        (Text(L("What it will do: ")).bold() + Text(item.will))
                    }
                    .font(.system(size: 12)).foregroundColor(Palette.body)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.leading, 46)
                }
            }
        }
    }

    private var subtitle: String {
        if item.needsAccess { return L("Botiquín needs Full Disk Access to look here.") }
        if item.missing && item.id != "snapshots" { return L("Not on this Mac") }
        if item.missing { return L("None right now") }
        if item.countsAsRecoverable && item.size == 0 { return L("Nothing to recover") }
        return item.detail
    }
}

struct BigFileLine: View {
    let file: BigFile
    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: "doc").foregroundColor(Palette.sub)
            VStack(alignment: .leading, spacing: 2) {
                Text(file.url.lastPathComponent).font(.system(size: 13, weight: .semibold)).lineLimit(1)
                Text(shortPath).font(.system(size: 11)).foregroundColor(Palette.sub).lineLimit(1).truncationMode(.middle)
            }
            Spacer()
            if let d = file.date {
                Text(d.formatted(date: .abbreviated, time: .omitted)).font(.system(size: 12)).foregroundColor(Palette.sub)
            }
            Text(bytesText(file.size)).font(.system(size: 13, weight: .bold)).monospacedDigit().frame(width: 80, alignment: .trailing)
            SmallButton(symbol: "folder", title: nil) { NSWorkspace.shared.activateFileViewerSelecting([file.url]) }
                .accessibilityLabel(L("Show in Finder"))
        }
    }

    private var shortPath: String {
        let p = file.url.deletingLastPathComponent().path
        let h = SpaceScanner.home.path
        return p.hasPrefix(h) ? "~" + p.dropFirst(h.count) : p
    }
}

struct SmallButton: View {
    let symbol: String
    let title: String?
    var enabled = true
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 5) {
                Image(systemName: symbol)
                if let t = title { Text(t).lineLimit(1) }
            }
            .font(.system(size: 11.5, weight: .semibold))
            .foregroundColor(enabled ? Palette.text : Palette.sub.opacity(0.6))
            .padding(.horizontal, title == nil ? 8 : 10).frame(height: 26)
            .background(Capsule().fill(Palette.selected.opacity(enabled ? 1 : 0.5)))
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
    }
}

struct CleanList: View {
    @ObservedObject var model: SpaceModel

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Rectangle().fill(Palette.line).frame(height: 1)
            if model.cleanLoading {
                HStack(spacing: 8) { ProgressView().controlSize(.small); Text(L("Measuring…")) }
                    .font(.system(size: 12)).foregroundColor(Palette.sub)
            }
            if !model.cleanLoading && model.cleanEntries.isEmpty {
                Text(isDownloads ? L("No downloads older than 90 days.") : L("Nothing here right now."))
                    .font(.system(size: 12)).foregroundColor(Palette.sub)
            }
            if isDownloads && !model.cleanEntries.isEmpty {
                HStack {
                    Text(L("Your own files: none are ticked. Tick the ones you no longer need."))
                        .font(.system(size: 11.5)).foregroundColor(Palette.sub)
                    Spacer()
                    SmallButton(symbol: "checklist", title: model.cleanChecked.isEmpty ? L("Tick all") : L("Untick all")) {
                        model.checkAll(model.cleanChecked.isEmpty)
                    }
                }
            }
            if isTrash && !model.cleanEntries.isEmpty {
                Text(L("This is what is in the Trash now. Emptying it deletes all of it for good."))
                    .font(.system(size: 11.5)).foregroundColor(Palette.sub)
            }
            ForEach(isTrash ? Array(model.cleanEntries.prefix(40)) : model.cleanEntries) { e in
                HStack(spacing: 10) {
                    if isTrash {
                        Image(systemName: "doc").font(.system(size: 13)).foregroundColor(Palette.sub).frame(width: 15)
                    } else {
                    Button { model.checkToggle(e.id) } label: {
                        Image(systemName: model.cleanChecked.contains(e.id) && !e.protected ? "checkmark.square.fill" : "square")
                            .font(.system(size: 15))
                            .foregroundColor(e.protected ? Palette.sub.opacity(0.4) : Palette.blue)
                    }
                    .buttonStyle(.plain).disabled(e.protected)
                    }
                    VStack(alignment: .leading, spacing: 1) {
                        Text(e.url.lastPathComponent).font(.system(size: 12.5, weight: .semibold)).lineLimit(1)
                        if e.protected {
                            Text(L("Belongs to macOS: left alone.")).font(.system(size: 11)).foregroundColor(Palette.sub)
                        } else if let app = e.appRunning {
                            Text(L("%@ is open: close the app first.", app)).font(.system(size: 11))
                                .foregroundColor(Palette.pillText(.warn))
                        } else if isDownloads, let d = e.date {
                            Text(L("Arrived %@", d.formatted(date: .abbreviated, time: .omitted)))
                                .font(.system(size: 11)).foregroundColor(Palette.sub)
                        }
                    }
                    Spacer()
                    Text(bytesText(e.size)).font(.system(size: 12)).foregroundColor(Palette.sub).monospacedDigit()
                }
            }
            if isTrash && model.cleanEntries.count > 40 {
                Text(L("…and %d more.", model.cleanEntries.count - 40)).font(.system(size: 11.5)).foregroundColor(Palette.sub)
            }
            if model.emptying {
                HStack(spacing: 8) { ProgressView().controlSize(.small); Text(L("Emptying the Trash…")) }
                    .font(.system(size: 12)).foregroundColor(Palette.sub)
            } else if isTrash && !model.cleanLoading && !model.cleanEntries.isEmpty {
                let total = model.cleanEntries.reduce(0) { $0 + $1.size }
                HStack {
                    Text(L("%d items · %@", model.cleanEntries.count, bytesText(total))).font(.system(size: 12, weight: .semibold))
                    Spacer()
                    if !model.cleanAsking {
                        PillButton(title: L("Empty Trash"), color: Palette.red) { model.cleanAsking = true }.frame(width: 190)
                    }
                }
                .padding(.top, 6)
                if model.cleanAsking {
                    ConfirmStrip(question: L("Empty the Trash?"),
                                 detail: L("%d items, %@, will be deleted for good. This cannot be undone.",
                                           model.cleanEntries.count, bytesText(total)),
                                 action: L("Empty Trash"),
                                 cancel: { model.cleanAsking = false },
                                 confirm: { model.runEmptyTrash() })
                }
            } else if !model.cleanLoading && !isTrash && !model.cleanEntries.isEmpty {
                HStack {
                    let sel = model.cleanSelection
                    Text(L("%d chosen · %@", sel.count, bytesText(sel.reduce(0) { $0 + $1.size })))
                        .font(.system(size: 12, weight: .semibold))
                    Spacer()
                    if !model.cleanAsking {
                        PillButton(title: L("Move to Trash"), color: Palette.red) { model.cleanAsking = true }
                            .frame(width: 190).disabled(sel.isEmpty)
                    }
                }
                .padding(.top, 6)
                if model.cleanAsking {
                    ConfirmStrip(question: Cleaner.question(count: model.cleanSelection.count, kind: model.cleanOpen ?? ""),
                                 detail: Cleaner.questionDetail(total: model.cleanSelection.reduce(0) { $0 + $1.size }),
                                 action: L("Move to Trash"),
                                 cancel: { model.cleanAsking = false },
                                 confirm: { model.runClean() })
                }
            }
        }
        .padding(.leading, 46)
    }

    private var isTrash: Bool { model.cleanOpen == "trash" }
    private var isDownloads: Bool { model.cleanOpen == "downloads" }
}

struct CleanResultView: View {
    let result: (moved: Int64, count: Int, skipped: [Skipped])
    var emptied = false

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(emptied ? L("Trash emptied: %@ freed.", bytesText(result.moved))
                             : L("Moved to the Trash: %@. Empty the Trash to free the space.", bytesText(result.moved)))
                    .font(.system(size: 12.5, weight: .semibold)).foregroundColor(Palette.pillText(.ok))
                Spacer()
                if !emptied { SmallButton(symbol: "trash", title: L("Open the Trash")) { Cleaner.openTrash() } }
            }
            ForEach(result.skipped) { s in
                Text(L("Skipped %@: %@", s.name, s.reason)).font(.system(size: 11.5)).foregroundColor(Palette.sub)
            }
        }
        .padding(10)
        .background(RoundedRectangle(cornerRadius: 10).fill(Palette.pillBackground(.ok).opacity(0.5)))
        .padding(.leading, 46)
    }
}

/// Asks in the page itself before something is changed. Nothing happens until the red button is clicked.
struct ConfirmStrip: View {
    let question: String
    let detail: String
    let action: String
    let cancel: () -> Void
    let confirm: () -> Void

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: "questionmark.circle.fill").font(.system(size: 18)).foregroundColor(Palette.orange)
            VStack(alignment: .leading, spacing: 2) {
                Text(question).font(.system(size: 13, weight: .bold))
                Text(detail).font(.system(size: 12)).foregroundColor(Palette.body)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 8)
            PillButton(title: L("Cancel"), color: Palette.selected, textColor: Palette.text, action: cancel).frame(width: 120)
            PillButton(title: action, color: Palette.red, action: confirm).frame(width: 170)
        }
        .padding(12)
        .background(RoundedRectangle(cornerRadius: 12).fill(Palette.pillBackground(.warn).opacity(0.6)))
    }
}
