import SwiftUI

// MARK: - When the whole Mac crashed (kernel panic) or got stuck shutting down. Read only.

struct MacCrash: Identifiable {
    enum Kind { case panic, stall }
    var id: String { file }
    let file: String
    let date: Date
    let kind: Kind
    let cause: String
}

enum PanicReader {
    static let days = 30

    static var folders: [URL] {
        let system = URL(fileURLWithPath: "/Library/Logs/DiagnosticReports")
        return [system, system.appendingPathComponent("Retired")]
    }

    /// Kernel panics (.panic, or .ips with bug_type 210) and shutdown stalls of the last 30 days, newest first.
    static func read() -> [MacCrash] {
        let since = Date().addingTimeInterval(-Double(days) * 86400)
        var found: [MacCrash] = []
        var seen = Set<String>()
        let fm = FileManager.default
        for dir in folders {
            guard let names = try? fm.contentsOfDirectory(atPath: dir.path) else { continue }
            for file in names where !seen.contains(file) {
                let ext = (file as NSString).pathExtension.lowercased()
                guard ["panic", "ips", "shutdownstall"].contains(ext) else { continue }
                let url = dir.appendingPathComponent(file)
                guard let date = (try? url.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate,
                      date >= since else { continue }
                if ext == "shutdownstall" {
                    seen.insert(file)
                    found.append(MacCrash(file: file, date: date, kind: .stall,
                                          cause: L("An app or service did not close in time, so macOS forced the shutdown.")))
                    continue
                }
                guard let text = try? String(contentsOf: url, encoding: .utf8) else { continue }
                let head = text.split(separator: "\n", maxSplits: 1).first.map(String.init) ?? ""
                let header = (try? JSONSerialization.jsonObject(with: Data(head.utf8))) as? [String: Any]
                let bug = "\(header?["bug_type"] ?? "")"
                guard ext == "panic" || bug == "210" else { continue }
                seen.insert(file)
                found.append(MacCrash(file: file, date: date, kind: .panic, cause: cause(panicText(text))))
            }
        }
        return found.sorted { $0.date > $1.date }
    }

    /// The "panicString" of the report, or the whole text if it can't be found.
    static func panicText(_ text: String) -> String {
        let parts = text.split(separator: "\n", maxSplits: 1)
        if parts.count == 2, let body = try? JSONSerialization.jsonObject(with: Data(parts[1].utf8)) as? [String: Any],
           let s = body["panicString"] as? String {
            return s
        }
        return text
    }

    /// The likely cause, in plain words.
    static func cause(_ s: String) -> String {
        let t = s.lowercased()
        if let ext = thirdPartyExtension(s) {
            return L("Probably caused by %@, an add-on from another company. Update it or remove it.", ext)
        }
        if t.contains("watchdog") {
            return L("The Mac got stuck and restarted itself. Often an app, a driver or an accessory that stops answering.")
        }
        if t.contains("thermal") || t.contains("overtemp") {
            return L("It got too hot. Check that the vents are free.")
        }
        if t.contains("sleep") || t.contains("wake") {
            return L("It failed while going to sleep or waking up. Often an accessory or a driver.")
        }
        if t.contains("agx") || t.contains("gpu") {
            return L("The graphics chip failed. Update macOS and the apps that use a lot of graphics.")
        }
        if t.contains("zone") || t.contains("memory") || t.contains("vm_") {
            return L("A memory problem. If it happens again, Apple Diagnostics can test it.")
        }
        if t.contains("usb") || t.contains("thunderbolt") {
            return L("Something connected by USB or Thunderbolt. Try without accessories.")
        }
        return L("macOS doesn't say the cause. If it happens again, try without accessories and with macOS up to date.")
    }

    /// First non-Apple kernel extension named in the backtrace, e.g. "com.tuxera.filesystems.tntfs".
    static func thirdPartyExtension(_ s: String) -> String? {
        guard let r = s.range(of: "Kernel Extensions in backtrace:") else { return nil }
        for line in s[r.upperBound...].split(separator: "\n").prefix(12) {
            let l = line.trimmingCharacters(in: .whitespaces)
            if l.isEmpty || l.hasPrefix("dependency") { continue }
            if !l.hasPrefix("com.") && !l.hasPrefix("org.") && !l.hasPrefix("net.") && !l.hasPrefix("de.") { break }
            let id = String(l.split(separator: "(").first ?? "").trimmingCharacters(in: .whitespaces)
            if !id.hasPrefix("com.apple.") && !id.isEmpty { return id }
        }
        return nil
    }
}

struct MacCrashCard: View {
    let events: [MacCrash]?

    private var panics: Int { events?.filter { $0.kind == .panic }.count ?? 0 }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 12) {
                IconTile(symbol: "bolt.trianglebadge.exclamationmark", color: Palette.orange, size: 34)
                VStack(alignment: .leading, spacing: 2) {
                    Text(L("Mac crashes")).font(.system(size: 15, weight: .bold))
                    Text(L("Last %d days", PanicReader.days)).font(.system(size: 12)).foregroundColor(Palette.sub)
                }
                Spacer()
                if events != nil { StatusPill(status: panics > 0 ? .warn : .ok) }
            }
            .padding(16)
            Text(L("When the whole Mac fails, it restarts on its own and macOS keeps a report. One now and then is not serious; several in a month are worth looking at."))
                .font(.system(size: 12)).foregroundColor(Color(hex: 0xC7CAD3))
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, 16).padding(.bottom, 12)

            if let events {
                if events.isEmpty {
                    Rectangle().fill(Palette.line).frame(height: 1)
                    Text(L("The Mac has not crashed in the last %d days.", PanicReader.days))
                        .font(.system(size: 12.5)).foregroundColor(Palette.sub).padding(16)
                }
                ForEach(events) { e in
                    Rectangle().fill(Palette.line).frame(height: 1)
                    HStack(alignment: .top, spacing: 12) {
                        Image(systemName: e.kind == .panic ? "exclamationmark.triangle.fill" : "power")
                            .foregroundColor(e.kind == .panic ? Palette.orange : Palette.sub).frame(width: 18)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(e.kind == .panic ? L("Restarted because of a failure") : L("Took too long to shut down"))
                                .font(.system(size: 13, weight: .semibold))
                            Text(e.cause).font(.system(size: 12)).foregroundColor(Palette.sub)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        Spacer(minLength: 8)
                        Text(e.date.formatted(date: .abbreviated, time: .shortened))
                            .font(.system(size: 12)).foregroundColor(Palette.sub)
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
}
