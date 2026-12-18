import SwiftUI


struct BotiquinApp: App {
    var body: some Scene {
        WindowGroup {
            RootView()
                .frame(minWidth: 1040, minHeight: 700)
                .preferredColorScheme(.dark)   // a light version comes later
        }
        .windowStyle(.hiddenTitleBar)
    }
}

enum Page: String, CaseIterable, Identifiable {
    case diagnosis, disks, repair, space, maintenance, firstAid
    var id: String { rawValue }

    var title: String {
        switch self {
        case .diagnosis: return L("Diagnosis")
        case .disks: return L("Disks")
        case .repair: return L("Repair")
        case .space: return L("Free up space")
        case .maintenance: return L("Maintenance")
        case .firstAid: return L("First aid")
        }
    }
    var symbol: String {
        switch self {
        case .diagnosis: return "waveform.path.ecg"
        case .disks: return "internaldrive"
        case .repair: return "wrench.and.screwdriver"
        case .space: return "shippingbox"
        case .maintenance: return "clock"
        case .firstAid: return "cross.case"
        }
    }
    var color: Color {
        switch self {
        case .diagnosis: return Palette.green
        case .disks: return Palette.orange
        case .repair: return Palette.blue
        case .space: return Palette.purple
        case .maintenance: return Palette.teal
        case .firstAid: return Palette.pink
        }
    }
}

@MainActor
final class Model: ObservableObject {
    @Published var section: Page = .diagnosis
    @Published var checks: [Check] = []
    @Published var running = false
    @Published var checkedAt: Date?
    @Published var reportCopied = false
    @Published var crashes: [CrashGroup]?
    @Published var macCrashes: [MacCrash]?
    @Published var startup: [StartupItem]?
    @Published var showAllStartup = false
    @Published var scrollTo: String?

    /// The diagnosis runs as soon as the app opens: no button to press first.
    func refresh() {
        guard !running else { return }
        running = true
        Task.detached(priority: .userInitiated) {
            let result = Diagnosis.runAll()
            let crashes = CrashReader.read()
            let mac = PanicReader.read()
            let startup = StartupReader.read()
            await MainActor.run {
                self.checks = result
                self.crashes = crashes
                self.macCrashes = mac
                self.startup = startup
                self.checkedAt = Date()
                self.running = false
            }
        }
    }

    var problems: [Check] { checks.filter { $0.status != .ok }.sorted { $0.status > $1.status } }
    func check(_ a: Area) -> Check? { checks.first { $0.area == a } }
}
