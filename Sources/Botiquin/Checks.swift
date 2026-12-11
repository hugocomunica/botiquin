import Foundation
import IOKit

enum Status: Int, Comparable {
    case ok = 0, unknown = 1, warn = 2, bad = 3
    static func < (a: Status, b: Status) -> Bool { a.rawValue < b.rawValue }

    var label: String {
        switch self {
        case .ok: return L("Good")
        case .warn: return L("Look")
        case .bad: return L("Attention")
        case .unknown: return L("Unknown")
        }
    }
}

enum Area: String, CaseIterable {
    case disk, space, battery, speed, startup, security, backup
}

/// One result of the diagnosis, in plain words.
struct Check: Identifiable {
    var id: Area { area }
    let area: Area
    let status: Status
    let title: String       // short headline: "18 GB free"
    let detail: String      // one sentence for people who know nothing about Macs
    var value: Double? = nil // 0...100 for the rings, when it makes sense
}

/// Everything the diagnosis reads. All of it is read-only and stays on this Mac.
enum Diagnosis {
    static func runAll() -> [Check] {
        var list = [disk(), space()]
        if let b = battery() { list.append(b) }
        list += [speed(), startup(), security(), backup()]
        return list
    }

    // MARK: Disk health (SMART, as macOS reports it)

    static func disk() -> Check {
        let info = runPlist("/usr/sbin/diskutil", ["info", "-plist", "/"]) ?? [:]
        let smart = info["SMARTStatus"] as? String ?? ""
        let solid = info["SolidState"] as? Bool ?? false
        let kind = solid ? L("SSD") : L("Hard disk")
        switch smart {
        case "Verified":
            return Check(area: .disk, status: .ok, title: L("%@ healthy", kind),
                         detail: L("The disk reports no problems."))
        case "Failing":
            return Check(area: .disk, status: .bad, title: L("%@ failing", kind),
                         detail: L("The disk says it is failing. Make a backup now."))
        default:
            return Check(area: .disk, status: .unknown, title: L("No health data"),
                         detail: L("This disk does not report its health to macOS."))
        }
    }

    // MARK: Free space

    static func space() -> Check {
        let keys: Set<URLResourceKey> = [.volumeAvailableCapacityForImportantUsageKey, .volumeTotalCapacityKey]
        let v = try? URL(fileURLWithPath: "/").resourceValues(forKeys: keys)
        let free = v?.volumeAvailableCapacityForImportantUsage ?? 0
        let total = Int64(v?.volumeTotalCapacity ?? 0)
        guard total > 0 else {
            return Check(area: .space, status: .unknown, title: L("Unknown"), detail: L("Could not read the disk size."))
        }
        let usedPct = 100 * Double(total - free) / Double(total)
        let gb = Double(free) / 1_000_000_000
        let status: Status = gb < 10 ? .bad : (gb < 20 || usedPct > 90 ? .warn : .ok)
        let detail = status == .ok ? L("There is enough room.")
            : L("With little free space the Mac can slow down and updates can fail.")
        return Check(area: .space, status: status, title: L("%@ free", bytesText(free)), detail: detail, value: usedPct)
    }

    // MARK: Battery (laptops only)

    static func battery() -> Check? {
        let service = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("AppleSmartBattery"))
        guard service != 0 else { return nil }
        defer { IOObjectRelease(service) }
        func prop(_ k: String) -> Int? {
            (IORegistryEntryCreateCFProperty(service, k as CFString, kCFAllocatorDefault, 0)?
                .takeRetainedValue() as? NSNumber)?.intValue
        }
        guard let design = prop("DesignCapacity"), design > 0 else { return nil }
        // Apple silicon reports MaxCapacity as a percentage; the real value is AppleRawMaxCapacity.
        let maxCap = prop("AppleRawMaxCapacity") ?? prop("MaxCapacity") ?? 0
        let health = min(100, 100 * Double(maxCap) / Double(design))
        let cycles = prop("CycleCount") ?? 0
        let status: Status = health < 70 ? .bad : (health < 80 ? .warn : .ok)
        let detail = status == .ok ? L("%d charge cycles. It is in good shape.", cycles)
            : L("%d charge cycles. It holds less charge than when new.", cycles)
        return Check(area: .battery, status: status, title: L("%d%% capacity", Int(health.rounded())),
                     detail: detail, value: health)
    }

    // MARK: Speed (memory pressure and load, like Activity Monitor)

    static func speed() -> Check {
        var level: Int32 = 1
        var size = MemoryLayout<Int32>.size
        sysctlbyname("kern.memorystatus_vm_pressure_level", &level, &size, nil, 0)
        var load = [Double](repeating: 0, count: 3)
        getloadavg(&load, 3)
        let cores = Double(ProcessInfo.processInfo.activeProcessorCount)
        let busy = load[1] / max(cores, 1)  // 5-minute average per core
        if level >= 4 {
            return Check(area: .speed, status: .bad, title: L("Out of memory"),
                         detail: L("Too many things open at once. Close some apps."))
        }
        if level == 2 || busy > 1.0 {
            return Check(area: .speed, status: .warn, title: L("Working hard"),
                         detail: L("Something is using a lot of memory or processor."))
        }
        return Check(area: .speed, status: .ok, title: L("Running smoothly"),
                     detail: L("No app is using too much memory or processor."))
    }

    // MARK: Things that start on their own

    /// Launch agents and daemons outside Apple's own. This is also where Mac malware hides.
    static func startupItems() -> [URL] {
        let home = FileManager.default.homeDirectoryForCurrentUser.path
        let dirs = ["\(home)/Library/LaunchAgents", "/Library/LaunchAgents", "/Library/LaunchDaemons"]
        return dirs.flatMap { dir -> [URL] in
            let items = (try? FileManager.default.contentsOfDirectory(atPath: dir)) ?? []
            return items.filter { $0.hasSuffix(".plist") && !$0.hasPrefix("com.apple.") }
                .map { URL(fileURLWithPath: dir).appendingPathComponent($0) }
        }
    }

    static func startup() -> Check {
        let n = startupItems().count
        let status: Status = n > 12 ? .warn : .ok
        return Check(area: .startup, status: status, title: L("%d start on their own", n),
                     detail: status == .ok ? L("A normal amount.")
                         : L("Removing the ones you do not use makes the Mac start faster."))
    }

    // MARK: Security

    /// Reads one on/off setting. nil when the tool says nothing we recognise.
    static func state(_ path: String, _ args: [String], on: [String], off: [String]) -> Bool? {
        guard let out = run(path, args, mergeErrors: true)?.lowercased(), !out.isEmpty else { return nil }
        if off.contains(where: out.contains) { return false }
        if on.contains(where: out.contains) { return true }
        return nil
    }

    static func security() -> Check {
        let fileVault = state("/usr/bin/fdesetup", ["status"], on: ["filevault is on"], off: ["filevault is off"])
        let firewall = state("/usr/libexec/ApplicationFirewall/socketfilterfw", ["--getglobalstate"],
                             on: ["is enabled", "state = 1", "state = 2"], off: ["is disabled", "state = 0"])
        let gatekeeper = state("/usr/sbin/spctl", ["--status"], on: ["assessments enabled"], off: ["assessments disabled"])
        let sip = state("/usr/bin/csrutil", ["status"], on: ["status: enabled"], off: ["status: disabled"])
        let items: [(Bool?, String)] = [
            (fileVault, L("disk encryption")), (firewall, L("firewall")),
            (gatekeeper, L("app checking (Gatekeeper)")), (sip, L("system protection (SIP)")),
        ]
        let missing = items.filter { $0.0 == false }.map { $0.1 }
        let unknown = items.filter { $0.0 == nil }.map { $0.1 }
        let version = xprotectVersion().map { L("Apple's malware protection: version %@.", $0) } ?? ""
        if missing.isEmpty && !unknown.isEmpty {
            return Check(area: .security, status: .unknown, title: L("Can't tell"),
                         detail: L("Could not check: %@.", unknown.joined(separator: ", ")))
        }
        if missing.isEmpty {
            return Check(area: .security, status: .ok, title: L("Protected"),
                         detail: [L("Encryption, firewall and system protection are on."), version].joined(separator: " "))
        }
        // Gatekeeper or SIP off is serious; FileVault or firewall off is advice.
        let status: Status = (gatekeeper == false || sip == false) ? .bad : .warn
        return Check(area: .security, status: status, title: L("%d off", missing.count),
                     detail: L("Turned off: %@.", missing.joined(separator: ", ")))
    }

    /// XProtect is the antivirus that comes with macOS. Apple updates it on its own.
    static func xprotectVersion() -> String? {
        let path = "/Library/Apple/System/Library/CoreServices/XProtect.bundle/Contents/Info.plist"
        let d = NSDictionary(contentsOfFile: path)
        return d?["CFBundleShortVersionString"] as? String
    }

    // MARK: Backups (Time Machine)

    static func backup() -> Check {
        let dest = run("/usr/bin/tmutil", ["destinationinfo"]) ?? ""
        if dest.contains("No destinations configured") {
            return Check(area: .backup, status: .bad, title: L("No backup set up"),
                         detail: L("If the disk fails you could lose photos and documents."))
        }
        // `tmutil latestbackup` needs the backup disk connected and, on recent macOS, Full Disk Access.
        guard let last = run("/usr/bin/tmutil", ["latestbackup"])?.trimmingCharacters(in: .whitespacesAndNewlines),
              let date = backupDate(last) else {
            return Check(area: .backup, status: .unknown, title: L("Can't tell"),
                         detail: L("Connect the backup disk so Botiquín can see the last copy."))
        }
        let days = Int(Date().timeIntervalSince(date) / 86_400)
        let status: Status = days > 14 ? .bad : (days > 7 ? .warn : .ok)
        let title = days == 0 ? L("Backed up today") : L("Last copy %d days ago", days)
        return Check(area: .backup, status: status, title: title,
                     detail: status == .ok ? L("Your files are safe.") : L("If the disk fails you could lose photos and documents."))
    }

    /// Backup folders are named like 2026-12-08-101500.
    private static func backupDate(_ path: String) -> Date? {
        let name = (path as NSString).lastPathComponent.replacingOccurrences(of: ".backup", with: "")
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy-MM-dd-HHmmss"
        return f.date(from: name)
    }
}
