import SwiftUI

// MARK: - Repair: quick fixes that need no password. Each one asks first and is written to actions.log.

enum RepairAction: String, CaseIterable, Identifiable {
    case finder, dock, openWith, sound, dns, spotlight
    var id: String { rawValue }

    /// The ones that need an administrator password are shown but not offered yet.
    var needsPassword: Bool { [.sound, .dns, .spotlight].contains(self) }

    var symbol: String {
        switch self {
        case .finder: return "face.smiling"
        case .dock: return "dock.rectangle"
        case .openWith: return "arrow.up.forward.app"
        case .sound: return "speaker.wave.2"
        case .dns: return "network"
        case .spotlight: return "magnifyingglass"
        }
    }
    var color: Color {
        switch self {
        case .finder: return Palette.blue
        case .dock: return Palette.indigo
        case .openWith: return Palette.teal
        case .sound: return Palette.pink
        case .dns: return Palette.green
        case .spotlight: return Palette.orange
        }
    }
    var title: String {
        switch self {
        case .finder: return L("Restart Finder")
        case .dock: return L("Restart the Dock")
        case .openWith: return L("Rebuild “Open With”")
        case .sound: return L("Restart sound")
        case .dns: return L("Clear the DNS cache")
        case .spotlight: return L("Re-index Spotlight")
        }
    }
    var subtitle: String {
        switch self {
        case .finder: return L("When windows or the desktop stop responding.")
        case .dock: return L("When the Dock, Mission Control or Launchpad get stuck.")
        case .openWith: return L("When files open with the wrong app or the list has repeats.")
        case .sound: return L("When there is no sound or a device is not heard.")
        case .dns: return L("When some websites won't load but others do.")
        case .spotlight: return L("When search does not find files you know are there.")
        }
    }
    var what: String {
        switch self {
        case .finder: return L("Finder shows your files, folders and desktop.")
        case .dock: return L("The Dock also runs Mission Control, Launchpad and the app switcher.")
        case .openWith: return L("macOS keeps a list of which apps can open each kind of file. Sometimes it gets out of date or shows the same app twice.")
        case .sound: return L("A part of macOS called coreaudiod handles all the sound.")
        case .dns: return L("The Mac remembers the addresses of websites it has visited. If one changes, the old address can get in the way.")
        case .spotlight: return L("Spotlight keeps an index of your files to find them fast.")
        }
    }
    var will: String {
        switch self {
        case .finder: return L("Closes and opens Finder again. Its open windows close; your files are not touched.")
        case .dock: return L("Closes and opens the Dock again. It comes back in a second, as it was.")
        case .openWith: return L("Asks macOS to register your apps again and tidy that list. Nothing is deleted. It can take a minute.")
        case .sound: return L("Restarts that part. It needs your password, so it is not offered yet.")
        case .dns: return L("Clears that memory. It needs your password, so it is not offered yet.")
        case .spotlight: return L("Builds the index again; it can take hours and the Mac may get warm. It needs your password, so it is not offered yet.")
        }
    }
    var button: String {
        switch self {
        case .finder, .dock: return L("Restart")
        case .openWith: return L("Rebuild")
        default: return L("Needs password · soon")
        }
    }
    var question: String {
        switch self {
        case .finder: return L("Restart Finder now?")
        case .dock: return L("Restart the Dock now?")
        case .openWith: return L("Rebuild the “Open With” list now?")
        default: return ""
        }
    }

    /// The command, only for the ones that need no password.
    var command: (String, [String])? {
        switch self {
        case .finder: return ("/usr/bin/killall", ["Finder"])
        case .dock: return ("/usr/bin/killall", ["Dock"])
        case .openWith:
            return ("/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister",
                    ["-gc", "-r", "-f", "-apps", "u,l,s"])
        default: return nil
        }
    }
}

enum Repairer {
    /// Runs the command and returns whether it ended well. Never with administrator rights.
    static func perform(_ a: RepairAction) -> Bool {
        guard let (path, args) = a.command, FileManager.default.isExecutableFile(atPath: path) else { return false }
        if Cleaner.isTest { return true }   // test mode: nothing is run, only written to the log
        let p = Process()
        p.executableURL = URL(fileURLWithPath: path)
        p.arguments = args
        p.standardOutput = Pipe(); p.standardError = Pipe()
        do { try p.run() } catch { return false }
        let deadline = Date().addingTimeInterval(180)
        while p.isRunning && Date() < deadline { Thread.sleep(forTimeInterval: 0.1) }
        if p.isRunning { p.terminate(); return false }
        return p.terminationStatus == 0
    }
}

@MainActor
final class RepairModel: ObservableObject {
    @Published var info: Set<String> = []
    @Published var running: RepairAction?
    @Published var asking: RepairAction?
    @Published var result: [String: Bool] = [:]

    func toggleInfo(_ id: String) { if info.contains(id) { info.remove(id) } else { info.insert(id) } }

    func ask(_ a: RepairAction) { if running == nil && !a.needsPassword { asking = a } }

    func start(_ a: RepairAction) {
        guard asking == a, running == nil, !a.needsPassword else { return }
        asking = nil
        running = a
        result[a.id] = nil
        Task.detached(priority: .userInitiated) {
            let ok = Repairer.perform(a)
            Cleaner.log("repair: \(a.rawValue) → \(ok ? "ok" : "failed")")
            await MainActor.run {
                self.result[a.id] = ok
                self.running = nil
            }
        }
    }
}

struct RepairView: View {
    @StateObject private var model = RepairModel()

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            VStack(alignment: .leading, spacing: 4) {
                Text(L("Repair")).font(.system(size: 26, weight: .heavy))
                Text(L("Quick fixes that need no password. Each one asks you before doing anything."))
                    .font(.system(size: 13)).foregroundColor(Palette.sub)
            }
            ForEach(RepairAction.allCases) { RepairRow(action: $0, model: model) }
            Text(L("Every repair you run is written down in Botiquín's log, in Application Support."))
                .font(.system(size: 12)).foregroundColor(Palette.sub)
        }
    }
}

struct RepairRow: View {
    let action: RepairAction
    @ObservedObject var model: RepairModel

    var body: some View {
        Card {
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 12) {
                    IconTile(symbol: action.symbol, color: action.needsPassword ? Palette.gray : action.color, size: 34)
                    VStack(alignment: .leading, spacing: 3) {
                        Text(action.title).font(.system(size: 14, weight: .bold))
                        Text(action.subtitle).font(.system(size: 12)).foregroundColor(Palette.sub)
                    }
                    Spacer()
                    if model.running == action {
                        ProgressView().controlSize(.small)
                    } else if let ok = model.result[action.id] {
                        Text(ok ? L("Done") : L("It did not work"))
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundColor(ok ? Palette.pillText(.ok) : Palette.pillText(.bad))
                    }
                    SmallButton(symbol: "info.circle", title: nil) { model.toggleInfo(action.id) }
                        .accessibilityLabel(L("What is it"))
                    SmallButton(symbol: action.needsPassword ? "lock" : "wrench.and.screwdriver", title: action.button,
                                enabled: !action.needsPassword && model.running == nil && model.asking == nil) {
                        model.ask(action)
                    }
                }
                if model.asking == action {
                    ConfirmStrip(question: action.question, detail: action.will, action: action.button,
                                 cancel: { model.asking = nil }, confirm: { model.start(action) })
                        .padding(.leading, 46)
                }
                if model.info.contains(action.id) {
                    VStack(alignment: .leading, spacing: 6) {
                        (Text(L("What is it: ")).bold() + Text(action.what))
                        (Text(L("What it will do: ")).bold() + Text(action.will))
                    }
                    .font(.system(size: 12)).foregroundColor(Color(hex: 0xC7CAD3))
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.leading, 46)
                }
            }
        }
    }
}
