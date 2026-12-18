import SwiftUI

// MARK: - What the Disks page reads (read-only, nothing is changed)

struct Volume: Identifiable {
    let id: String          // mount path
    let name: String
    let fileSystem: String
    let total: Int64
    let free: Int64
}

struct PhysicalDisk: Identifiable {
    let id: String          // "disk0"
    let name: String
    let isInternal: Bool
    let bus: String
    let solid: Bool?
    let size: Int64
    let smart: String
    var volumes: [Volume] = []
    var inPromise = false   // a disk shown through a Promise Pegasus controller
    var readFailed = false  // macOS listed it but could not answer questions about it
    var smartData: SMARTData? = nil
    var worseSince: String? = nil

    /// Promise presents its own RAID sets to macOS as one disk named after the box ("Pegasus R6").
    var isPromiseRAID: Bool { name.lowercased().hasPrefix("pegasus") || name.lowercased().hasPrefix("promise") }

    var health: Status {
        if let w = smartData?.criticalWarning, w != 0 { return .bad }
        switch smart {
        case "Verified": return .ok
        case "Failing": return .bad
        default: return smartData != nil ? .ok : .unknown
        }
    }
}

/// An external disk seen in the last days that is not here now.
struct MissingDisk: Identifiable {
    let id: String
    let name: String
    let lastSeen: String
}

enum DiskReader {
    /// Physical disks with their mounted volumes, plus network volumes apart.
    static func read() -> (disks: [PhysicalDisk], network: [Volume], missing: [MissingDisk]) {
        let list = runPlist("/usr/sbin/diskutil", ["list", "-plist", "physical"]) ?? [:]
        let entries = list["AllDisksAndPartitions"] as? [[String: Any]] ?? []
        var disks: [PhysicalDisk] = entries.compactMap { e in
            guard let id = e["DeviceIdentifier"] as? String else { return nil }
            let info = runPlist("/usr/sbin/diskutil", ["info", "-plist", id]) ?? [:]
            var d = PhysicalDisk(
                id: id,
                name: (info["MediaName"] as? String).flatMap { $0.isEmpty ? nil : $0 } ?? id,
                isInternal: info["Internal"] as? Bool ?? false,
                bus: info["BusProtocol"] as? String ?? "",
                solid: info["SolidState"] as? Bool,
                size: (info["TotalSize"] as? NSNumber)?.int64Value ?? (e["Size"] as? NSNumber)?.int64Value ?? 0,
                smart: info["SMARTStatus"] as? String ?? "")
            d.readFailed = info.isEmpty
            d.smartData = SMARTReader.read(id)
            return d
        }

        var network: [Volume] = []
        let keys: [URLResourceKey] = [.volumeNameKey, .volumeIsLocalKey, .volumeTotalCapacityKey,
                                      .volumeAvailableCapacityKey, .volumeAvailableCapacityForImportantUsageKey]
        let urls = FileManager.default.mountedVolumeURLs(includingResourceValuesForKeys: keys,
                                                         options: [.skipHiddenVolumes]) ?? []
        for url in urls {
            guard let v = try? url.resourceValues(forKeys: Set(keys)) else { continue }
            let total = Int64(v.volumeTotalCapacity ?? 0)
            let free = v.volumeAvailableCapacityForImportantUsage.map { $0 > 0 ? $0 : Int64(v.volumeAvailableCapacity ?? 0) }
                ?? Int64(v.volumeAvailableCapacity ?? 0)
            if v.volumeIsLocal == false {
                network.append(Volume(id: url.path, name: v.volumeName ?? url.lastPathComponent,
                                      fileSystem: fsType(url.path).uppercased(), total: total, free: free))
                continue
            }
            let info = runPlist("/usr/sbin/diskutil", ["info", "-plist", url.path]) ?? [:]
            let stores = info["APFSPhysicalStores"] as? [[String: Any]]
            let store = stores?.first?["APFSPhysicalStore"] as? String ?? info["ParentWholeDisk"] as? String ?? ""
            let whole = wholeDisk(store)
            guard let i = disks.firstIndex(where: { $0.id == whole }) else { continue }
            disks[i].volumes.append(Volume(
                id: url.path,
                name: info["VolumeName"] as? String ?? v.volumeName ?? url.lastPathComponent,
                fileSystem: info["FilesystemName"] as? String ?? fsType(url.path).uppercased(),
                total: total, free: free))
        }
        // Disks behind a Promise Pegasus all come in over its SAS controller.
        if disks.contains(where: { $0.isPromiseRAID }) {
            for i in disks.indices where disks[i].bus == "SAS" { disks[i].inPromise = true }
        }
        // Built-in disk first, then the rest as macOS numbers them.
        disks.sort { ($0.isInternal ? 0 : 1, $0.id.count, $0.id) < ($1.isInternal ? 0 : 1, $1.id.count, $1.id) }

        // Today's reading goes into the local history; compare with earlier days.
        var history = HistoryStore.load()
        let today = HistoryStore.dayFormat.string(from: Date())
        var seen = Set<String>()
        for i in disks.indices where !disks[i].readFailed {
            let d = disks[i]
            let key = SMARTReader.serial(d.id) ?? "\(d.name)-\(d.size)"
            seen.insert(key)
            HistoryStore.record(key, name: d.name, isInternal: d.isInternal, solid: d.solid,
                                entry: HistoryEntry(day: today, smart: d.smart, life: d.smartData?.life,
                                                    mediaErrors: d.smartData?.mediaErrors),
                                into: &history)
            if let item = history[key] { disks[i].worseSince = HistoryStore.worseSince(item) }
        }
        HistoryStore.save(history)
        let recent = Calendar.current.date(byAdding: .day, value: -3, to: Date()).map { HistoryStore.dayFormat.string(from: $0) } ?? today
        let missing = history.filter { !seen.contains($0.key) && !$0.value.isInternal && $0.value.lastSeen >= recent }
            .map { MissingDisk(id: $0.key, name: $0.value.name, lastSeen: $0.value.lastSeen) }
            .sorted { $0.name < $1.name }
        return (disks, network, missing)
    }

    /// "disk0s2" → "disk0"
    static func wholeDisk(_ id: String) -> String {
        guard let r = id.range(of: #"^disk\d+"#, options: .regularExpression) else { return id }
        return String(id[r])
    }

    static func fsType(_ path: String) -> String {
        var s = statfs()
        guard statfs(path, &s) == 0 else { return "" }
        return withUnsafePointer(to: &s.f_fstypename) {
            String(cString: UnsafeRawPointer($0).assumingMemoryBound(to: CChar.self))
        }
    }
}

@MainActor
final class DisksModel: ObservableObject {
    @Published var disks: [PhysicalDisk] = []
    @Published var network: [Volume] = []
    @Published var missing: [MissingDisk] = []
    @Published var loading = false
    @Published var loaded = false

    func refresh() {
        guard !loading else { return }
        loading = true
        Task.detached(priority: .userInitiated) {
            let r = DiskReader.read()
            await MainActor.run {
                self.disks = r.disks
                self.network = r.network
                self.missing = r.missing
                self.loading = false
                self.loaded = true
            }
        }
    }
}

// MARK: - Page

struct DisksView: View {
    @StateObject private var model = DisksModel()

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack(alignment: .firstTextBaseline) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(L("Disks")).font(.system(size: 26, weight: .heavy))
                    Text(subtitle).font(.system(size: 13)).foregroundColor(Palette.sub)
                }
                Spacer()
                PillButton(title: L("Check again")) { model.refresh() }
                    .frame(width: 170)
                    .disabled(model.loading)
            }

            ForEach(model.disks) { DiskRow(disk: $0) }

            ForEach(model.missing) { m in
                Card {
                    HStack(alignment: .top, spacing: 12) {
                        IconTile(symbol: "externaldrive.badge.xmark", color: Palette.gray, size: 36)
                        VStack(alignment: .leading, spacing: 3) {
                            Text(m.name).font(.system(size: 15, weight: .bold)).lineLimit(1)
                            Text(L("Not connected now. Last seen on %@.", dayText(m.lastSeen)))
                                .font(.system(size: 12)).foregroundColor(Palette.sub)
                            Text(L("If it should be here, check the cable or the enclosure."))
                                .font(.system(size: 12)).foregroundColor(Palette.sub)
                        }
                        Spacer()
                    }
                }
            }

            if !model.network.isEmpty {
                Text(L("On the network")).font(.system(size: 15, weight: .bold)).padding(.top, 6)
                Card {
                    VStack(alignment: .leading, spacing: 12) {
                        ForEach(model.network) { VolumeLine(volume: $0, symbol: "network") }
                        Text(L("The health of these disks is checked on the server itself."))
                            .font(.system(size: 12)).foregroundColor(Palette.sub)
                    }
                }
            }
        }
        .onAppear { model.refresh() }
    }

    private var subtitle: String {
        if !model.loaded { return L("Reading the disks…") }
        return model.disks.count == 1 ? L("1 disk connected") : L("%d disks connected", model.disks.count)
    }
}

struct DiskRow: View {
    let disk: PhysicalDisk

    var body: some View {
        Card {
            VStack(alignment: .leading, spacing: 14) {
                HStack(spacing: 12) {
                    IconTile(symbol: disk.isInternal ? "internaldrive" : "externaldrive",
                             color: disk.isInternal ? Palette.orange : Palette.blue, size: 36)
                    VStack(alignment: .leading, spacing: 3) {
                        Text(disk.name).font(.system(size: 15, weight: .bold)).lineLimit(1)
                        Text(facts).font(.system(size: 12)).foregroundColor(Palette.sub).lineLimit(1)
                    }
                    Spacer()
                    StatusPill(status: disk.health)
                }
                HStack(alignment: .top, spacing: 8) {
                    Image(systemName: "heart.text.square").foregroundColor(Palette.dot(disk.health))
                    VStack(alignment: .leading, spacing: 2) {
                        Text(healthTitle).font(.system(size: 13, weight: .semibold))
                        Text(healthDetail).font(.system(size: 12)).foregroundColor(Palette.sub)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                if let w = disk.worseSince {
                    Label(L("It has got worse since %@.", dayText(w)), systemImage: "arrow.down.right")
                        .font(.system(size: 12.5, weight: .semibold))
                        .foregroundColor(Palette.pillText(.warn))
                        .padding(.horizontal, 10).frame(height: 26)
                        .background(Capsule().fill(Palette.pillBackground(.warn)))
                }
                if let d = disk.smartData { SMARTLine(data: d) }
                if !disk.volumes.isEmpty && !disk.readFailed { SpeedLine(disk: disk) }
                if disk.volumes.isEmpty {
                    Text(L("No volumes in use on this disk.")).font(.system(size: 12)).foregroundColor(Palette.sub)
                } else {
                    Rectangle().fill(Palette.line).frame(height: 1)
                    ForEach(disk.volumes) { VolumeLine(volume: $0, symbol: "folder") }
                }
            }
        }
    }

    private var facts: String {
        var parts = [disk.isInternal ? L("Internal") : L("External")]
        if disk.inPromise { parts.append("Promise Pegasus") } else if !disk.bus.isEmpty { parts.append(busName(disk.bus)) }
        if disk.isPromiseRAID { parts.append(L("RAID set")) }
        if let s = disk.solid { parts.append(s ? L("SSD") : L("Hard disk")) }
        if disk.size > 0 { parts.append(bytesText(disk.size)) }
        return parts.joined(separator: " · ")
    }

    private func busName(_ bus: String) -> String {
        switch bus {
        case "PCI-Express": return "NVMe (PCIe)"
        case "Apple Fabric": return L("Apple (built-in)")
        default: return bus
        }
    }

    private var healthTitle: String {
        switch disk.health {
        case .ok: return L("Health: good")
        case .bad: return L("Health: failing")
        default: return L("Can't read the health")
        }
    }

    private var healthDetail: String {
        if disk.readFailed && !disk.isInternal {
            return L("macOS lists it but can't read it. Check the cable or the enclosure.")
        }
        switch disk.health {
        case .ok: return L("The disk reports no problems.")
        case .bad: return L("The disk says it is failing. Make a backup now.")
        default:
            if disk.inPromise || disk.isPromiseRAID {
                return L("macOS can't read the health of the disks inside a Promise Pegasus. Look in Promise Utility.")
            }
            return disk.bus == "USB"
                ? L("Over USB, macOS can't read a disk's health (SMART) without an extra driver.")
                : L("This disk does not report its health to macOS.")
        }
    }
}

struct VolumeLine: View {
    let volume: Volume
    let symbol: String

    var body: some View {
        let used = max(volume.total - volume.free, 0)
        let pct = volume.total > 0 ? Double(used) / Double(volume.total) : 0
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 8) {
                Image(systemName: symbol).foregroundColor(Palette.sub)
                Text(volume.name).font(.system(size: 13, weight: .semibold)).lineLimit(1)
                if !volume.fileSystem.isEmpty {
                    Text(volume.fileSystem).font(.system(size: 11, weight: .semibold)).foregroundColor(Palette.sub)
                        .padding(.horizontal, 6).frame(height: 18)
                        .background(Capsule().fill(Palette.selected))
                }
                Spacer()
                Text(volume.total > 0
                     ? L("%@ used · %@ free of %@", bytesText(used), bytesText(volume.free), bytesText(volume.total))
                     : L("Could not read the size."))
                    .font(.system(size: 12)).foregroundColor(Palette.sub).monospacedDigit()
            }
            GeometryReader { g in
                ZStack(alignment: .leading) {
                    Capsule().fill(Palette.track)
                    Capsule().fill(pct > 0.9 ? Palette.orange : Palette.blue)
                        .frame(width: g.size.width * CGFloat(min(max(pct, 0), 1)))
                }
            }
            .frame(height: 6)
        }
    }
}

/// The SSD's own report: life left kept apart from health, as in the design.
struct SMARTLine: View {
    let data: SMARTData

    var body: some View {
        HStack(spacing: 8) {
            if let life = data.life {
                fact(L("Life left %d %%", life), color: life < 10 ? Palette.red : (life < 30 ? Palette.orange : Palette.green))
            }
            if let t = data.temperature { fact(L("%d °C", t)) }
            if let h = data.powerOnHours { fact(L("%@ hours on", grouped(h))) }
            if let w = data.written, w < Int64.max { fact(L("%@ written", bytesText(w))) }
            if let e = data.mediaErrors {
                fact(e == 0 ? L("No media errors") : L("%@ media errors", grouped(Int(e))),
                     color: e == 0 ? nil : Palette.orange)
            }
            Spacer(minLength: 0)
        }
    }

    private func fact(_ text: String, color: Color? = nil) -> some View {
        HStack(spacing: 5) {
            if let c = color { Circle().fill(c).frame(width: 7, height: 7) }
            Text(text).font(.system(size: 12, weight: .semibold)).lineLimit(1)
        }
        .padding(.horizontal, 10).frame(height: 24)
        .background(Capsule().fill(Palette.selected))
    }

    private func grouped(_ n: Int) -> String {
        let f = NumberFormatter()
        f.numberStyle = .decimal
        return f.string(from: NSNumber(value: n)) ?? "\(n)"
    }
}

/// "2026-12-03" → "3 dic 2026" in the Mac's language.
func dayText(_ day: String) -> String {
    guard let d = HistoryStore.dayFormat.date(from: day) else { return day }
    let f = DateFormatter()
    f.dateStyle = .medium
    f.timeStyle = .none
    return f.string(from: d)
}
