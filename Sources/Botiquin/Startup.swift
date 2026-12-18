import SwiftUI
import Security

// MARK: - What starts on its own, and who signed it. Read only: nothing is turned off or removed.

struct StartupItem: Identifiable {
    enum Signer: Equatable {
        case signed(String)   // developer name from the certificate
        case apple
        case unsigned
        case adhoc            // signed on the Mac itself, with no developer behind it
        case broken           // signed, but the signature no longer matches the file
        case missing          // the program it points to is not there any more
        case unreadable       // macOS doesn't let us read the item

        /// Worth a look: shown first and marked.
        var flagged: Bool { [.unsigned, .adhoc, .broken].contains(self) }
    }

    var id: String { plist.path }
    let plist: URL
    let program: String?
    let signer: Signer

    var name: String {
        if let p = program {
            let parts = p.split(separator: "/")
            if let app = parts.last(where: { $0.hasSuffix(".app") }) { return String(app.dropLast(4)) }
            if let last = parts.last { return String(last) }
        }
        return plist.deletingPathExtension().lastPathComponent
    }
}

enum StartupReader {
    static func read() -> [StartupItem] {
        Diagnosis.startupItems().map { url in
            guard let data = try? Data(contentsOf: url),
                  let dict = (try? PropertyListSerialization.propertyList(from: data, format: nil)) as? [String: Any] else {
                return StartupItem(plist: url, program: nil, signer: .unreadable)
            }
            let program = dict["Program"] as? String ?? (dict["ProgramArguments"] as? [String])?.first
            guard let p = program, !p.isEmpty else { return StartupItem(plist: url, program: nil, signer: .missing) }
            guard FileManager.default.fileExists(atPath: p) else { return StartupItem(plist: url, program: p, signer: .missing) }
            return StartupItem(plist: url, program: p, signer: signer(p))
        }
        .sorted { a, b in
            if a.signer.flagged != b.signer.flagged { return a.signer.flagged }
            return a.name.localizedCaseInsensitiveCompare(b.name) == .orderedAscending
        }
    }

    static func signer(_ path: String) -> StartupItem.Signer {
        var code: SecStaticCode?
        guard SecStaticCodeCreateWithPath(URL(fileURLWithPath: path) as CFURL, [], &code) == errSecSuccess, let code else {
            return .unsigned
        }
        let valid = SecStaticCodeCheckValidity(code, [], nil)
        if valid == errSecCSUnsigned { return .unsigned }
        var info: CFDictionary?
        SecCodeCopySigningInformation(code, SecCSFlags(rawValue: kSecCSSigningInformation), &info)
        let dict = info as? [String: Any] ?? [:]
        let certs = dict[kSecCodeInfoCertificates as String] as? [SecCertificate] ?? []
        guard let first = certs.first else { return valid == errSecSuccess ? .adhoc : .broken }
        if valid != errSecSuccess { return .broken }
        let summary = (SecCertificateCopySubjectSummary(first) as String?) ?? ""
        if summary.hasPrefix("Software Signing") || summary.hasPrefix("Apple ") && !summary.contains(":") { return .apple }
        return .signed(developer(summary))
    }

    /// "Developer ID Application: Adobe Inc. (JQ525L2MZD)" → "Adobe Inc."
    static func developer(_ summary: String) -> String {
        var s = Substring(summary)
        if let r = s.range(of: ": ") { s = s[r.upperBound...] }
        if let r = s.range(of: " (", options: .backwards) { s = s[..<r.lowerBound] }
        return String(s)
    }
}

struct StartupCard: View {
    let items: [StartupItem]?
    @Binding var showAll: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 12) {
                IconTile(symbol: "power", color: Palette.pink, size: 34)
                VStack(alignment: .leading, spacing: 2) {
                    Text(L("What starts on its own")).font(.system(size: 15, weight: .bold))
                    Text(subtitle).font(.system(size: 12)).foregroundColor(Palette.sub)
                }
                Spacer()
                if let items, !items.isEmpty {
                    SmallButton(symbol: showAll ? "chevron.up" : "chevron.down",
                                title: showAll ? L("Show less") : L("See all %d", items.count)) { showAll.toggle() }
                }
            }
            .padding(16)
            Text(L("Programs that macOS starts by itself, apart from Apple's own. Most come from apps you installed. One without a known developer is worth a look: it may be left over from an old app, or something you did not install."))
                .font(.system(size: 12)).foregroundColor(Color(hex: 0xC7CAD3))
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, 16).padding(.bottom, 12)

            if let items {
                ForEach(shown(items)) { item in
                    Rectangle().fill(Palette.line).frame(height: 1)
                    HStack(spacing: 12) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(item.name).font(.system(size: 13, weight: .semibold)).lineLimit(1)
                            Text(item.plist.lastPathComponent).font(.system(size: 11)).foregroundColor(Palette.sub)
                                .lineLimit(1).truncationMode(.middle)
                        }
                        Spacer(minLength: 8)
                        signerLabel(item.signer)
                        SmallButton(symbol: "folder", title: nil) {
                            NSWorkspace.shared.activateFileViewerSelecting([item.plist])
                        }
                        .accessibilityLabel(L("Show in Finder"))
                    }
                    .padding(.horizontal, 16).padding(.vertical, 9)
                }
                if !showAll && items.count > shown(items).count {
                    Rectangle().fill(Palette.line).frame(height: 1)
                    Text(L("%d more, all signed by a known developer.", items.count - shown(items).count))
                        .font(.system(size: 12)).foregroundColor(Palette.sub).padding(.horizontal, 16).padding(.vertical, 10)
                }
            } else {
                Rectangle().fill(Palette.line).frame(height: 1)
                HStack(spacing: 8) { ProgressView().controlSize(.small); Text(L("Checking signatures…")) }
                    .font(.system(size: 12)).foregroundColor(Palette.sub).padding(16)
            }
        }
        .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Palette.card))
    }

    private var subtitle: String {
        guard let items else { return "" }
        let n = items.filter { $0.signer.flagged }.count
        if n == 0 { return L("%d items · all with a known developer", items.count) }
        return n == 1 ? L("%d items · 1 without a known developer", items.count)
                      : L("%d items · %d without a known developer", items.count, n)
    }

    /// Flagged, missing and unreadable ones always; the signed ones only when "See all" is on.
    private func shown(_ items: [StartupItem]) -> [StartupItem] {
        showAll ? items : items.filter {
            switch $0.signer { case .signed, .apple: return false; default: return true }
        }
    }

    @ViewBuilder private func signerLabel(_ s: StartupItem.Signer) -> some View {
        switch s {
        case .signed(let dev): Text(dev).font(.system(size: 12)).foregroundColor(Palette.sub).lineLimit(1)
        case .apple: Text("Apple").font(.system(size: 12)).foregroundColor(Palette.sub)
        case .unsigned: pill(L("Not signed"), .warn)
        case .adhoc: pill(L("No known developer"), .warn)
        case .broken: pill(L("Signature doesn't match"), .warn)
        case .missing: pill(L("Program no longer there"), .unknown)
        case .unreadable: pill(L("Protected: can't read it"), .unknown)
        }
    }

    private func pill(_ text: String, _ status: Status) -> some View {
        Text(text).font(.system(size: 11.5, weight: .semibold)).lineLimit(1)
            .foregroundColor(Palette.pillText(status))
            .padding(.horizontal, 10).frame(height: 24)
            .background(Capsule().fill(Palette.pillBackground(status)))
    }
}
