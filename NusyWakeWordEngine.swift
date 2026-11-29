import Foundation

/// A personal acoustic template model. Scores are similarities, never posterior probabilities.
struct NusyAcousticModel: Codable {
    static let currentVersion = 3
    // Read-only starter references; the personal model stays in Application Support.
    static let bundledPortuguese: NusyAcousticModel? = {
        guard let url = Bundle.main.url(forResource: "NusyWakePT", withExtension: "plist"),
              let data = try? Data(contentsOf: url),
              let model = try? PropertyListDecoder().decode(Self.self, from: data), model.valid else { return nil }
        return model
    }()
    let version: Int
    let id: UUID
    let created: Date
    let positives: [[[Float]]]
    let negatives: [[[Float]]]
    var threshold: Float
    let release: Float
    let calibrationPositive: [Float]
    let calibrationNegative: [Float]
    let evaluationPositive: [Float]
    let evaluationNegative: [Float]
    var valid: Bool {
        version == Self.currentVersion && positives.count >= 3 && positives.count <= 5 && negatives.count <= 4 &&
        threshold.isFinite && release.isFinite && release < threshold && threshold > 0 && threshold <= 1 &&
        calibrationPositive.count >= 4 && calibrationNegative.count >= 4 &&
        evaluationPositive.count >= 4 && evaluationNegative.count >= 4 &&
        (positives + negatives).allSatisfy { frames in
            (15...160).contains(frames.count) && frames.allSatisfy { $0.count == 13 && $0.allSatisfy(\.isFinite) }
        } && (calibrationPositive + calibrationNegative + evaluationPositive + evaluationNegative).allSatisfy { $0.isFinite && $0 >= 0 && $0 <= 1 } &&
        calibrationPositive.allSatisfy { $0 >= threshold } && calibrationNegative.allSatisfy { $0 < threshold } &&
        evaluationPositive.allSatisfy { $0 >= threshold } && evaluationNegative.allSatisfy { $0 < threshold }
    }
}

protocol NusyWakeWordDetector: AnyObject {
    func reset()
    func process(_ samples: [Float], endingAt: Int64) -> NusyWakeDetection?
}
struct NusyWakeDetection {
    let start: Int64
    let end: Int64
    let score: Float
    /// Processing delay from estimated word ending; not an end-to-end acoustic benchmark.
    let delayMS: Double
}

/// Subsequence DTW: compare a reference with a longer stream without requiring silence boundaries.
/// Local slope limits stop a single frame from stretching into a whole word.
enum NusyAcousticMatcher {
    struct Match { let score: Float; let start: Int; let end: Int }
    static func match(_ reference: [[Float]], in stream: [[Float]], earliestEnd: Int = 1) -> Match {
        let n = reference.count, m = stream.count
        guard n >= 3, m >= 3, reference.allSatisfy({ $0.count == 13 }), stream.allSatisfy({ $0.count == 13 }) else {
            return Match(score: 0, start: 0, end: 0)
        }
        guard earliestEnd <= m else { return Match(score: 0, start: 0, end: 0) }
        let width = m + 1
        // Each transition reads only the previous two rows. The starting
        // column travels with the cost, so we never need a full traceback.
        var costs = [Float](repeating: .infinity, count: 3 * width)
        var starts = [Int](repeating: 0, count: costs.count)
        for j in 0...m { costs[j] = 0; starts[j] = j }
        for i in 1...n {
            let row = (i % 3) * width
            let previousRow = ((i + 2) % 3) * width
            let twoRowsBack = ((i + 1) % 3) * width
            costs[row] = .infinity
            for j in 1...m {
                var distance: Float = 0
                for k in 0..<13 { let d = reference[i - 1][k] - stream[j - 1][k]; distance += d * d }
                distance = sqrt(distance / 13)
                let diagonal = previousRow + j - 1
                var parent = diagonal
                var extra: Float = 0
                if j > 1 {
                    let p = previousRow + j - 2
                    if costs[p] < costs[parent] { parent = p }
                }
                if i > 1 {
                    let p = twoRowsBack + j - 1
                    if costs[p] + distance < costs[parent] { parent = p; extra = distance }
                }
                let index = row + j
                costs[index] = costs[parent] + distance + extra
                starts[index] = starts[parent]
            }
        }
        var best = Match(score: 0, start: 0, end: 0)
        let lastRow = (n % 3) * width
        for j in max(1, earliestEnd)...m {
            let index = lastRow + j, start = starts[index], duration = j - start
            guard Float(duration) >= Float(n) * 0.55, Float(duration) <= Float(n) * 1.7 else { continue }
            let score = 1 / (1 + costs[index] / Float(n))
            if score > best.score { best = Match(score: score, start: start, end: j) }
        }
        return best
    }
    static func score(_ frames: [[Float]], positives: [[[Float]]], negatives: [[[Float]]], earliestEnd: Int = 1) -> Match {
        let best = positives.map { match($0, in: frames, earliestEnd: earliestEnd) }.max { $0.score < $1.score } ?? Match(score: 0, start: 0, end: 0)
        guard best.end > best.start else { return best }
        // Compare counterexamples with the candidate itself. An unrelated sound earlier in
        // the ring must not veto a later call just because both are still in history.
        let candidate = Array(frames[best.start..<best.end])
        let negative = negatives.map { match($0, in: candidate).score }.max() ?? 0
        return negative >= best.score ? Match(score: 0, start: best.start, end: best.end) : best
    }
    static func calibrate(positives: [[[Float]]], negatives: [[[Float]]], calibrationPositive: [[[Float]]], calibrationNegative: [[[Float]]], evaluationPositive: [[[Float]]], evaluationNegative: [[[Float]]], calibrationVariants: (positive: [[[Float]]?], negative: [[[Float]]?]) = ([], []), evaluationVariants: (positive: [[[Float]]?], negative: [[[Float]]?]) = ([], [])) throws -> NusyAcousticModel {
        // Each recording contributes one conservative score, so a synthetic
        // variant cannot inflate the number of independent evaluation examples.
        func scores(_ rows: [[[Float]]], variants: [[[Float]]?], positive: Bool) -> [Float] {
            rows.enumerated().map { index, frames in
                let original = score(frames, positives: positives, negatives: negatives).score
                guard variants.indices.contains(index), let alternate = variants[index] else { return original }
                let noisy = score(alternate, positives: positives, negatives: negatives).score
                return positive ? min(original, noisy) : max(original, noisy)
            }
        }
        let p = scores(calibrationPositive, variants: calibrationVariants.positive, positive: true)
        let n = scores(calibrationNegative, variants: calibrationVariants.negative, positive: false)
        guard positives.count >= 3, p.count >= 4, n.count >= 4, let lower = p.min(), let upper = n.max(), lower > upper else {
            throw NSError(domain: "NusyCalibration", code: 1, userInfo: [NSLocalizedDescriptionKey: "As chamadas e os negativos se confundiram. Grave novamente em um ambiente mais consistente."])
        }
        let threshold = (lower + upper) / 2
        let model = NusyAcousticModel(version: NusyAcousticModel.currentVersion, id: UUID(), created: Date(), positives: positives, negatives: negatives,
            threshold: threshold, release: upper, calibrationPositive: p, calibrationNegative: n,
            evaluationPositive: scores(evaluationPositive, variants: evaluationVariants.positive, positive: true), evaluationNegative: scores(evaluationNegative, variants: evaluationVariants.negative, positive: false))
        guard model.valid else { throw NSError(domain: "NusyCalibration", code: 2, userInfo: [NSLocalizedDescriptionKey: "O modelo não passou nas gravações reservadas para avaliação. Ele não foi ativado; refaça a calibração."]) }
        return model
    }
}

/// Worker-owned streaming detector. VAD does not gate or discard audio.
final class NusyPersonalWakeWordEngine: NusyWakeWordDetector {
    let model: NusyAcousticModel
    var cooldown: TimeInterval = 0
    var threshold: Float
    private let mfcc = NusyMFCC()
    private var pcm: [Float] = []
    private var frames: [[Float]] = []
    private var frameStart: Int64 = 0
    private let isValid: Bool
    private var expected: Int64?
    private var consumed: Int64 = -1
    private var previous: NusyWakeDetection?
    private var armed = true
    private var hops = 0
    private(set) var lastScore: Float = 0
    init(model: NusyAcousticModel) { self.model = model; self.isValid = model.valid; self.threshold = model.threshold }
    func reset() { pcm = []; frames = []; expected = nil; consumed = -1; previous = nil; armed = true; hops = 0; lastScore = 0 }
    func process(_ samples: [Float], endingAt end: Int64) -> NusyWakeDetection? {
        guard isValid else { return nil }
        let origin = end - Int64(samples.count)
        var first: NusyWakeDetection?
        // A tap may deliver far more than the requested frame count, especially
        // on headset routes. Run confirmations on the same PCM cadence as a small tap.
        for offset in stride(from: 0, to: samples.count, by: 320) {
            let upper = min(offset + 320, samples.count)
            if let hit = processChunk(samples[offset..<upper], endingAt: origin + Int64(upper)), first == nil {
                first = NusyWakeDetection(start: hit.start, end: hit.end, score: hit.score,
                                          delayMS: Double(max(0, end - hit.end)) / 16)
            }
        }
        return first
    }
    private func processChunk(_ samples: ArraySlice<Float>, endingAt end: Int64) -> NusyWakeDetection? {
        let start = end - Int64(samples.count)
        if expected != start { reset(); frameStart = start }
        expected = end
        pcm += samples
        while pcm.count >= NusyMFCC.window {
            frames.append(mfcc.frame(pcm.prefix(NusyMFCC.window)))
            pcm.removeFirst(NusyMFCC.hop); hops += 1
            if frames.count > 200 { frames.removeFirst(); frameStart += Int64(NusyMFCC.hop) }
        }
        // Keep idle scans sparse. Once a candidate clears the threshold, spend
        // a shorter interval waiting for its independent second observation.
        guard hops >= (previous == nil ? 8 : 4) else { return nil }; hops = 0
        // Only eligible endings compete. An older, closer match in the ring must
        // not mask a more recent call that already clears the threshold.
        let hop = Int64(NusyMFCC.hop)
        let earliest = end - 4800 - frameStart - Int64(NusyMFCC.window - NusyMFCC.hop)
        let earliestEnd = Int((max(0, earliest) + hop - 1) / hop)
        let match = NusyAcousticMatcher.score(frames, positives: model.positives, negatives: model.negatives, earliestEnd: earliestEnd)
        lastScore = match.score
        if lastScore <= model.release { armed = true; previous = nil }
        let first = frameStart + Int64(match.start * NusyMFCC.hop)
        let last = frameStart + Int64(match.end * NusyMFCC.hop + NusyMFCC.window - NusyMFCC.hop)
        // Never retrigger the same sample interval, even with cooldown disabled.
        guard lastScore >= threshold, first > consumed, last > first, end - last <= 4800 else { previous = nil; return nil }
        let candidate = NusyWakeDetection(start: first, end: last, score: lastScore, delayMS: Double(max(0, end - last)) / 16)
        let old = previous
        previous = candidate
        guard let previous = old, abs(previous.end - last) <= 1600,
              first >= consumed + Int64(cooldown * 16000), armed || first > consumed + 1600 else { return nil }
        consumed = last; armed = false
        // Remove the consumed occurrence so its perfect score cannot hide a subsequent call.
        frames.removeFirst(match.end); frameStart += Int64(match.end * NusyMFCC.hop)
        self.previous = nil
        return candidate
    }
}
