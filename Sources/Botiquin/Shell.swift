import Foundation

/// Runs a system tool and returns what it prints, or nil if it fails or takes too long.
/// Only read-only tools are used here: nothing in the diagnosis changes the Mac.
func run(_ path: String, _ args: [String] = [], timeout: TimeInterval = 8, mergeErrors: Bool = false) -> String? {
    guard FileManager.default.isExecutableFile(atPath: path) else { return nil }
    let p = Process()
    p.executableURL = URL(fileURLWithPath: path)
    p.arguments = args
    let out = Pipe()
    p.standardOutput = out
    p.standardError = mergeErrors ? out : Pipe()
    do { try p.run() } catch { return nil }
    let deadline = Date().addingTimeInterval(timeout)
    while p.isRunning && Date() < deadline { Thread.sleep(forTimeInterval: 0.05) }
    if p.isRunning { p.terminate(); return nil }
    let data = out.fileHandleForReading.readDataToEndOfFile()
    return String(data: data, encoding: .utf8)
}

/// Reads a property list printed by a tool such as `diskutil info -plist`.
func runPlist(_ path: String, _ args: [String]) -> [String: Any]? {
    guard let s = run(path, args), let d = s.data(using: .utf8) else { return nil }
    return (try? PropertyListSerialization.propertyList(from: d, format: nil)) as? [String: Any]
}
