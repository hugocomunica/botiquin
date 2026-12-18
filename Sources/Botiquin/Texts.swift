import Foundation

/// Text in the Mac's language. The key is the English text; translations live in
/// Resources/<language>.lproj/Localizable.strings. A missing translation shows in English.
func L(_ key: String, _ args: CVarArg...) -> String {
    let t = NSLocalizedString(key, comment: "")
    return args.isEmpty ? t : String(format: t, arguments: args)
}

private let decimalMark = Locale.current.decimalSeparator ?? "."

func decimal(_ v: Double, _ digits: Int = 1) -> String {
    String(format: "%.\(digits)f", v).replacingOccurrences(of: ".", with: decimalMark)
}

/// "18 GB" (or "350 MB" when small) with the Mac's own units (decimal GB, like Finder).
func bytesText(_ bytes: Int64) -> String {
    let f = ByteCountFormatter()
    f.countStyle = .file
    f.allowedUnits = [.useMB, .useGB, .useTB]
    return f.string(fromByteCount: bytes)
}
