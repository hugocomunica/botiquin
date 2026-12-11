import SwiftUI
import UserNotifications

// MARK: - Maintenance: what to keep up with, and when it was last done. Read only.

struct MaintenanceTask: Identifiable {
    let id: String
    let symbol: String
    let color: Color
    let title: String
    let status: Status
    let line: String         // "Last copy 3 days ago"
    let what: String
    let why: String
    var extra: [String] = []  // e.g. the updates or the disks
}

enum MaintenanceReader {
    static func backup() -> MaintenanceTask {
        let c = Diagnosis.backup()
        return MaintenanceTask(id: "backup", symbol: "clock.arrow.circlepath", color: Palette.green,
                               title: L("Time Machine backup"), status: c.status, line: c.title,
                               what: L("A copy of your whole Mac on another disk, made by Time Machine."),
                               why: L("Once a week at least. If the disk fails, the copy is the only way to get your files back."))
    }

    /// `softwareupdate -l` asks Apple's servers, as System Settings does. Up to a minute; nothing is installed.
    static func updates() -> MaintenanceTask {
        let what = L("Updates for macOS and Apple's apps. They fix security holes and bugs.")
        let why = L("When one appears. Botiquín only looks: install them from System Settings > General > Software Update.")
        guard let out = run("/usr/sbin/softwareupdate", ["-l"], timeout: 60, mergeErrors: true) else {
            return MaintenanceTask(id: "updates", symbol: "arrow.down.circle", color: Palette.blue,
                                   title: L("macOS updates"), status: .unknown, line: L("Could not check (no internet or it took too long)."),
                                   what: what, why: why)
        }
        let titles = out.split(separator: "\n").compactMap { line -> String? in
            let t = line.trimmingCharacters(in: .whitespaces)
            guard t.hasPrefix("Title: ") else { return nil }
            return String(t.dropFirst(7).split(separator: ",").first ?? "")
        }
        if titles.isEmpty {
            return MaintenanceTask(id: "updates", symbol: "arrow.down.circle", color: Palette.blue,
                                   title: L("macOS updates"), status: out.contains("No new software") ? .ok : .unknown,
                                   line: out.contains("No new software") ? L("Up to date.") : L("Could not check (no internet or it took too long)."),
                                   what: what, why: why)
        }
        return MaintenanceTask(id: "updates", symbol: "arrow.down.circle", color: Palette.blue,
                               title: L("macOS updates"), status: .warn,
                               line: titles.count == 1 ? L("1 update waiting.") : L("%d updates waiting.", titles.count),
                               what: what, why: why, extra: titles)
    }

    /// External SSDs keep data with power; unplugged for many months they can start losing it.
    static func idleDisks() -> MaintenanceTask {
        let today = Date()
        var idle: [String] = []
        for (_, d) in HistoryStore.load() where !d.isInternal && d.solid == true {
            guard let seen = HistoryStore.dayFormat.date(from: d.lastSeen) else { continue }
            let days = Calendar.current.dateComponents([.day], from: seen, to: today).day ?? 0
            let worn = (d.entries.last?.life ?? 100) < 50
            if days > (worn ? 90 : 180) { idle.append(L("%@: last connected %@", d.name, dayText(d.lastSeen))) }
        }
        return MaintenanceTask(id: "idle", symbol: "externaldrive.badge.timemachine", color: Palette.orange,
                               title: L("External SSDs left unplugged"), status: idle.isEmpty ? .ok : .warn,
                               line: idle.isEmpty ? L("None for now.") : L("%d to plug in for a while.", idle.count),
                               what: L("External SSDs that Botiquín has seen but that have not been connected for months."),
                               why: L("Every 6 months (3 if the disk is worn): plug it in for an hour so it keeps its data. Botiquín only knows disks it has seen."),
                               extra: idle)
    }
}

// MARK: - Weekly reminder: a user LaunchAgent that runs `Botiquin --quick-check`. Off unless turned on.

enum Reminder {
    static let label = "app.botiquin.reminder"

    /// In test mode the plist goes into the fake Library and launchctl is never called.
    static var plistURL: URL {
        let lib = Cleaner.isTest ? Cleaner.library : FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library")
        return lib.appendingPathComponent("LaunchAgents/\(label).plist")
    }

    static var isOn: Bool { FileManager.default.fileExists(atPath: plistURL.path) }

    static func turnOn() -> Bool {
        guard let exe = Bundle.main.executableURL?.path else { return false }
        let plist: [String: Any] = [
            "Label": label,
            "ProgramArguments": [exe, "--quick-check"],
            "StartCalendarInterval": ["Weekday": 1, "Hour": 11, "Minute": 0],   // Mondays at 11:00
            "RunAtLoad": false,
        ]
        do {
            try FileManager.default.createDirectory(at: plistURL.deletingLastPathComponent(), withIntermediateDirectories: true)
            let data = try PropertyListSerialization.data(fromPropertyList: plist, format: .xml, options: 0)
            try data.write(to: plistURL, options: .atomic)
        } catch { return false }
        if !Cleaner.isTest {
            _ = run("/bin/launchctl", ["bootstrap", "gui/\(getuid())", plistURL.path])
            UNUserNotificationCenter.current().requestAuthorization(options: [.alert]) { _, _ in }
        }
        Cleaner.log("reminder: on (\(plistURL.path))")
        return true
    }

    static func turnOff() {
        if !Cleaner.isTest { _ = run("/bin/launchctl", ["bootout", "gui/\(getuid())/\(label)"]) }
        try? FileManager.default.removeItem(at: plistURL)
        Cleaner.log("reminder: off")
    }

    /// What the weekly run does: the diagnosis, and a notification only if something needs attention.
    static func quickCheck() {
        let bad = Diagnosis.runAll().filter { $0.status == .bad }
        guard !bad.isEmpty else { return }
        let text = bad.map(\.title).joined(separator: " · ")
        if Cleaner.isTest { print("[test] would notify: \(text)"); return }
        let content = UNMutableNotificationContent()
        content.title = bad.count == 1 ? L("Botiquín: 1 thing needs attention") : L("Botiquín: %d things need attention", bad.count)
        content.body = text
        let done = DispatchSemaphore(value: 0)
        UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: "weekly", content: content, trigger: nil)) { _ in
            done.signal()
        }
        _ = done.wait(timeout: .now() + 10)
    }
}

// MARK: - Page

@MainActor
final class MaintenanceModel: ObservableObject {
    @Published var tasks: [MaintenanceTask] = []
    @Published var loading = false
    @Published var info: Set<String> = []
    @Published var reminderOn = Reminder.isOn
    @Published var askingReminder = false

    func refresh() {
        guard !loading else { return }
        loading = true
        Task.detached(priority: .userInitiated) {
            let first = [MaintenanceReader.backup(), MaintenanceReader.idleDisks()]
            await MainActor.run { self.tasks = first }
            let updates = MaintenanceReader.updates()
            await MainActor.run {
                self.tasks.insert(updates, at: 1)
                self.loading = false
            }
        }
    }

    func toggleInfo(_ id: String) { if info.contains(id) { info.remove(id) } else { info.insert(id) } }

    func switchReminder() {
        if reminderOn { Reminder.turnOff(); reminderOn = Reminder.isOn } else { askingReminder = true }
    }

    func confirmReminder() {
        askingReminder = false
        _ = Reminder.turnOn()
        reminderOn = Reminder.isOn
    }
}

struct MaintenanceView: View {
    @StateObject private var model = MaintenanceModel()

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack(alignment: .firstTextBaseline) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(L("Maintenance")).font(.system(size: 26, weight: .heavy))
                    Text(L("What to keep up with, and how it is going. Botiquín only looks: nothing is done by itself."))
                        .font(.system(size: 13)).foregroundColor(Palette.sub)
                }
                Spacer()
                PillButton(title: L("Check again")) { model.refresh() }.frame(width: 170).disabled(model.loading)
            }
            ForEach(model.tasks) { MaintenanceRow(task: $0, model: model) }
            if model.loading {
                HStack(spacing: 8) { ProgressView().controlSize(.small); Text(L("Looking for macOS updates…")) }
                    .font(.system(size: 12)).foregroundColor(Palette.sub)
            }
            reminder
        }
        .onAppear { if model.tasks.isEmpty { model.refresh() } }
    }

    private var reminder: some View {
        Card {
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 12) {
                    IconTile(symbol: "bell", color: model.reminderOn ? Palette.teal : Palette.gray, size: 34)
                    VStack(alignment: .leading, spacing: 3) {
                        Text(L("Remind me to check the Mac every week")).font(.system(size: 14, weight: .bold))
                        Text(model.reminderOn ? L("On: on Mondays at 11:00 Botiquín checks quietly and only tells you if something needs attention.")
                                              : L("Off. If you turn it on, Botiquín checks once a week and only tells you if something needs attention. It never cleans or repairs by itself."))
                            .font(.system(size: 12)).foregroundColor(Palette.sub).fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer()
                    SmallButton(symbol: model.reminderOn ? "bell.slash" : "bell", title: model.reminderOn ? L("Turn off") : L("Turn on"),
                                enabled: !model.askingReminder) { model.switchReminder() }
                }
                if model.askingReminder {
                    ConfirmStrip(question: L("Turn on the weekly reminder?"),
                                 detail: L("macOS may ask you to allow Botiquín's notifications. You can turn it off here at any time."),
                                 action: L("Turn on"),
                                 cancel: { model.askingReminder = false },
                                 confirm: { model.confirmReminder() })
                        .padding(.leading, 46)
                }
            }
        }
    }
}

struct MaintenanceRow: View {
    let task: MaintenanceTask
    @ObservedObject var model: MaintenanceModel

    var body: some View {
        Card {
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 12) {
                    IconTile(symbol: task.symbol, color: task.color, size: 34)
                    VStack(alignment: .leading, spacing: 3) {
                        Text(task.title).font(.system(size: 14, weight: .bold))
                        Text(task.line).font(.system(size: 12)).foregroundColor(Palette.sub)
                    }
                    Spacer()
                    StatusPill(status: task.status)
                    SmallButton(symbol: "info.circle", title: nil) { model.toggleInfo(task.id) }
                        .accessibilityLabel(L("What is it"))
                }
                ForEach(task.extra, id: \.self) { e in
                    Text("• " + e).font(.system(size: 12)).padding(.leading, 46)
                }
                if model.info.contains(task.id) {
                    VStack(alignment: .leading, spacing: 6) {
                        (Text(L("What is it: ")).bold() + Text(task.what))
                        (Text(L("How often: ")).bold() + Text(task.why))
                    }
                    .font(.system(size: 12)).foregroundColor(Color(hex: 0xC7CAD3))
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.leading, 46)
                }
            }
        }
    }
}
