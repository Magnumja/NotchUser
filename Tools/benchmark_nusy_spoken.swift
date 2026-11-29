// Offline acoustic smoke test, using synthesized Brazilian Portuguese and no microphone.
import Foundation
import AVFoundation

let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
defer { try? FileManager.default.removeItem(at: directory) }

func utterance(_ words: String, _ rate: Int, voice: String = "Luciana") throws -> [Float] {
    let url = directory.appendingPathComponent(UUID().uuidString + ".wav")
    let say = Process()
    say.executableURL = URL(fileURLWithPath: "/usr/bin/say")
    say.arguments = ["-v", voice, "-r", String(rate), "--file-format=WAVE", "--data-format=LEI16@16000", "-o", url.path, words]
    try say.run()
    say.waitUntilExit()
    guard say.terminationStatus == 0 else { throw NSError(domain: "say", code: Int(say.terminationStatus)) }
    let file = try AVAudioFile(forReading: url)
    guard file.processingFormat.sampleRate == 16000, file.processingFormat.channelCount == 1,
          let buffer = AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: AVAudioFrameCount(file.length)) else {
        throw NSError(domain: "fixtureFormat", code: 1)
    }
    try file.read(into: buffer)
    let pcm = Array(UnsafeBufferPointer(start: buffer.floatChannelData![0], count: Int(buffer.frameLength)))
    let padded = Array(repeating: Float.zero, count: 3200) + pcm + Array(repeating: Float.zero, count: 6400)
    let quality = NusySampleQuality.analyze(padded)
    guard quality.accepted else { throw NSError(domain: "fixtureQuality", code: rate) }
    return Array(padded[quality.range])
}

let mfcc = NusyMFCC()
func examples(_ words: String, _ rates: [Int]) throws -> [[[Float]]] {
    try rates.map { mfcc.extract(try utterance(words, $0)) }
}
let train = try examples("Ei Núzi", [150, 200]) + examples("Ei, Núzi", [155, 195])
let noisy = try ["Ei Núzi", "Ei, Núzi"].map { mfcc.noiseAugmentedReference(try utterance($0, 175), seed: 11) }
let negative = try examples("Núzi", [155, 195]) + examples("Ei luzes", [160, 190])
let calP = try examples("Ei Núzi", [145, 185]) + examples("Ei, Núzi", [165, 205]), calN = try examples("Luzes", [145, 165, 185, 205])
let evalP = try examples("Ei Núzi", [152, 168, 182, 198]), evalN = try examples("Luzes", [152, 168, 182, 198])
func variants(_ word: String, _ rates: [Int]) throws -> [[[Float]]?] {
    try rates.map { rate in mfcc.noiseAugmentedReference(try utterance(word, rate), seed: UInt32(rate)) }
}
func calibrated(_ references: [[[Float]]], augmented: Bool = false) throws -> NusyAcousticModel {
    try NusyAcousticMatcher.calibrate(positives: references, negatives: negative, calibrationPositive: calP,
                                      calibrationNegative: calN, evaluationPositive: evalP, evaluationNegative: evalN,
        calibrationVariants: augmented ? (try variants("Ei Núzi", [145, 185]) + variants("Ei, Núzi", [165, 205]), try variants("Luzes", [145, 165, 185, 205])) : ([], []),
        evaluationVariants: augmented ? (try variants("Ei Núzi", [152, 168, 182, 198]), try variants("Luzes", [152, 168, 182, 198])) : ([], []))
}
let baseline = try calibrated(train)
let model: NusyAcousticModel
if CommandLine.arguments.count == 3, CommandLine.arguments[1] == "--verify-model" {
    let url = URL(fileURLWithPath: CommandLine.arguments[2])
    model = try PropertyListDecoder().decode(NusyAcousticModel.self, from: Data(contentsOf: url))
    guard model.valid else { throw NSError(domain: "invalidStarterModel", code: 1) }
} else {
    model = try calibrated(Array(train.prefix(3)) + noisy, augmented: true)
}
var results: [[String: Any]] = []
let cases = [
    ("Ei Núzi", 158, true, "Luciana", false), ("Ei Núzi", 192, true, "Luciana", false),
    ("Ei Núsi", 176, true, "Luciana", false), ("Luzes", 173, false, "Luciana", false),
    ("Use", 180, false, "Luciana", false), ("Música", 170, false, "Luciana", false),
    ("Ei, Núzi", 180, true, "Luciana", true), ("Ei Núzi", 185, true, "Eddy (Português (Brasil))", false),
    ("Núzi", 175, false, "Luciana", false), ("Ei", 155, false, "Luciana", false), ("Ei luzes", 183, false, "Luciana", false),
    ("Use isso", 155, false, "Eddy (Português (Brasil))", true),
    ("Ei, Núzi", 180, true, "Luciana", false), ("Ei Núzi", 180, true, "Luciana", true),
    ("Ei Núsi", 170, true, "Eddy (Português (Brasil))", true),
    ("Luzes", 185, false, "Luciana", true), ("Nuvem", 160, false, "Luciana", true),
    ("Use", 185, false, "Luciana", true), ("Museu", 170, false, "Luciana", true),
    ("Ei Núzi", 147, true, "Luciana", true), ("Ei Núzi", 204, true, "Eddy (Português (Brasil))", true),
    ("Ei Núsi", 188, true, "Luciana", true), ("Ei, Núzi", 167, true, "Luciana", true),
    ("Anúncio", 177, false, "Luciana", true), ("Cruze", 177, false, "Luciana", true),
    ("Luz", 177, false, "Luciana", true), ("Use luzes", 177, false, "Luciana", true)
]
var regressions = 0, recovered = 0, missed = 0, falseActivations = 0
for (word, rate, expected, voice, noise) in cases {
    let pcm = try utterance(word, rate, voice: voice)
    let silence = [Float](repeating: 0, count: 4800)
    var audio = silence + pcm + silence
    if noise {
        var rng: UInt32 = 42
        for i in audio.indices {
            rng = 1664525 &* rng &+ 1013904223
            audio[i] += (Float(rng) / Float(UInt32.max) - 0.5) * 0.012
        }
    }
    let detector = NusyPersonalWakeWordEngine(model: model)
    let control = NusyPersonalWakeWordEngine(model: baseline)
    var controlCount = 0
    var events: [Int] = []
    for i in stride(from: 0, to: audio.count, by: 320) {
        let end = min(i + 320, audio.count)
        let chunk = Array(audio[i..<end])
        if control.process(chunk, endingAt: Int64(end)) != nil { controlCount += 1 }
        if detector.process(chunk, endingAt: Int64(end)) != nil { events.append(end) }
    }
    // The trimmed synthetic clip ends at an energy estimate with padding.
    // Negative times mean the detector fired before that approximate boundary.
    let delays = events.map { Double($0 - silence.count - pcm.count) / 16 }
    let wanted = expected ? 1 : 0
    if controlCount == wanted && events.count != wanted { regressions += 1 }
    if expected && controlCount == 0 && events.count == 1 { recovered += 1 }
    if expected && events.isEmpty { missed += 1 }
    falseActivations += max(0, events.count - wanted)
    results.append(["baselineDetections": controlCount, "msRelativeToTrimmedClipEnd": delays, "word": word, "rate": rate, "expected": expected, "detections": events.count, "voice": voice, "addedNoise": noise,
                    "audioSeconds": Double(audio.count) / 16000])
}
let result: [String: Any] = ["dataset": "synthetic Brazilian Portuguese, Luciana enrollment and two test voices", "cases": results,
                              "threshold": model.threshold, "baselineThreshold": baseline.threshold, "missed": missed,
                              "falseActivations": falseActivations, "regressions": regressions, "recovered": recovered, "limitations": "Shared synthesis voice across splits. Generated noise only. No human speech, microphone, LLM or speech recognizer."]
FileHandle.standardOutput.write(try JSONSerialization.data(withJSONObject: result, options: [.prettyPrinted, .sortedKeys]))
// Every phrase must fire once and every counterexample must stay silent.
if falseActivations > 0 || missed > 0 { exit(1) }


// Explicit export only after the regression gate has passed.
if CommandLine.arguments.count == 3, CommandLine.arguments[1] == "--export-model" {
    let encoder = PropertyListEncoder()
    encoder.outputFormat = .binary
    try encoder.encode(model).write(to: URL(fileURLWithPath: CommandLine.arguments[2]), options: .atomic)
}
