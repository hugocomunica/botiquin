// NVMe SMART reader.
// The IOKit plug-in calls below are adapted from Stats (https://github.com/exelban/stats),
// Modules/Disk/readers.swift. Copyright (c) 2019 Serhiy Mytrovtsiy. MIT License,
// see THIRD-PARTY-LICENSES.md. Read-only: it asks the disk for its health log, nothing else.

import Foundation
import IOKit
import IOKit.storage
import CSMART

struct SMARTData: Codable {
    var life: Int?              // 0...100, from "percentage used"
    var temperature: Int?       // °C
    var powerOnHours: Int?
    var written: Int64?         // bytes
    var mediaErrors: Int64?
    var criticalWarning: Int?   // 0 = none
}

enum SMARTReader {
    private static let userClientType = CFUUIDGetConstantUUIDWithBytes(nil,
        0xAA, 0x0F, 0xA6, 0xF9, 0xC2, 0xD6, 0x45, 0x7F, 0xB1, 0x0B, 0x59, 0xA1, 0x32, 0x53, 0x29, 0x2F)
    private static let smartInterface = CFUUIDGetConstantUUIDWithBytes(nil,
        0xCC, 0xD1, 0xDB, 0x19, 0xFD, 0x9A, 0x4D, 0xAF, 0xBF, 0x95, 0x12, 0x45, 0x4B, 0x23, 0x0A, 0xB6)
    private static let plugInInterface = CFUUIDGetConstantUUIDWithBytes(nil,
        0xC2, 0x44, 0xE8, 0x58, 0x10, 0x9C, 0x11, 0xD4, 0x91, 0xD4, 0x00, 0x50, 0xE4, 0xC6, 0x42, 0x6F)

    /// The block storage device behind a BSD name such as "disk0". Caller releases it.
    private static func device(_ bsd: String) -> io_object_t? {
        var disk = IOServiceGetMatchingService(kIOMainPortDefault, IOBSDNameMatching(kIOMainPortDefault, 0, bsd))
        guard disk != 0 else { return nil }
        while IOObjectConformsTo(disk, kIOBlockStorageDeviceClass) == 0 {
            var parent: io_registry_entry_t = 0
            let err = IORegistryEntryGetParentEntry(disk, kIOServicePlane, &parent)
            IOObjectRelease(disk)
            if err != kIOReturnSuccess || parent == 0 { return nil }
            disk = parent
        }
        return disk
    }

    /// Serial number as the disk reports it, used only to recognise the same disk on later days.
    static func serial(_ bsd: String) -> String? {
        guard let disk = device(bsd) else { return nil }
        defer { IOObjectRelease(disk) }
        guard let raw = IORegistryEntryCreateCFProperty(disk, "Device Characteristics" as CFString, kCFAllocatorDefault, 0),
              let dict = raw.takeRetainedValue() as? [String: Any],
              let s = (dict["Serial Number"] as? String)?.trimmingCharacters(in: .whitespaces), !s.isEmpty else { return nil }
        return s
    }

    static func read(_ bsd: String) -> SMARTData? {
        guard let disk = device(bsd) else { return nil }
        defer { IOObjectRelease(disk) }
        guard let raw = IORegistryEntryCreateCFProperty(disk, "NVMe SMART Capable" as CFString, kCFAllocatorDefault, 0),
              let capable = raw.takeRetainedValue() as? Bool, capable else { return nil }

        var plugin: UnsafeMutablePointer<UnsafeMutablePointer<IOCFPlugInInterface>?>?
        var smart: UnsafeMutablePointer<UnsafeMutablePointer<IONVMeSMARTInterface>?>?
        var score: Int32 = 0
        guard IOCreatePlugInInterfaceForService(disk, userClientType, plugInInterface, &plugin, &score) == kIOReturnSuccess,
              plugin != nil else { return nil }
        defer { IODestroyPlugInInterface(plugin) }

        let q = withUnsafeMutablePointer(to: &smart) {
            $0.withMemoryRebound(to: Optional<LPVOID>.self, capacity: 1) {
                plugin?.pointee?.pointee.QueryInterface(plugin, CFUUIDGetUUIDBytes(smartInterface), $0) ?? KERN_NOT_FOUND
            }
        }
        guard q == kIOReturnSuccess, let iface = smart?.pointee else { return nil }
        defer { _ = iface.pointee.Release(smart) }

        var log = nvme_smart_log()
        guard iface.pointee.SMARTReadData(smart, &log) == kIOReturnSuccess else { return nil }

        let kelvin = Int(log.temperature.0) | (Int(log.temperature.1) << 8)
        let unit: Int64 = 512 * 1000
        let units = uint128(log.data_units_written)
        let written = units.map { $0 > Int64.max / unit ? Int64.max : $0 * unit }
        let hours = withUnsafeBytes(of: log.power_on_hours) { $0.load(as: UInt32.self) }
        let errors = withUnsafeBytes(of: log.media_errors) { $0.load(as: UInt32.self) }
        return SMARTData(
            life: max(0, 100 - Int(log.percent_used)),
            temperature: kelvin > 273 ? kelvin - 273 : nil,
            powerOnHours: Int(hours),
            written: written,
            mediaErrors: Int64(errors),
            criticalWarning: Int(log.critical_warning))
    }

    private static func uint128(_ t: (UInt8, UInt8, UInt8, UInt8, UInt8, UInt8, UInt8, UInt8,
                                      UInt8, UInt8, UInt8, UInt8, UInt8, UInt8, UInt8, UInt8)) -> Int64? {
        let bytes = withUnsafeBytes(of: t) { Array($0) }
        guard bytes.suffix(8).allSatisfy({ $0 == 0 }) else { return Int64.max }
        let v = bytes.prefix(8).withUnsafeBytes { $0.load(as: UInt64.self) }
        return v > UInt64(Int64.max) ? Int64.max : Int64(v)
    }
}

// MARK: - Local history (one reading per disk and day, stays on this Mac)

struct HistoryEntry: Codable {
    let day: String             // "2026-12-11"
    var smart: String           // SMARTStatus as diskutil reports it
    var life: Int?
    var mediaErrors: Int64?
}

struct DiskHistory: Codable {
    var name: String
    var isInternal: Bool
    var lastSeen: String
    var solid: Bool? = nil      // SSD or hard disk, when known
    var entries: [HistoryEntry]
}

enum HistoryStore {
    static var url: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        return base.appendingPathComponent("Botiquin/disk-history.json")
    }

    static let dayFormat: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = .current
        f.dateFormat = "yyyy-MM-dd"
        return f
    }()

    static func load() -> [String: DiskHistory] {
        guard let d = try? Data(contentsOf: url) else { return [:] }
        return (try? JSONDecoder().decode([String: DiskHistory].self, from: d)) ?? [:]
    }

    static func save(_ h: [String: DiskHistory]) {
        try? FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        if let d = try? JSONEncoder().encode(h) { try? d.write(to: url, options: .atomic) }
    }

    /// Adds today's reading and keeps about a year.
    static func record(_ key: String, name: String, isInternal: Bool, solid: Bool? = nil, entry: HistoryEntry,
                       into h: inout [String: DiskHistory]) {
        var item = h[key] ?? DiskHistory(name: name, isInternal: isInternal, lastSeen: entry.day, entries: [])
        item.name = name
        item.isInternal = isInternal
        item.lastSeen = entry.day
        if let solid { item.solid = solid }
        item.entries.removeAll { $0.day == entry.day }
        item.entries.append(entry)
        item.entries.sort { $0.day < $1.day }
        if let cutoff = Calendar.current.date(byAdding: .day, value: -370, to: Date()) {
            let c = dayFormat.string(from: cutoff)
            item.entries.removeAll { $0.day < c }
        }
        h[key] = item
    }

    /// The last day the disk was in better shape than today, if it has got worse.
    static func worseSince(_ item: DiskHistory) -> String? {
        guard let now = item.entries.last else { return nil }
        let past = item.entries.dropLast()
        let monthAgo = Calendar.current.date(byAdding: .day, value: -31, to: Date()).map { dayFormat.string(from: $0) } ?? ""
        for e in past.reversed() {
            if now.smart == "Failing" && e.smart != "Failing" { return e.day }
            if let a = e.mediaErrors, let b = now.mediaErrors, b > a { return e.day }
            if e.day >= monthAgo, let a = e.life, let b = now.life, a - b > 5 { return e.day }
        }
        return nil
    }
}
