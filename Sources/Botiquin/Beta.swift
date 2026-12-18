import Foundation

enum Beta {
    static var version: String {
        let v = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "0.9"
        return v + " beta"
    }
    static let issues = URL(string: "https://github.com/hugocomunica/botiquin/issues")!
}
