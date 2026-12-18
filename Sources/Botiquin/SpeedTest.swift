import SwiftUI

// MARK: - Disk speed: writes one temporary file, reads it back, then deletes it. Nothing else is touched.

struct SpeedResult {
    let write: Double   // MB/s (decimal, like Finder)
    let read: Double
    let size: Int64
}

enum SpeedTester {
    /// Where to put the temporary file for a volume. The startup disk's "/" is read-only, so its test file
    /// goes to the app's temporary folder, which is on the same disk.
    static func folder(for volume: Volume) -> URL? {
        if volume.id == "/" { return FileManager.default.temporaryDirectory }
        let url = URL(fileURLWithPath: volume.id, isDirectory: true)
        return FileManager.default.isWritableFile(atPath: url.path) ? url : nil
    }

    enum Failure: Error { case noSpace, notWritable, io(String) }

    static func run(in dir: URL, free: Int64) -> Result<SpeedResult, Failure> {
        let size: Int64 = free > 20_000_000_000 ? 1 << 30 : (free > 3_000_000_000 ? 256 << 20 : 0)
        guard size > 0 else { return .failure(.noSpace) }
        let file = dir.appendingPathComponent(".botiquin-speed-\(UUID().uuidString).tmp")
        defer { unlink(file.path) }

        let chunk = 8 << 20
        let buf = UnsafeMutableRawPointer.allocate(byteCount: chunk, alignment: 4096)
        defer { buf.deallocate() }
        arc4random_buf(buf, chunk)

        // Write
        let w = open(file.path, O_CREAT | O_WRONLY | O_TRUNC, 0o600)
        guard w >= 0 else { return .failure(errno == EACCES || errno == EROFS || errno == EPERM ? .notWritable : .io(String(cString: strerror(errno)))) }
        _ = fcntl(w, F_NOCACHE, 1)
        var start = DispatchTime.now()
        var done: Int64 = 0
        while done < size {
            let n = write(w, buf, chunk)
            if n <= 0 { let e = String(cString: strerror(errno)); close(w); return .failure(.io(e)) }
            done += Int64(n)
        }
        _ = fcntl(w, F_FULLFSYNC)
        close(w)
        let writeSecs = seconds(since: start)

        // Read
        let r = open(file.path, O_RDONLY)
        guard r >= 0 else { return .failure(.io(String(cString: strerror(errno)))) }
        _ = fcntl(r, F_NOCACHE, 1)
        start = DispatchTime.now()
        done = 0
        while true {
            let n = read(r, buf, chunk)
            if n < 0 { let e = String(cString: strerror(errno)); close(r); return .failure(.io(e)) }
            if n == 0 { break }
            done += Int64(n)
        }
        close(r)
        let readSecs = seconds(since: start)

        return .success(SpeedResult(write: Double(size) / 1_000_000 / writeSecs,
                                    read: Double(done) / 1_000_000 / readSecs, size: size))
    }

    private static func seconds(since t: DispatchTime) -> Double {
        max(Double(DispatchTime.now().uptimeNanoseconds - t.uptimeNanoseconds) / 1e9, 0.001)
    }
}

final class SpeedModel: ObservableObject {
    @Published var running = false
    @Published var result: SpeedResult?
    @Published var error: String?

    func start(_ volume: Volume) {
        guard !running else { return }
        guard let dir = SpeedTester.folder(for: volume) else {
            error = L("This disk can't be written to, so its speed can't be tested.")
            return
        }
        running = true
        error = nil
        result = nil
        let free = volume.free
        Task.detached(priority: .userInitiated) {
            let r = SpeedTester.run(in: dir, free: free)
            await MainActor.run {
                self.running = false
                switch r {
                case .success(let s): self.result = s
                case .failure(.noSpace): self.error = L("Not enough free space for the test (it needs about 3 GB free).")
                case .failure(.notWritable): self.error = L("This disk can't be written to, so its speed can't be tested.")
                case .failure(.io(let e)): self.error = L("The test failed: %@", e)
                }
            }
        }
    }
}

struct SpeedLine: View {
    let disk: PhysicalDisk
    @StateObject private var model = SpeedModel()

    private var volume: Volume? {
        disk.volumes.first { $0.id == "/" } ?? disk.volumes.first { SpeedTester.folder(for: $0) != nil } ?? disk.volumes.first
    }

    var body: some View {
        if let v = volume {
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 8) {
                    Image(systemName: "gauge.with.dots.needle.67percent").foregroundColor(Palette.sub)
                    if model.running {
                        ProgressView().controlSize(.small)
                        Text(L("Testing… (a few seconds)")).font(.system(size: 12)).foregroundColor(Palette.sub)
                    } else if let r = model.result {
                        fact(L("Write %@", speed(r.write)))
                        fact(L("Read %@", speed(r.read)))
                    } else {
                        Text(L("Speed not tested")).font(.system(size: 12)).foregroundColor(Palette.sub)
                    }
                    Spacer()
                    SmallButton(symbol: "play.fill", title: model.result == nil ? L("Test speed") : L("Test again"),
                                enabled: !model.running) { model.start(v) }
                }
                if let r = model.result {
                    Text(L("Tested with a %@ file on %@, deleted at the end. %@", bytesText(r.size), v.name, reference))
                        .font(.system(size: 11.5)).foregroundColor(Palette.sub).fixedSize(horizontal: false, vertical: true)
                } else if let e = model.error {
                    Text(e).font(.system(size: 11.5)).foregroundColor(Palette.pillText(.warn))
                } else if !model.running {
                    Text(L("Writes a temporary file, reads it back and deletes it. Nothing of yours is touched."))
                        .font(.system(size: 11.5)).foregroundColor(Palette.sub)
                }
            }
        }
    }

    /// What is normal for this kind of disk, so the numbers mean something.
    private var reference: String {
        if disk.isInternal { return L("Normal for a Mac's built-in SSD: 1,000 MB/s or more (Macs with 256 GB are slower at writing).") }
        if disk.solid == false { return L("Normal for a hard disk: 100 to 250 MB/s.") }
        if disk.bus == "USB" { return L("Normal over USB: 400 to 1,000 MB/s for an SSD; much less means a slow cable or port.") }
        return L("Normal for an external SSD over Thunderbolt: 1,000 MB/s or more.")
    }

    private func speed(_ v: Double) -> String {
        let f = NumberFormatter()
        f.numberStyle = .decimal
        f.maximumFractionDigits = 0
        return (f.string(from: NSNumber(value: v)) ?? "\(Int(v))") + " MB/s"
    }

    private func fact(_ text: String) -> some View {
        Text(text).font(.system(size: 12, weight: .semibold)).lineLimit(1)
            .padding(.horizontal, 10).frame(height: 24)
            .background(Capsule().fill(Palette.selected))
    }
}
