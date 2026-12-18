import Foundation

/// Text in the Mac's language. The key is the English text; translations live in
/// Resources/<language>.lproj/Localizable.strings. A missing translation shows in English.
func L(_ key: String, _ args: CVarArg...) -> String {
    var t = NSLocalizedString(key, comment: "")
    if Brand.name != "Botiquín" { t = t.replacingOccurrences(of: "Botiquín", with: Brand.name) }
    return args.isEmpty ? t : String(format: t, arguments: args)
}

/// The app's name in the Mac's language. Texts say "Botiquín" and it is swapped for this name.
/// To rename it in English, change only "app.name" in en.lproj/Localizable.strings (and InfoPlist.strings).
enum Brand {
    static let name = NSLocalizedString("app.name", value: "Botiquín", comment: "")
    static let tagline = NSLocalizedString("app.tagline", value: "", comment: "")
}

private let decimalMark = Locale.current.decimalSeparator ?? "."

func decimal(_ v: Double, _ digits: Int = 1) -> String {
    String(format: "%.\(digits)f", v).replacingOccurrences(of: ".", with: decimalMark)
}

/// "18 GB" (or "350 MB" when small) with the Mac's own units (decimal GB, like Finder).
func bytesText(_ bytes: Int64) -> String {
    let f = ByteCountFormatter()
    f.countStyle = .file
    f.allowsNonnumericFormatting = false   // "0 KB", not "Zero KB"
    f.allowedUnits = [.useMB, .useGB, .useTB]
    return f.string(fromByteCount: bytes)
}
