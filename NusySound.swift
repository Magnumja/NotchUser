import AVFoundation
import os

enum NusyCue: String, CaseIterable { case call, complete, clarify }

struct NusySoundDefinition: Decodable {
    let file: String
    let duration: TimeInterval
    let taps: [TimeInterval]
    var isValid: Bool {
        duration.isFinite && duration > 0 && duration <= 1 && (2...3).contains(taps.count)
            && file.hasSuffix(".wav") && !file.contains("/") && !file.contains("..")
            && taps.allSatisfy { $0.isFinite && $0 >= 0 && $0 < duration }
            && zip(taps, taps.dropFirst()).allSatisfy { $0 < $1 }
    }
}

struct NusySoundGate {
    private var last: [NusyCue: TimeInterval] = [:]
    mutating func accept(_ cue: NusyCue, at now: TimeInterval, enabled: Bool, volume: Float) -> Bool {
        guard enabled, volume.isFinite, volume > 0 else { return false }
        if let previous = last[cue], now - previous < 0.65 { return false }
        last[cue] = now
        return true
    }
}

/// Main-queue beat scheduling shares the rendered asset's exact onset metadata.
/// Cancellation invalidates queued callbacks too, so old taps never animate a new response.
final class NusySoundPulseSequence {
    private var generation = UUID()
    private var work: [DispatchWorkItem] = []
    func start(_ taps: [TimeInterval], after delay: TimeInterval, onTap: @escaping (Int) -> Void) {
        cancel()
        let id = generation
        for (index, time) in taps.enumerated() {
            let item = DispatchWorkItem { [weak self] in
                guard self?.generation == id else { return }
                onTap(index)
            }
            work.append(item)
            DispatchQueue.main.asyncAfter(deadline: .now() + max(0, delay + time), execute: item)
        }
    }
    func cancel() {
        generation = UUID()
        work.forEach { $0.cancel() }
        work.removeAll()
    }
}

/// Prepared native players keep these small, non-verbal taps responsive without pausing input.
final class NusySound {
    static let shared = NusySound()
    private var gate = NusySoundGate()
    private var definitions: [String: NusySoundDefinition] = [:]
    private var pool: [NusyCue: [AVAudioPlayer]] = [:]
    private let pulses = NusySoundPulseSequence()
    private let log = Logger(subsystem: "io.github.notchuser", category: "sound")

    func prepare() {
        guard definitions.isEmpty,
              let url = Bundle.main.url(forResource: "nusy_sound_identity", withExtension: "json", subdirectory: "NusySounds"),
              let data = try? Data(contentsOf: url),
              let values = try? JSONDecoder().decode([String: NusySoundDefinition].self, from: data),
              values.values.allSatisfy({ $0.isValid }) else { return }
        definitions = values
        for cue in NusyCue.allCases {
            guard let definition = values[cue.rawValue], let file = resource(definition) else { continue }
            pool[cue] = (0..<2).compactMap { _ in
                guard let player = try? AVAudioPlayer(contentsOf: file) else { return nil }
                player.prepareToPlay()
                return player
            }
        }
    }
    private func resource(_ definition: NusySoundDefinition) -> URL? {
        Bundle.main.url(forResource: definition.file, withExtension: nil, subdirectory: "NusySounds")
    }
    @discardableResult
    func play(_ cue: NusyCue, enabled: Bool, volume: Float, onTap: ((Int) -> Void)? = nil) -> Bool {
        guard gate.accept(cue, at: ProcessInfo.processInfo.systemUptime, enabled: enabled, volume: volume) else { return false }
        prepare()
        guard let definition = definitions[cue.rawValue], let file = resource(definition) else { return false }
        // A repeated gesture can use the second prepared voice while the old tail fades away.
        let player: AVAudioPlayer
        if let idle = pool[cue]?.first(where: { !$0.isPlaying }) { player = idle }
        else {
            guard let extra = try? AVAudioPlayer(contentsOf: file) else { return false }
            extra.prepareToPlay(); pool[cue, default: []].append(extra); player = extra
        }
        pulses.cancel()
        for other in pool.values.flatMap({ $0 }) where other.isPlaying { other.setVolume(0, fadeDuration: 0.035) }
        // Keep the pool bounded after unusually fast alternating requests.
        for key in Array(pool.keys) {
            let values = pool[key] ?? []
            pool[key] = values.filter { $0 === player || $0.isPlaying } + Array(values.filter { $0 !== player && !$0.isPlaying }.prefix(2))
        }
        player.currentTime = 0
        player.volume = min(1, max(0, volume))
        let start = player.deviceCurrentTime + 0.004
        // With no device time yet, a late start is better than none.
        let started = player.play(atTime: start) || player.play()
        log.notice("sound: \(cue.rawValue, privacy: .public) played \(started, privacy: .public)")
        guard started else { return false }
        if let onTap {
            pulses.start(definition.taps, after: max(0, start - player.deviceCurrentTime), onTap: onTap)
        }
        return true
    }
    func stop() {
        pulses.cancel()
        for player in pool.values.flatMap({ $0 }) { player.setVolume(0, fadeDuration: 0.04) }
    }
}
