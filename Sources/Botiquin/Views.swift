import SwiftUI

struct RootView: View {
    @StateObject private var model = Model()

    var body: some View {
        HStack(spacing: 0) {
            Sidebar(model: model)
            Rectangle().fill(Palette.divider).frame(width: 1)
            ScrollViewReader { proxy in
            ScrollView {
                Group {
                    switch model.section {
                    case .diagnosis: DiagnosisView(model: model)
                    case .disks: DisksView()
                    case .space: SpaceView()
                    case .firstAid: FirstAidView()
                    case .repair: RepairView()
                    case .maintenance: MaintenanceView()
                    default: ComingSoon(section: model.section)
                    }
                }
                .padding(.horizontal, 32).padding(.vertical, 28)
                .id("top")
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .onChange(of: model.scrollTo) { target in
                guard let target else { return }
                withAnimation { proxy.scrollTo(target, anchor: .top) }
                model.scrollTo = nil
            }
            }
            .background(Palette.background)
        }
        .foregroundColor(Palette.text)
        .background(Palette.background)
        .onAppear {
            // For screenshots: BOTIQUIN_APPEARANCE=light or dark forces one look; otherwise it follows the Mac.
            switch ProcessInfo.processInfo.environment["BOTIQUIN_APPEARANCE"] {
            case "light": NSApp.appearance = NSAppearance(named: .aqua)
            case "dark": NSApp.appearance = NSAppearance(named: .darkAqua)
            default: break
            }
            if let p = ProcessInfo.processInfo.environment["BOTIQUIN_PAGE"], let page = Page(rawValue: p) { model.section = page }
            model.refresh()
            Snapshot.scheduleIfAsked {
                let to = ProcessInfo.processInfo.environment["BOTIQUIN_SCROLL"] ?? "top"
                if to != "none" { model.scrollTo = to }
            }
        }
    }
}

// MARK: - Sidebar

struct IconTile: View {
    let symbol: String
    let color: Color
    var size: CGFloat = 28

    var body: some View {
        RoundedRectangle(cornerRadius: size * 0.28, style: .continuous)
            .fill(color)
            .frame(width: size, height: size)
            .overlay(Image(systemName: symbol).font(.system(size: size * 0.5, weight: .semibold)).foregroundColor(.white))
            .accessibilityHidden(true)
    }
}

struct Sidebar: View {
    @ObservedObject var model: Model

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 10) {
                RoundedRectangle(cornerRadius: 8, style: .continuous).fill(Palette.green).frame(width: 30, height: 30)
                    .overlay(Image(systemName: "plus").font(.system(size: 16, weight: .heavy)).foregroundColor(Color(hex: 0x0C2614)))
                Text(Brand.name).font(.system(size: 16, weight: .heavy))
                Text("BETA").font(.system(size: 9.5, weight: .heavy)).tracking(0.6)
                    .foregroundColor(Palette.pillText(.warn))
                    .padding(.horizontal, 6).frame(height: 18)
                    .background(Capsule().fill(Palette.pillBackground(.warn)))
                    .help(L("This is a beta: it may have mistakes. Nothing is changed without asking you first."))
            }
            .padding(.horizontal, 8).padding(.top, 30).padding(.bottom, 16)

            ForEach(Page.allCases) { s in
                Button { model.section = s } label: {
                    HStack(spacing: 11) {
                        IconTile(symbol: s.symbol, color: s.color)
                        Text(s.title).font(.system(size: 13, weight: model.section == s ? .semibold : .medium))
                        Spacer(minLength: 0)
                        if s == .diagnosis && !model.problems.isEmpty {
                            Text("\(model.problems.count)").font(.system(size: 11, weight: .bold))
                                .foregroundColor(Color(hex: 0x2B1A00))
                                .padding(.horizontal, 6).frame(minWidth: 20, minHeight: 20)
                                .background(Capsule().fill(Palette.orange))
                        }
                    }
                    .padding(.horizontal, 8).frame(height: 42)
                    .foregroundColor(model.section == s ? Palette.sidebarCurrent : Palette.sidebarText)
                    .background(RoundedRectangle(cornerRadius: 10).fill(model.section == s ? Palette.sidebarSelected : .clear))
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
            Spacer()
            HStack(spacing: 10) {
                IconTile(symbol: "cpu", color: Palette.macTile, size: 32)
                VStack(alignment: .leading, spacing: 2) {
                    Text(Self.macName).font(.system(size: 13, weight: .semibold)).lineLimit(1)
                    Text(Self.chipName).font(.system(size: 12)).foregroundColor(Palette.sub)
                }
            }
            .padding(12).frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 12).fill(Palette.macCard))
            Text(L("Nothing leaves your Mac.")).font(.system(size: 11)).foregroundColor(Palette.footnote)
                .padding(.horizontal, 6).padding(.top, 6)
            HStack(spacing: 4) {
                Text(L("Version %@", Beta.version))
                Text("·")
                Button(L("Report a problem")) { NSWorkspace.shared.open(Beta.issues) }
                    .buttonStyle(.plain).foregroundColor(Palette.blue)
            }
            .font(.system(size: 11)).foregroundColor(Palette.footnote).padding(.horizontal, 6)
        }
        .padding(.horizontal, 12).padding(.bottom, 16)
        .frame(width: 236)
        .frame(maxHeight: .infinity)
        .background(Palette.sidebar)
    }

    private static let macName = ProcessInfo.processInfo.environment["BOTIQUIN_MAC_NAME"]
        ?? Host.current().localizedName ?? "Mac"

    private static let chipName: String = {
        var size = 0
        sysctlbyname("machdep.cpu.brand_string", nil, &size, nil, 0)
        var buf = [CChar](repeating: 0, count: max(size, 1))
        sysctlbyname("machdep.cpu.brand_string", &buf, &size, nil, 0)
        return String(cString: buf)
    }()
}

// MARK: - Small pieces

struct StatusPill: View {
    let status: Status
    var body: some View {
        HStack(spacing: 6) {
            Circle().fill(Palette.dot(status)).frame(width: 7, height: 7)
            Text(status.label).font(.system(size: 11.5, weight: .semibold)).lineLimit(1)
        }
        .foregroundColor(Palette.pillText(status))
        .padding(.horizontal, 10).frame(height: 24)
        .background(Capsule().fill(Palette.pillBackground(status)))
    }
}

struct Card<Content: View>: View {
    var padding: CGFloat = 16
    @ViewBuilder let content: Content
    var body: some View {
        content.padding(padding)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Palette.card))
    }
}

struct PillButton: View {
    let title: String
    var color: Color = Palette.accent
    var textColor: Color = .white
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            Text(title).font(.system(size: 12.5, weight: .semibold)).foregroundColor(textColor)
                .padding(.horizontal, 16).frame(maxWidth: .infinity).frame(height: 32)
                .background(Capsule().fill(color))
        }
        .buttonStyle(.plain)
    }
}

/// A plain ring, as in the design: value from 0 to 100.
struct Ring: View {
    let value: Double
    let color: Color
    let text: String
    var size: CGFloat = 84
    var line: CGFloat = 9
    var body: some View {
        ZStack {
            Circle().stroke(Palette.track, lineWidth: line)
            Circle().trim(from: 0, to: max(0.001, min(1, value / 100)))
                .stroke(color, style: StrokeStyle(lineWidth: line, lineCap: .round))
                .rotationEffect(.degrees(-90))
            Text(text).font(.system(size: size * 0.2, weight: .heavy)).monospacedDigit()
        }
        .frame(width: size, height: size)
        .accessibilityElement().accessibilityLabel(text)
    }
}

/// One segment per check, each in its own color: shows how many are fine without inventing a score.
struct SegmentRing: View {
    let statuses: [Status]
    var body: some View {
        let n = max(statuses.count, 1)
        let good = statuses.filter { $0 == .ok }.count
        ZStack {
            ForEach(Array(statuses.enumerated()), id: \.offset) { i, s in
                Circle()
                    .trim(from: CGFloat(i) / CGFloat(n) + 0.012, to: CGFloat(i + 1) / CGFloat(n) - 0.012)
                    .stroke(Palette.dot(s), lineWidth: 12)
                    .rotationEffect(.degrees(-90))
            }
            VStack(spacing: 0) {
                Text("\(good)/\(statuses.count)").font(.system(size: 28, weight: .heavy)).monospacedDigit()
                Text(L("good")).font(.system(size: 11, weight: .semibold)).foregroundColor(Palette.sub)
            }
        }
        .frame(width: 112, height: 112)
        .accessibilityElement()
        .accessibilityLabel(L("%d of %d good", good, statuses.count))
    }
}

struct ComingSoon: View {
    let section: Page
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(section.title).font(.system(size: 26, weight: .heavy))
            Text(L("This section is still being built. The design is ready in the mock-up."))
                .foregroundColor(Palette.sub)
        }
    }
}
