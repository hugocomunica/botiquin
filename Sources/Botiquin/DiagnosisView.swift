import SwiftUI

struct DiagnosisView: View {
    @ObservedObject var model: Model

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack(alignment: .firstTextBaseline) {
                VStack(alignment: .leading, spacing: 5) {
                    Text(L("Diagnosis")).font(.system(size: 26, weight: .heavy))
                    Text(Self.today)
                        .foregroundColor(Palette.sub)
                }
                Spacer()
                if !model.checks.isEmpty {
                    PillButton(title: model.reportCopied ? L("Copied") : L("Copy report"), color: Palette.selected, textColor: Palette.text) {
                        Report.copy(model.checks)
                        model.reportCopied = true
                        DispatchQueue.main.asyncAfter(deadline: .now() + 2) { model.reportCopied = false }
                    }
                    .frame(width: 170)
                }
            }
            if model.checks.isEmpty {
                HStack(spacing: 10) { ProgressView().controlSize(.small); Text(L("Checking your Mac…")) }
                    .foregroundColor(Palette.sub).padding(.top, 40)
            } else {
                topRow
                middleRow
                if !model.problems.isEmpty { toDo }
                MacCrashCard(events: model.macCrashes)
                CrashCard(groups: model.crashes)
                StartupCard(items: model.startup, showAll: $model.showAllStartup).id("startup")
            }
        }
    }

    /// "Viernes, 18 de diciembre": only the first letter in capitals.
    private static var today: String {
        let t = Date().formatted(.dateTime.weekday(.wide).day().month(.wide))
        return t.prefix(1).uppercased() + t.dropFirst()
    }

    // MARK: Rings

    private var topRow: some View {
        HStack(alignment: .top, spacing: 14) {
            Card(padding: 20) {
                HStack(spacing: 22) {
                    SegmentRing(statuses: model.checks.map(\.status))
                    VStack(alignment: .leading, spacing: 6) {
                        Text(model.running ? L("Checking…") : L("Checked when opened"))
                            .font(.system(size: 12)).foregroundColor(Palette.sub)
                        Text(headline).font(.system(size: 22, weight: .heavy)).fixedSize(horizontal: false, vertical: true)
                        Text(summary).foregroundColor(Palette.body).fixedSize(horizontal: false, vertical: true)
                        PillButton(title: L("Check again")) { model.refresh() }
                            .frame(width: 170).padding(.top, 6).disabled(model.running)
                    }
                }
            }
            .frame(minWidth: 360)
            ringCard(.disk, color: Palette.cyan, label: L("Disk"))
            ringCard(.space, color: Palette.purple, label: L("Space"))
            if model.check(.battery) != nil { ringCard(.battery, color: Palette.green, label: L("Battery")) }
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    private func ringCard(_ a: Area, color: Color, label: String) -> some View {
        let c = model.check(a)
        let text = c?.value.map { "\(Int($0.rounded())) %" } ?? (c?.status == .ok ? "✓" : "?")
        return Card(padding: 16) {
            VStack(spacing: 6) {
                Ring(value: c?.value ?? (c?.status == .ok ? 100 : 0), color: color, text: text)
                Text(label).font(.system(size: 14, weight: .bold)).padding(.top, 2)
                Text(c?.title ?? "").font(.system(size: 12))
                    .foregroundColor(c?.status == .ok ? Palette.sub : Palette.pillText(c?.status ?? .unknown))
                    .multilineTextAlignment(.center)
            }
            .frame(maxWidth: .infinity)
        }
    }

    private var headline: String {
        let worst = model.checks.map(\.status).max() ?? .ok
        switch worst {
        case .ok, .unknown: return L("All good")
        case .warn: return L("Mostly good")
        case .bad: return L("Needs attention")
        }
    }

    private var summary: String {
        let bad = model.checks.filter { $0.status == .bad }.count
        let warn = model.checks.filter { $0.status == .warn }.count
        if bad == 0 && warn == 0 { return L("Nothing to do for now.") }
        return L("%d important and %d to look at.", bad, warn)
    }

    // MARK: Small cards

    private var middleRow: some View {
        HStack(alignment: .top, spacing: 14) {
            smallCard(.speed, symbol: "speedometer", color: Palette.blue, label: L("Speed"))
            smallCard(.startup, symbol: "power", color: Palette.pink, label: L("At startup"))
            smallCard(.security, symbol: "lock.shield", color: Palette.indigo, label: L("Security"))
            smallCard(.backup, symbol: "clock.arrow.circlepath", color: Palette.green, label: L("Backups"))
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    private func smallCard(_ a: Area, symbol: String, color: Color, label: String) -> some View {
        let c = model.check(a)
        return Card(padding: 14) {
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 8) {
                    IconTile(symbol: symbol, color: color, size: 24)
                    Text(label).foregroundColor(Palette.sub).lineLimit(1)
                    Spacer(minLength: 4)
                    if let c { StatusPill(status: c.status) }
                }
                Text(c?.title ?? "").font(.system(size: 18, weight: .heavy)).lineLimit(2)
                Text(c?.detail ?? "").font(.system(size: 11.5)).foregroundColor(Palette.sub)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    // MARK: What to do

    private var toDo: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(L("What to do")).font(.system(size: 15, weight: .bold)).padding(16)
            ForEach(model.problems) { c in
                Rectangle().fill(Palette.line).frame(height: 1)
                HStack(spacing: 14) {
                    IconTile(symbol: symbol(c.area), color: color(c.area), size: 34)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(c.title).font(.system(size: 13.5, weight: .semibold))
                        Text(c.detail).font(.system(size: 12)).foregroundColor(Palette.sub)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer(minLength: 8)
                    // Fixed columns, so the labels and buttons line up from row to row.
                    HStack { StatusPill(status: c.status); Spacer(minLength: 0) }.frame(width: 110)
                    PillButton(title: action(c.area).0, color: c.status == .bad ? Palette.danger : Palette.accent) {
                        if c.area == .startup {
                            model.scrollTo = "startup"
                        } else {
                            model.section = action(c.area).1
                        }
                    }
                    .frame(width: 170)
                }
                .padding(.horizontal, 16).padding(.vertical, 12)
            }
        }
        .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Palette.card))
    }

    private func symbol(_ a: Area) -> String {
        switch a {
        case .disk: return "internaldrive"; case .space: return "shippingbox"; case .battery: return "battery.75"
        case .speed: return "speedometer"; case .startup: return "power"; case .security: return "lock.shield"
        case .backup: return "clock.arrow.circlepath"
        }
    }
    private func color(_ a: Area) -> Color {
        switch a {
        case .disk: return Palette.orange; case .space: return Palette.purple; case .battery: return Palette.green
        case .speed: return Palette.blue; case .startup: return Palette.pink; case .security: return Palette.indigo
        case .backup: return Palette.red
        }
    }
    private func action(_ a: Area) -> (String, Page) {
        switch a {
        case .disk: return (L("See disks"), .disks)
        case .space: return (L("Free up space"), .space)
        case .backup: return (L("How to back up"), .firstAid)
        case .startup: return (L("See which"), .repair)
        default: return (L("See more"), .repair)
        }
    }
}
