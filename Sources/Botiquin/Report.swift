import AppKit

/// A plain-text summary of the diagnosis for pasting in a message or a forum.
/// It goes only to the clipboard. The Mac's name, the user's name and the home folder are hidden.
enum Report {
    static func text(_ checks: [Check]) -> String {
        let v = ProcessInfo.processInfo.operatingSystemVersion
        let app = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "?"
        var lines = [
            "\(Brand.name) \(app) — " + L("Diagnosis"),
            Date().formatted(date: .long, time: .shortened),
            "macOS \(v.majorVersion).\(v.minorVersion).\(v.patchVersion) · \(chip())",
            "",
        ]
        for c in checks.sorted(by: { $0.status > $1.status }) {
            lines.append("[\(c.status.label)] \(areaName(c.area)): \(c.title)")
            lines.append("    \(c.detail)")
        }
        return hidePersonal(lines.joined(separator: "\n"))
    }

    static func copy(_ checks: [Check]) {
        let pb = NSPasteboard.general
        pb.clearContents()
        pb.setString(text(checks), forType: .string)
    }

    static func hidePersonal(_ s: String) -> String {
        var out = s
        let secrets = [Host.current().localizedName, NSFullUserName(), NSUserName(), NSHomeDirectory()]
            .compactMap { $0 }.filter { $0.count > 2 }.sorted { $0.count > $1.count }
        // Whole words only: a short user name such as "ana" must not eat part of "mañana".
        for x in secrets {
            let pattern = "(?<![\\p{L}\\p{N}])" + NSRegularExpression.escapedPattern(for: x) + "(?![\\p{L}\\p{N}])"
            out = out.replacingOccurrences(of: pattern, with: "[…]", options: [.regularExpression, .caseInsensitive])
        }
        return out
    }

    private static func areaName(_ a: Area) -> String {
        switch a {
        case .disk: return L("Disk")
        case .space: return L("Space")
        case .battery: return L("Battery")
        case .speed: return L("Speed")
        case .startup: return L("At startup")
        case .security: return L("Security")
        case .backup: return L("Backups")
        }
    }

    private static func chip() -> String {
        var size = 0
        sysctlbyname("machdep.cpu.brand_string", nil, &size, nil, 0)
        var buf = [CChar](repeating: 0, count: max(size, 1))
        sysctlbyname("machdep.cpu.brand_string", &buf, &size, nil, 0)
        return String(cString: buf)
    }
}
