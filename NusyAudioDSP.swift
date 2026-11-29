import Foundation
import Accelerate

/// Worker-queue-owned, bounded PCM history. Positions never rewind across discontinuities.
struct NusyAudioRing {
    private var storage: [Float]
    private var write = 0
    private(set) var count = 0
    private(set) var endSample: Int64 = 0
    var startSample: Int64 { endSample - Int64(count) }
    init(capacity: Int = 32000) { storage = [Float](repeating: 0, count: max(1, capacity)) }
    mutating func append(_ samples: [Float]) {
        for sample in samples {
            storage[write] = sample.isFinite ? sample : 0
            write = (write + 1) % storage.count
            count = min(count + 1, storage.count)
            endSample += 1
        }
    }
    func samples(from first: Int64, through last: Int64? = nil) -> [Float] {
        let lower = max(first, startSample), upper = min(last ?? endSample, endSample)
        guard lower < upper else { return [] }
        let oldest = (write - count + storage.count) % storage.count
        return (lower..<upper).map { storage[(oldest + Int($0 - startSample)) % storage.count] }
    }
    mutating func clear() { count = 0; write = 0 }
    mutating func discontinuity() { clear(); endSample += 1 }
}

/// Energy activity is an auxiliary indicator, not a learned speech/non-speech classifier.
struct NusyVoiceActivity {
    private(set) var noiseRMS: Float = 0.001
    private(set) var hangoverFrames = 0
    private var initialized = false
    mutating func update(rms: Float) -> Bool {
        let value = max(0.000001, rms.isFinite ? rms : 0)
        if !initialized { noiseRMS = max(0.0001, value); initialized = true }
        let voiced = value > max(0.001, noiseRMS * 2.5)
        if voiced { hangoverFrames = 15 }
        else {
            hangoverFrames = max(0, hangoverFrames - 1)
            // Fast downward, slow upward adaptation; never absorb speech into the room floor.
            let rate: Float = value < noiseRMS ? 0.06 : 0.003
            noiseRMS += rate * (value - noiseRMS)
        }
        return voiced || hangoverFrames > 0
    }
}

struct NusySampleQuality {
    enum Issue: String, Codable { case empty, quiet, clipped, duration, noise }
    let issue: Issue?
    let range: Range<Int>
    let rmsDB: Double
    let signalContrastDB: Double
    var accepted: Bool { issue == nil }
    static func analyze(_ samples: [Float]) -> Self {
        func failure(_ issue: Issue, range: Range<Int> = 0..<0, db: Double = -120, contrast: Double = 0) -> Self {
            Self(issue: issue, range: range, rmsDB: db, signalContrastDB: contrast)
        }
        guard samples.count >= 3200, samples.allSatisfy(\.isFinite) else { return failure(.empty) }
        let clipping = samples.filter { abs($0) >= 0.985 }.count
        if Double(clipping) / Double(samples.count) > 0.005 { return failure(.clipped) }
        var energies: [Double] = []
        for start in stride(from: 0, through: samples.count - 320, by: 160) {
            let sum = samples[start..<(start + 320)].reduce(0.0) { $0 + Double($1 * $1) }
            energies.append(sqrt(sum / 320))
        }
        let sorted = energies.sorted()
        let floor = max(0.000001, sorted[sorted.count / 5])
        let ceiling = sorted[min(sorted.count - 1, sorted.count * 9 / 10)]
        let db = 20 * log10(max(0.000001, ceiling))
        guard ceiling > 0.0015 else { return failure(.quiet, db: db) }
        let cutoff = max(0.0015, floor * 2.5)
        let activity = energies.indices.filter { energies[$0] > cutoff }
        guard let first = activity.first, let last = activity.last else { return failure(.noise, db: db) }
        let lower = max(0, first * 160 - 640), upper = min(samples.count, last * 160 + 640)
        let duration = Double(upper - lower) / 16000
        let contrast = min(60, 20 * log10(max(ceiling, floor) / floor))
        guard duration >= 0.18 && duration <= 1.6 else { return failure(.duration, range: lower..<upper, db: db, contrast: contrast) }
        guard contrast >= 6 else { return failure(.noise, range: lower..<upper, db: db, contrast: contrast) }
        return Self(issue: nil, range: lower..<upper, rmsDB: db, signalContrastDB: contrast)
    }
}

/// Fixed 16 kHz, 25 ms / 10 ms MFCC frontend; Accelerate performs the FFT off the audio thread.
/// C0 is omitted: loudness must not be mistaken for the identity of the word.
final class NusyMFCC {
    static let rate = 16000
    static let window = 400
    static let hop = 160
    static let dimensions = 13
    private let setup: vDSP_DFT_Setup
    private let window: [Float]
    private static let cosineWeights: [[Float]] = (1...dimensions).map { coefficient in
        (0..<26).map { band in Float(cos(.pi * Double(coefficient) * (Double(band) + 0.5) / 26)) }
    }
    private let filters: [[(Int, Float)]]
    private var real = [Float](repeating: 0, count: 512)
    private var imaginary = [Float](repeating: 0, count: 512)
    private var spectrumR = [Float](repeating: 0, count: 512)
    private var spectrumI = [Float](repeating: 0, count: 512)
    init() {
        setup = vDSP_DFT_zop_CreateSetup(nil, 512, .FORWARD)!
        window = (0..<Self.window).map { Float(0.5 - 0.5 * cos(2 * .pi * Double($0) / Double(Self.window - 1))) }
        func mel(_ hz: Double) -> Double { 2595 * log10(1 + hz / 700) }
        func hz(_ mel: Double) -> Double { 700 * (pow(10, mel / 2595) - 1) }
        let points = (0..<28).map { hz(mel(80) + Double($0) / 27 * (mel(7600) - mel(80))) / 16000 * 512 }
        filters = (0..<26).map { band in
            (0...256).compactMap { bin in
                let x = Double(bin), a = points[band], b = points[band + 1], c = points[band + 2]
                let weight = max(0, min((x - a) / (b - a), (c - x) / (c - b)))
                return weight > 0 ? (bin, Float(weight)) : nil
            }
        }
    }
    deinit { vDSP_DFT_DestroySetup(setup) }
    func frame(_ samples: ArraySlice<Float>) -> [Float] {
        guard samples.count == Self.window else { return [] }
        for i in 0..<512 { real[i] = 0 }
        let scale = max(Float(0.000001), sqrt(samples.reduce(Float(0)) { $0 + $1 * $1 } / Float(Self.window)))
        var previous: Float = 0
        for (i, raw) in samples.enumerated() {
            let value = raw / scale
            real[i] = (value - 0.97 * previous) * window[i]
            previous = value
        }
        vDSP_DFT_Execute(setup, real, imaginary, &spectrumR, &spectrumI)
        let powers = filters.map { filter -> Float in
            var power: Float = 0
            for (bin, weight) in filter { power += (spectrumR[bin] * spectrumR[bin] + spectrumI[bin] * spectrumI[bin]) * weight }
            return power
        }
        let floor = max(Float(1e-10), (powers.max() ?? 0) * 1e-7)
        let energies = powers.map { log(max(floor, $0)) }
        return Self.cosineWeights.map { weights in
            var value: Float = 0
            for band in 0..<26 { value += energies[band] * weights[band] }
            return value / 26
        }
    }
    /// A reproducible noisy view of one recording at a specified signal-to-noise ratio.
    func noiseAugmentedReference(_ samples: [Float], seed: UInt32, snrDB: Float = 30) -> [[Float]] {
        guard !samples.isEmpty else { return [] }
        let rms = sqrt(samples.reduce(Float.zero) { $0 + $1 * $1 } / Float(samples.count))
        let amplitude = rms * pow(10, -snrDB / 20) * sqrt(Float(3))
        var state = seed
        let mixed: [Float] = samples.map { sample in
            state = 1664525 &* state &+ 1013904223
            return sample + amplitude * (2 * Float(state) / Float(UInt32.max) - 1)
        }
        return extract(mixed)
    }
    func extract(_ samples: [Float]) -> [[Float]] {
        guard samples.count >= Self.window else { return [] }
        return stride(from: 0, through: samples.count - Self.window, by: Self.hop).map { frame(samples[$0..<($0 + Self.window)]) }
    }
}
