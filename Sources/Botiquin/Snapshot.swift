import AppKit

/// For the README pictures only: `BOTIQUIN_SNAPSHOT=/path/shot.png` sizes the window, waits for the page to
/// load, saves the window as a PNG (at 2×) and quits. Nothing else changes.
enum Snapshot {
    static func scheduleIfAsked(beforeCapture: @escaping () -> Void) {
        guard let path = ProcessInfo.processInfo.environment["BOTIQUIN_SNAPSHOT"], !path.isEmpty else { return }
        let wait = Double(ProcessInfo.processInfo.environment["BOTIQUIN_SNAPSHOT_WAIT"] ?? "") ?? 8
        let height = Double(ProcessInfo.processInfo.environment["BOTIQUIN_SNAPSHOT_HEIGHT"] ?? "") ?? 860
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
            NSApp.windows.first?.setContentSize(NSSize(width: 1240, height: height))
            NSApp.windows.first?.center()
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + wait - 1.5) { beforeCapture() }
        DispatchQueue.main.asyncAfter(deadline: .now() + wait) {
            if let view = NSApp.windows.first?.contentView {
                let rect = view.bounds
                let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(rect.width * 2), pixelsHigh: Int(rect.height * 2),
                                           bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                                           colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
                rep.size = rect.size
                view.cacheDisplay(in: rect, to: rep)
                try? rep.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: path))
            }
            exit(0)
        }
    }
}
