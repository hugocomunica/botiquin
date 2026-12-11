import SwiftUI

// MARK: - Apps that crash: macOS's own crash reports, read only.

struct CrashGroup: Identifiable {
    var id: String { name }
    let name: String
    var crashes = 0
    var freezes = 0
    var last = Date.distantPast
    var total: Int { crashes + freezes }
}

enum CrashReader {
    static let days = 30

    static var folders: [URL] {
        let home = FileManager.default.homeDirectoryForCurrentUser
        let user = home.appendingPathComponent("Library/Logs/DiagnosticReports")
        let system = URL(fileURLWithPath: "/Library/Logs/DiagnosticReports")
        return [user, user.appendingPathComponent("Retired"), system, system.appendingPathComponent("Retired")]
    }

    /// Crashes (.crash, crash .ips) and freezes (.hang, .spin, other .ips) of the last 30 days, by app.
    /// Resource reports (.diag), simulated faults and system events without an app are left out.
    static func read() -> [CrashGroup] {
        let since = Date().addingTimeInterval(-Double(days) * 86400)
        var groups: [String: CrashGroup] = [:]
        var seen = Set<String>()
        let fm = FileManager.default
        for dir in folders {
            guard let names = try? fm.contentsOfDirectory(atPath: dir.path) else { continue }
            for file in names {
                let ext = (file as NSString).pathExtension.lowercased()
                guard ["ips", "crash", "hang", "spin"].contains(ext), !seen.contains(file) else { continue }
                let url = dir.appendingPathComponent(file)
                guard let date = (try? url.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate,
                      date >= since else { continue }
                var name = appName(file)
                var crash = ext == "crash"
                if ext == "ips" {
                    guard let head = firstLine(url),
                          let json = try? JSONSerialization.jsonObject(with: Data(head.utf8)) as? [String: Any],
                          let app = json["app_name"] as? String, !app.isEmpty else { continue }
                    if (json["is_simulated"] as? Int) == 1 { continue }
                    name = app
                    crash = "\(json["bug_type"] ?? "")" == "309"
                }
                guard !name.isEmpty else { continue }
                seen.insert(file)
                var g = groups[name] ?? CrashGroup(name: name)
                if crash { g.crashes += 1 } else { g.freezes += 1 }
                g.last = max(g.last, date)
                groups[name] = g
            }
        }
        return groups.values.sorted { ($0.total, $0.last) > ($1.total, $1.last) }
    }

    /// "Brave Browser_2026-12-06-130947.crash" → "Brave Browser".
    static func appName(_ file: String) -> String {
        let base = (file as NSString).deletingPathExtension
        if let r = base.range(of: #"[-_]\d{4}-\d{2}-\d{2}"#, options: .regularExpression) {
            return String(base[..<r.lowerBound])
        }
        return base
    }

    private static func firstLine(_ url: URL) -> String? {
        guard let h = try? FileHandle(forReadingFrom: url) else { return nil }
        defer { try? h.close() }
        let data = h.readData(ofLength: 4096)
        guard let s = String(data: data, encoding: .utf8) else { return nil }
        return s.split(separator: "\n", maxSplits: 1).first.map(String.init)
    }
}

struct CrashCard: View {
    let groups: [CrashGroup]?

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 12) {
                IconTile(symbol: "exclamationmark.bubble", color: Palette.red, size: 34)
                VStack(alignment: .leading, spacing: 2) {
                    Text(L("Apps that crash")).font(.system(size: 15, weight: .bold))
                    Text(L("Last %d days", CrashReader.days)).font(.system(size: 12)).foregroundColor(Palette.sub)
                }
                Spacer()
                SmallButton(symbol: "folder", title: L("Show reports")) {
                    NSWorkspace.shared.open(CrashReader.folders[0])
                }
            }
            .padding(16)
            Text(L("macOS keeps a report each time an app quits unexpectedly or stops responding. If the same app appears many times, update it or install it again."))
                .font(.system(size: 12)).foregroundColor(Color(hex: 0xC7CAD3))
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, 16).padding(.bottom, 12)

            if let groups {
                if groups.isEmpty {
                    Rectangle().fill(Palette.line).frame(height: 1)
                    Text(L("No app has crashed in the last %d days.", CrashReader.days))
                        .font(.system(size: 12.5)).foregroundColor(Palette.sub).padding(16)
                }
                ForEach(groups) { g in
                    Rectangle().fill(Palette.line).frame(height: 1)
                    HStack(spacing: 12) {
                        Text(g.name).font(.system(size: 13, weight: .semibold)).lineLimit(1)
                        Spacer(minLength: 8)
                        Text(kinds(g)).font(.system(size: 12)).foregroundColor(Palette.sub)
                        Text(L("Last: %@", g.last.formatted(date: .abbreviated, time: .shortened)))
                            .font(.system(size: 12)).foregroundColor(Palette.sub).frame(width: 190, alignment: .trailing)
                        Text("\(g.total)").font(.system(size: 12, weight: .bold)).monospacedDigit()
                            .foregroundColor(g.total >= 3 ? Palette.pillText(.warn) : Palette.pillText(.unknown))
                            .frame(minWidth: 28, minHeight: 22)
                            .background(Capsule().fill(g.total >= 3 ? Palette.pillBackground(.warn) : Palette.pillBackground(.unknown)))
                    }
                    .padding(.horizontal, 16).padding(.vertical, 10)
                }
            } else {
                Rectangle().fill(Palette.line).frame(height: 1)
                HStack(spacing: 8) { ProgressView().controlSize(.small); Text(L("Reading reports…")) }
                    .font(.system(size: 12)).foregroundColor(Palette.sub).padding(16)
            }
        }
        .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Palette.card))
    }

    private func kinds(_ g: CrashGroup) -> String {
        var parts: [String] = []
        if g.crashes > 0 { parts.append(g.crashes == 1 ? L("closed once") : L("closed %d times", g.crashes)) }
        if g.freezes > 0 { parts.append(g.freezes == 1 ? L("froze once") : L("froze %d times", g.freezes)) }
        return parts.joined(separator: " · ")
    }
}
