import Foundation
import AVFoundation
import AppKit
import CoreAudio

/// Single physical input for wake, command bar and both teaching flows.
/// Consumer callbacks and conversion run on `worker`; only a bounded PCM copy runs in the tap.
final class NusyAudioCapture {
    static let shared = NusyAudioCapture()
    let engine = AVAudioEngine()
    let worker = DispatchQueue(label: "io.github.notchuser.audio", qos: .userInitiated)
    private struct Consumer { let priority: Int; let callback: ((AVAudioPCMBuffer, [Float], Int64) -> Void)? }
    private var consumers: [String: Consumer] = [:] // worker owned
    private(set) var ring = NusyAudioRing()
    private var tapped = false
    private var sequence = 0
    private var activity = NusyVoiceActivity()
    private let activityLock = NSLock()
    private var lastVoice: Date?
    /// Auxiliary endpoint hint, never a gate on capture or wake-word recognition.
    var voiceIsRecent: Bool {
        activityLock.lock(); defer { activityLock.unlock() }
        return lastVoice.map { Date().timeIntervalSince($0) < 0.22 } ?? false
    }
    private var lastPublication = Date.distantPast
    private var interruptions: [NSObjectProtocol] = []
    private let output = NusyAudioPreprocessor.format

    private final class Pool {
        let lock = NSLock()
        var free: [AVAudioPCMBuffer]
        init(format: AVAudioFormat) {
            free = (0..<16).compactMap { _ in AVAudioPCMBuffer(pcmFormat: format, frameCapacity: 8192) }
        }
        func take() -> AVAudioPCMBuffer? {
            // Never wait on the audio callback for analysis to finish.
            guard lock.try() else { return nil }
            defer { lock.unlock() }
            guard let buffer = free.popLast() else { return nil }
            return buffer
        }
        func put(_ buffer: AVAudioPCMBuffer) { lock.lock(); free.append(buffer); lock.unlock() }
    }

    /// Main thread. Existing wake lease can stay parked while a higher priority flow takes over.
    func subscribe(_ key: String, priority: Int, callback: ((AVAudioPCMBuffer, [Float], Int64) -> Void)?) throws {
        precondition(Thread.isMainThread)
        guard AVCaptureDevice.authorizationStatus(for: .audio) == .authorized else {
            throw NSError(domain: "NusyAudio", code: 1, userInfo: [NSLocalizedDescriptionKey: "Microfone não autorizado."])
        }
        worker.sync { consumers[key] = Consumer(priority: priority, callback: callback) }
        do { if !engine.isRunning { try start() } }
        catch { unsubscribe(key); throw error }
    }
    func unsubscribe(_ key: String, keepAlive: Bool = false) {
        precondition(Thread.isMainThread)
        let empty = worker.sync { () -> Bool in
            if keepAlive, consumers[key] != nil { consumers[key] = Consumer(priority: -1, callback: nil) }
            else { consumers.removeValue(forKey: key) }
            return consumers.isEmpty
        }
        if empty { stop() }
    }
    /// Atomic history replay + sink replacement, ordered with incoming buffers.
    func perform(_ action: @escaping (NusyAudioRing, AVAudioFormat) -> Void) {
        worker.async { action(self.ring, self.output) }
    }
    static func buffer(_ samples: [Float], format: AVAudioFormat) -> AVAudioPCMBuffer? {
        guard !samples.isEmpty, let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(samples.count)), let dest = buffer.floatChannelData?[0] else { return nil }
        buffer.frameLength = AVAudioFrameCount(samples.count)
        samples.withUnsafeBufferPointer { dest.update(from: $0.baseAddress!, count: $0.count) }
        return buffer
    }
    private func start() throws {
        stopHardware()
        let input = engine.inputNode, format = input.outputFormat(forBus: 0)
        guard format.sampleRate > 0, format.channelCount > 0,
              let converter = NusyAudioPreprocessor(input: format) else {
            throw NSError(domain: "NusyAudio", code: 2, userInfo: [NSLocalizedDescriptionKey: "Formato de microfone indisponível."])
        }
        NusyHearing.shared.microphone = Self.defaultMicrophoneName()
        let id = worker.sync { sequence += 1; return sequence }
        let pool = Pool(format: format)
        var poolMissed = 0 // tap-owned; exact losses are copied into the next queued packet
        var droppedTotal = 0 // worker-owned
        worker.sync { ring.discontinuity(); activity = NusyVoiceActivity() }
        input.installTap(onBus: 0, bufferSize: 1024, format: format) { [weak self] source, _ in
            guard let self, source.frameLength <= 8192, let copy = pool.take() else { poolMissed += 1; return }
            copy.frameLength = source.frameLength
            let src = UnsafeMutableAudioBufferListPointer(source.mutableAudioBufferList)
            let dst = UnsafeMutableAudioBufferListPointer(copy.mutableAudioBufferList)
            for i in 0..<min(src.count, dst.count) {
                if let a = src[i].mData, let b = dst[i].mData { memcpy(b, a, Int(src[i].mDataByteSize)); dst[i].mDataByteSize = src[i].mDataByteSize }
            }
            let gap = poolMissed; poolMissed = 0
            self.worker.async {
                defer { pool.put(copy) }
                guard self.sequence == id else { return }
                if gap > 0 { droppedTotal += gap; self.ring.discontinuity(); converter.reset() }
                guard let canonical = converter.process(copy), let data = canonical.floatChannelData?[0] else {
                    self.ring.discontinuity(); return
                }
                let samples = Array(UnsafeBufferPointer(start: data, count: Int(canonical.frameLength)))
                self.ring.append(samples)
                let rms = sqrt(samples.reduce(Float(0)) { $0 + $1 * $1 } / Float(samples.count))
                let active = self.activity.update(rms: rms)
                if rms > max(0.001, self.activity.noiseRMS * 2.5) {
                    self.activityLock.lock(); self.lastVoice = Date(); self.activityLock.unlock()
                }
                if Date().timeIntervalSince(self.lastPublication) >= 1 {
                    self.lastPublication = Date()
                    let dropped = droppedTotal
                    DispatchQueue.main.async {
                        let state = NusyHearing.shared
                        state.publishDiagnostics(rms: rms, active: active, dropped: dropped, sampleRate: format.sampleRate) {
                            NusyResourceUsage.shared.sample()
                        }
                    }
                }
                self.consumers.values.filter { $0.callback != nil }.max { $0.priority < $1.priority }?.callback?(canonical, samples, self.ring.endSample)
            }
        }
        tapped = true
        engine.prepare()
        do { try engine.start() } catch { stopHardware(); throw error }
        if interruptions.isEmpty {
            let center = NSWorkspace.shared.notificationCenter
            for name in [NSWorkspace.willSleepNotification, NSWorkspace.sessionDidResignActiveNotification] {
                interruptions.append(center.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in self?.stop() })
            }
        }
    }
    private func stopHardware() {
        if engine.isRunning { engine.stop() }
        if tapped { engine.inputNode.removeTap(onBus: 0); tapped = false }
        worker.sync { sequence += 1; ring.discontinuity() }
        activityLock.lock(); lastVoice = nil; activityLock.unlock()
    }
    private func stop() { stopHardware() }
    private static func defaultMicrophoneName() -> String {
        var address = AudioObjectPropertyAddress(mSelector: kAudioHardwarePropertyDefaultInputDevice, mScope: kAudioObjectPropertyScopeGlobal, mElement: kAudioObjectPropertyElementMain)
        var device = AudioDeviceID(0), size = UInt32(MemoryLayout<AudioDeviceID>.size)
        guard AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &address, 0, nil, &size, &device) == noErr else { return "Microfone padrão" }
        address.mSelector = kAudioObjectPropertyName
        var name: Unmanaged<CFString>?
        size = UInt32(MemoryLayout<CFString>.size)
        guard AudioObjectGetPropertyData(device, &address, 0, nil, &size, &name) == noErr else { return "Microfone padrão" }
        return name?.takeRetainedValue() as String? ?? "Microfone padrão"
    }
}
