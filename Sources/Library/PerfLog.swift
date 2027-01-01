import Foundation
import Darwin
import QuartzCore
import Combine

/// On-device profiling without a Mac: samples the app's own CPU and memory once a
/// second, counts dropped frames from a display link, and appends each sample to a
/// CSV in Documents (pulled out via Files, since the app enables file sharing). It's
/// the server-log substitute for Instruments — run it before a change and after, and
/// the two files settle whether a thing actually got cheaper.
@MainActor
final class PerfLog: NSObject, ObservableObject {
    static let shared = PerfLog()

    @Published private(set) var isRunning = false
    /// Live readout for an optional on-screen overlay (cpu %, memory MB, hitches/s).
    @Published private(set) var cpu: Double = 0
    @Published private(set) var memoryMB: Double = 0
    @Published private(set) var hitchesPerSec: Int = 0
    @Published private(set) var currentFile: String?
    /// What the app is doing right now — the active screen, set by views on appear —
    /// so a CPU spike in the log reads as "88% while on Library", not a bare number.
    @Published private(set) var context: String = "—"

    private var timer: Timer?
    private var link: CADisplayLink?
    private var lastFrame: CFTimeInterval = 0
    private var hitchCount = 0
    private var handle: FileHandle?
    private let start = Date()

    private override init() { super.init() }

    func toggle() { isRunning ? stop() : startLogging() }

    /// The active screen, set by views via `.perfScreen(_:)`. Also drops a marker line
    /// so the log shows exactly when the screen changed.
    func setContext(_ s: String) {
        guard context != s else { return }
        context = s
        event("→ \(s)")
    }

    /// A one-off timestamped marker (play, scan start, download finish…) written right
    /// away, so discrete actions line up against the per-second samples.
    func event(_ name: String) {
        guard isRunning, let h = handle else { return }
        let line = String(format: "%.1f,,,,* %@\n", Date().timeIntervalSince(start), name)
        if let d = line.data(using: .utf8) { h.write(d) }
    }

    func startLogging() {
        guard !isRunning else { return }
        openFile()
        hitchCount = 0
        lastFrame = 0
        let l = CADisplayLink(target: self, selector: #selector(tick))
        l.add(to: .main, forMode: .common)
        link = l
        let t = Timer(timeInterval: 1.0, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.sample() }
        }
        RunLoop.main.add(t, forMode: .common)      // keeps sampling through scroll tracking
        timer = t
        isRunning = true
    }

    func stop() {
        timer?.invalidate(); timer = nil
        link?.invalidate(); link = nil
        try? handle?.close(); handle = nil
        isRunning = false
    }

    // A frame longer than ~1.5 display intervals counts as a dropped/janky frame.
    @objc private func tick(_ link: CADisplayLink) {
        if lastFrame != 0 {
            let dt = link.timestamp - lastFrame
            let target = link.duration > 0 ? link.duration : 1.0 / 60.0
            if dt > target * 1.5 { hitchCount += 1 }
        }
        lastFrame = link.timestamp
    }

    private func sample() {
        let c = PerfLog.cpuUsage()
        let m = PerfLog.memoryFootprintMB()
        let h = hitchCount; hitchCount = 0
        cpu = c; memoryMB = m; hitchesPerSec = h
        let line = String(format: "%.1f,%.1f,%.1f,%d,%@\n", Date().timeIntervalSince(start), c, m, h, context)
        if let data = line.data(using: .utf8) { handle?.write(data) }
    }

    private func openFile() {
        let fmt = DateFormatter(); fmt.dateFormat = "yyyyMMdd-HHmmss"
        let name = "perf-\(fmt.string(from: Date())).csv"
        let dir = (try? FileManager.default.url(for: .documentDirectory, in: .userDomainMask,
                                                appropriateFor: nil, create: true))
            ?? FileManager.default.temporaryDirectory
        let url = dir.appendingPathComponent(name)
        FileManager.default.createFile(atPath: url.path,
                                       contents: "elapsed_s,cpu_pct,mem_mb,hitches,context\n".data(using: .utf8))
        handle = try? FileHandle(forWritingTo: url)
        handle?.seekToEndOfFile()
        currentFile = name
    }

    // MARK: - Mach sampling

    /// The app's CPU use across all its threads, as a percentage (can exceed 100 on
    /// multiple cores). Sums each non-idle thread's cpu_usage.
    static func cpuUsage() -> Double {
        var threads: thread_act_array_t?
        var count = mach_msg_type_number_t(0)
        guard task_threads(mach_task_self_, &threads, &count) == KERN_SUCCESS, let list = threads else { return 0 }
        defer {
            vm_deallocate(mach_task_self_, vm_address_t(UInt(bitPattern: list)),
                          vm_size_t(Int(count) * MemoryLayout<thread_t>.stride))
        }
        var total = 0.0
        for i in 0..<Int(count) {
            var info = thread_basic_info()
            var n = mach_msg_type_number_t(THREAD_INFO_MAX)
            let kr = withUnsafeMutablePointer(to: &info) {
                $0.withMemoryRebound(to: integer_t.self, capacity: Int(n)) {
                    thread_info(list[i], thread_flavor_t(THREAD_BASIC_INFO), $0, &n)
                }
            }
            if kr == KERN_SUCCESS, info.flags & TH_FLAGS_IDLE == 0 {
                total += Double(info.cpu_usage) / Double(TH_USAGE_SCALE) * 100.0
            }
        }
        return total
    }

    /// Physical footprint in MB — the figure Xcode's memory gauge shows.
    static func memoryFootprintMB() -> Double {
        var info = task_vm_info_data_t()
        var count = mach_msg_type_number_t(MemoryLayout<task_vm_info_data_t>.size / MemoryLayout<integer_t>.size)
        let kr = withUnsafeMutablePointer(to: &info) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                task_info(mach_task_self_, task_flavor_t(TASK_VM_INFO), $0, &count)
            }
        }
        guard kr == KERN_SUCCESS else { return 0 }
        return Double(info.phys_footprint) / 1024.0 / 1024.0
    }
}
