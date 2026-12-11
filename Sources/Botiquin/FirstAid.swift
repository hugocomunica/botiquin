import SwiftUI

// MARK: - First aid: step-by-step guides. Only text: nothing here changes the Mac.

enum Chip {
    /// True on Apple silicon, also when the app runs under Rosetta.
    static let appleSilicon: Bool = {
        var v: Int32 = 0
        var size = MemoryLayout<Int32>.size
        return sysctlbyname("hw.optional.arm64", &v, &size, nil, 0) == 0 && v == 1
    }()
}

enum GuideButton { case diskUtility, appleSupport }

struct Guide: Identifiable {
    let id: String
    let symbol: String
    let color: Color
    let title: String
    let subtitle: String
    let what: String
    let when: String
    let steps: [String]
    var buttons: [GuideButton] = []
}

enum Guides {
    static func all(appleSilicon a: Bool) -> [Guide] {
        let startupOptions = L("Press and hold the power button until you see “Loading startup options”.")
        var list: [Guide] = [
            Guide(id: "safe", symbol: "shield.lefthalf.filled", color: Palette.green,
                  title: L("Start in Safe Mode"), subtitle: L("Starts the Mac with only what it needs."),
                  what: L("The Mac starts with only the essentials: it checks the startup disk and leaves out login items and add-ons from other companies."),
                  when: L("When the Mac does not finish starting, freezes after you log in, or you think an app or add-on is causing problems."),
                  steps: a ? [
                    L("Shut down the Mac."),
                    startupOptions,
                    L("Click your startup disk (usually Macintosh HD)."),
                    L("Press and hold Shift and click “Continue in Safe Mode”."),
                    L("Log in. “Safe Boot” appears at the top right of the screen."),
                    L("To leave Safe Mode, restart the Mac normally."),
                  ] : [
                    L("Turn on or restart the Mac and right away press and hold Shift."),
                    L("Let go when you see the login window."),
                    L("Log in. You may be asked twice."),
                    L("“Safe Boot” appears at the top right of the screen."),
                    L("To leave Safe Mode, restart the Mac normally."),
                  ]),
            Guide(id: "recovery", symbol: "lifepreserver", color: Palette.blue,
                  title: L("macOS Recovery"), subtitle: L("A separate system for repairing the Mac."),
                  what: L("A small system kept apart from macOS. From there you can repair the disk, reinstall macOS or restore a Time Machine backup."),
                  when: L("When macOS does not start, or another guide here tells you to start from Recovery."),
                  steps: a ? [
                    L("Shut down the Mac."),
                    startupOptions,
                    L("Click “Options” and then “Continue”."),
                    L("If asked, choose a user and type its password."),
                    L("A window with the Recovery tools appears."),
                  ] : [
                    L("Turn on or restart the Mac and right away press and hold Command (⌘) and R."),
                    L("Let go when you see the Apple logo."),
                    L("If asked, choose a user and type its password."),
                    L("A window with the Recovery tools appears."),
                  ]),
            Guide(id: "firstaid", symbol: "stethoscope", color: Palette.orange,
                  title: L("First Aid in Disk Utility"), subtitle: L("Checks and repairs the disk."),
                  what: L("Disk Utility checks the disk's file system and fixes the errors it finds. It does not delete your files."),
                  when: L("When apps quit unexpectedly, files won't open, the Mac warns about the disk, or an external disk won't show up."),
                  steps: [
                    L("Open Disk Utility (button below)."),
                    L("Choose View > Show All Devices."),
                    L("Select the last volume of the disk, click “First Aid” and then “Run”."),
                    L("Repeat going up the list: the other volumes, then the container, then the disk itself."),
                    L("If it cannot repair the startup disk, run it again from macOS Recovery."),
                  ], buttons: [.diskUtility]),
            Guide(id: "reinstall", symbol: "arrow.triangle.2.circlepath", color: Palette.indigo,
                  title: L("Reinstall macOS without erasing"), subtitle: L("A fresh copy of macOS; your files stay."),
                  what: L("Puts a fresh copy of macOS on the Mac. Your files, apps and settings stay where they are."),
                  when: L("When macOS still fails after trying the other guides."),
                  steps: [
                    L("Make a Time Machine backup first, if you can."),
                    L("Plug the Mac into power."),
                    L("Start in macOS Recovery (see the guide above)."),
                    L("Choose “Reinstall macOS” and click “Continue”."),
                    L("When asked for a disk, choose Macintosh HD. Do not erase anything in Disk Utility."),
                    L("Wait: it can take an hour and the Mac restarts several times."),
                  ]),
            Guide(id: "diagnostics", symbol: "cpu", color: Palette.cyan,
                  title: L("Apple Diagnostics"), subtitle: L("Tests the Mac's hardware."),
                  what: L("A test built into the Mac that checks the memory, battery, logic board and other parts. At the end it shows a reference code."),
                  when: L("When you suspect a hardware fault: random restarts, freezes with no pattern, or problems that continue in Safe Mode."),
                  steps: (a ? [
                    L("Disconnect everything except keyboard, mouse, display, Ethernet and power."),
                    L("Shut down the Mac."),
                    startupOptions,
                    L("Press and hold Command (⌘) and D."),
                  ] : [
                    L("Disconnect everything except keyboard, mouse, display, Ethernet and power."),
                    L("Turn on the Mac and right away press and hold D."),
                    L("Let go when you see a progress bar or are asked to choose a language."),
                  ]) + [
                    L("Follow the instructions and write down the reference code it shows."),
                    L("Look up that code on Apple Support (button below)."),
                  ], buttons: [.appleSupport]),
        ]
        if !a {
            list += [
                Guide(id: "smc", symbol: "fanblades", color: Palette.teal,
                      title: L("Reset the SMC"), subtitle: L("For power, fan and battery problems."),
                      what: L("The SMC is a small chip that controls power, fans, battery charging and some lights. Resetting it puts it back as it started. Nothing is deleted."),
                      when: L("When the fans run at full speed for no reason, the battery won't charge, or the Mac does not wake or turn on properly."),
                      steps: [
                        L("Try this first: shut down the Mac, wait 30 seconds and turn it on."),
                        L("Macs with a T2 chip (most from 2018 on): shut down, press and hold Control and Option on the left and Shift on the right for 7 seconds, then also press and hold the power button 7 more seconds. Let go, wait a few seconds and turn it on."),
                        L("Laptops without a T2 chip: shut down, press and hold Shift, Control and Option on the left side and the power button for 10 seconds. Let go and turn it on."),
                        L("Desktops without a T2 chip: shut down, unplug the power cord for 15 seconds, plug it back in, wait 5 seconds and turn it on."),
                      ]),
                Guide(id: "nvram", symbol: "memorychip", color: Palette.purple,
                      title: L("Reset NVRAM (PRAM)"), subtitle: L("Clears small settings the Mac remembers."),
                      what: L("NVRAM is a small memory that keeps settings like volume, screen resolution, startup disk and time zone. Resetting it clears them; your files are not touched."),
                      when: L("When the Mac starts from the wrong disk, shows a question mark at startup, or forgets the volume or resolution."),
                      steps: [
                        L("Shut down the Mac."),
                        L("Turn it on and right away press and hold Option, Command (⌘), P and R."),
                        L("Keep holding for about 20 seconds, then let go."),
                        L("Once it starts, check the volume, resolution, startup disk and time zone in System Settings."),
                      ]),
            ]
        }
        return list
    }
}

final class FirstAidModel: ObservableObject {
    @Published var open: Set<String> = []
    @Published var info: Set<String> = []
    func toggle(_ id: String) { if open.contains(id) { open.remove(id) } else { open.insert(id) } }
    func toggleInfo(_ id: String) { if info.contains(id) { info.remove(id) } else { info.insert(id) } }
}

struct FirstAidView: View {
    @StateObject private var model = FirstAidModel()
    private let guides = Guides.all(appleSilicon: Chip.appleSilicon)

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            VStack(alignment: .leading, spacing: 4) {
                Text(L("First aid")).font(.system(size: 26, weight: .heavy))
                Text(Chip.appleSilicon ? L("Guides for when the Mac has a problem. Shown for this Mac: Apple silicon.")
                                       : L("Guides for when the Mac has a problem. Shown for this Mac: Intel."))
                    .font(.system(size: 13)).foregroundColor(Palette.sub)
            }
            Text(L("These are only instructions: Botiquín does not change anything here."))
                .font(.system(size: 12)).foregroundColor(Palette.sub)

            ForEach(guides) { GuideRow(guide: $0, model: model) }

            if Chip.appleSilicon {
                Text(L("Macs with Apple silicon have no SMC or NVRAM to reset: shutting down and turning the Mac on again does the same."))
                    .font(.system(size: 12)).foregroundColor(Palette.sub).fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}

struct GuideRow: View {
    let guide: Guide
    @ObservedObject var model: FirstAidModel

    var body: some View {
        Card {
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 12) {
                    IconTile(symbol: guide.symbol, color: guide.color, size: 34)
                    VStack(alignment: .leading, spacing: 3) {
                        Text(guide.title).font(.system(size: 14, weight: .bold))
                        Text(guide.subtitle).font(.system(size: 12)).foregroundColor(Palette.sub)
                    }
                    Spacer()
                    SmallButton(symbol: "info.circle", title: nil) { model.toggleInfo(guide.id) }
                        .accessibilityLabel(L("What is it"))
                    SmallButton(symbol: "list.number", title: model.open.contains(guide.id) ? L("Hide steps") : L("Show steps")) {
                        model.toggle(guide.id)
                    }
                }
                if model.info.contains(guide.id) {
                    VStack(alignment: .leading, spacing: 6) {
                        (Text(L("What is it: ")).bold() + Text(guide.what))
                        (Text(L("When to use it: ")).bold() + Text(guide.when))
                    }
                    .font(.system(size: 12)).foregroundColor(Color(hex: 0xC7CAD3))
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.leading, 46)
                }
                if model.open.contains(guide.id) {
                    VStack(alignment: .leading, spacing: 8) {
                        Rectangle().fill(Palette.line).frame(height: 1)
                        ForEach(Array(guide.steps.enumerated()), id: \.offset) { i, step in
                            HStack(alignment: .top, spacing: 10) {
                                Text("\(i + 1)").font(.system(size: 11, weight: .bold)).monospacedDigit()
                                    .frame(width: 20, height: 20)
                                    .background(Circle().fill(Palette.selected))
                                Text(step).font(.system(size: 12.5)).fixedSize(horizontal: false, vertical: true)
                                    .padding(.top, 2)
                            }
                        }
                        if !guide.buttons.isEmpty {
                            HStack(spacing: 8) {
                                ForEach(guide.buttons, id: \.self) { b in
                                    switch b {
                                    case .diskUtility:
                                        SmallButton(symbol: "internaldrive", title: L("Open Disk Utility")) { Guides.openDiskUtility() }
                                    case .appleSupport:
                                        SmallButton(symbol: "safari", title: L("Apple Support")) { Guides.openSupport() }
                                    }
                                }
                            }
                            .padding(.top, 2)
                        }
                    }
                    .padding(.leading, 46)
                }
            }
        }
    }
}

extension Guides {
    static func openDiskUtility() {
        let url = URL(fileURLWithPath: "/System/Applications/Utilities/Disk Utility.app")
        NSWorkspace.shared.openApplication(at: url, configuration: NSWorkspace.OpenConfiguration())
    }
    static func openSupport() {
        if let url = URL(string: "https://support.apple.com/mac") { NSWorkspace.shared.open(url) }
    }
}
