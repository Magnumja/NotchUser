import Foundation
import Combine

/// Audio timestamps are protected by the wake listener's audio lock.
struct NusyAudioHealth {
    let started: Date
    private(set) var lastFrame: Date?
    private(set) var peak: Float = 0
    mutating func recordFrame(at now: Date, peak: Float) {
        lastFrame = now
        self.peak = peak
    }
    mutating func recognitionAnswered() {}
    func needsRecovery(at now: Date, engineRunning: Bool) -> Bool {
        if !engineRunning { return true }
        if now.timeIntervalSince(lastFrame ?? started) > 3 { return true }
        // Energy alone can be music or fans. Speech errors and the 50 s renewal handle ASR.
        return false
    }
}

/// Only the explicit hearing test retains the latest transcription, in memory.
final class NusyHearing: ObservableObject {
    static let shared = NusyHearing()
    enum State: String { case off, starting, listening, paused, recovering, unavailable }
    @Published var state: State = .off
    @Published var problem: String?
    @Published var receivesAudio = false
    @Published var level: Float = 0
    @Published var isTesting = false
    @Published private(set) var transcript = ""
    @Published var microphone = "Aguardando captura"
    @Published var sampleRate: Double = 0
    @Published var rawRMS: Float = 0
    @Published var activity = false
    @Published var droppedBuffers = 0
    @Published var acousticScore: Float = 0
    @Published var threshold: Float?
    @Published var mode = "Apple local · fallback textual"
    @Published var detections = 0
    @Published var delayMS: Double?
    @Published var resources = "—"
    /// Main-thread UI visibility; capture and wake recognition never depend on this flag.
    var diagnosticsVisible = false {
        didSet { if diagnosticsVisible && !oldValue { NusyResourceUsage.shared.reset() } }
    }
    private var timeout: DispatchWorkItem?
    func beginTest() {
        endTest()
        isTesting = true
        let item = DispatchWorkItem { [weak self] in self?.endTest() }
        timeout = item
        DispatchQueue.main.asyncAfter(deadline: .now() + 20, execute: item)
    }
    func receive(_ text: String) { if isTesting { transcript = text } }
    func publishDiagnostics(rms: Float, active: Bool, dropped: Int, sampleRate rate: Double, resources readResources: () -> String) {
        guard diagnosticsVisible || isTesting else { return }
        if rawRMS != rms { rawRMS = rms }
        if activity != active { activity = active }
        if droppedBuffers != dropped { droppedBuffers = dropped }
        if sampleRate != rate { sampleRate = rate }
        let snapshot = readResources()
        if resources != snapshot { resources = snapshot }
    }
    func endTest() {
        timeout?.cancel(); timeout = nil
        isTesting = false; transcript = ""; level = 0
    }
}

/// Process deltas are diagnostic snapshots, not a controlled recognition benchmark.
final class NusyResourceUsage {
    static let shared = NusyResourceUsage()
    private var lastWall = Date()
    private var lastCPU: Double = 0
    func reset() { lastWall = Date(); lastCPU = 0 }
    func sample() -> String {
        var usage = rusage()
        guard getrusage(RUSAGE_SELF, &usage) == 0 else { return "—" }
        let cpu = Double(usage.ru_utime.tv_sec + usage.ru_stime.tv_sec) + Double(usage.ru_utime.tv_usec + usage.ru_stime.tv_usec) / 1e6
        let now = Date(), elapsed = now.timeIntervalSince(lastWall)
        defer { lastCPU = cpu; lastWall = now }
        let percent = lastCPU == 0 ? 0 : max(0, (cpu - lastCPU) / max(0.001, elapsed) * 100)
        var info = mach_task_basic_info()
        var count = mach_msg_type_number_t(MemoryLayout<mach_task_basic_info>.size / MemoryLayout<natural_t>.size)
        let status = withUnsafeMutablePointer(to: &info) { ptr in
            ptr.withMemoryRebound(to: integer_t.self, capacity: Int(count)) { task_info(mach_task_self_, task_flavor_t(MACH_TASK_BASIC_INFO), $0, &count) }
        }
        return String(format: "CPU %.1f%% · RAM %.0f MB", percent, status == KERN_SUCCESS ? Double(info.resident_size) / 1048576 : 0)
    }
}
