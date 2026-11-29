// Generates a local sample without playing it or opening the microphone.
import Foundation
import AVFoundation

let voices = AVSpeechSynthesisVoice.speechVoices().filter { $0.language.hasPrefix("pt") }
for voice in voices { print("VOICE|\(voice.name)|\(voice.language)|\(voice.identifier)|quality=\(voice.quality.rawValue)") }
guard let voice = voices.first(where: { $0.language == "pt-BR" }) ?? voices.first else {
    print("NO_PORTUGUESE_VOICE"); exit(2)
}
let target = URL(fileURLWithPath: CommandLine.arguments.dropFirst().first ?? "/tmp/nusy-voice-sample.wav")
let synthesizer = AVSpeechSynthesizer()
let utterance = AVSpeechUtterance(string: "Oi! Estou ouvindo. Ok, executando. Certo, consegui.")
utterance.voice = voice
utterance.rate = AVSpeechUtteranceDefaultSpeechRate
final class Capture {
    let lock = NSLock()
    var file: AVAudioFile?
    var frames: AVAudioFramePosition = 0
    var rate = 0.0
    var done = false
    var problem: String?
}
let capture = Capture()
synthesizer.write(utterance) { buffer in
    capture.lock.lock(); defer { capture.lock.unlock() }
    guard let pcm = buffer as? AVAudioPCMBuffer, !capture.done else { return }
    if pcm.frameLength == 0 { capture.file = nil; capture.done = true; return }
    do {
        if capture.file == nil { capture.file = try AVAudioFile(forWriting: target, settings: pcm.format.settings) }
        try capture.file?.write(from: pcm)
        capture.frames += AVAudioFramePosition(pcm.frameLength)
        capture.rate = pcm.format.sampleRate
    } catch { capture.problem = error.localizedDescription; capture.done = true }
}
let deadline = Date().addingTimeInterval(25)
while Date() < deadline {
    capture.lock.lock(); let done = capture.done; capture.lock.unlock()
    if done { break }
    RunLoop.current.run(until: Date().addingTimeInterval(0.05))
}
capture.lock.lock()
let completed = capture.done, frames = capture.frames, rate = capture.rate, problem = capture.problem
capture.file = nil
capture.lock.unlock()
if let problem { print("ERROR|\(problem)"); exit(1) }
guard completed, frames > 0, rate > 0 else { print("TIMEOUT_OR_EMPTY|frames=\(frames)"); exit(1) }
print("GENERATED|\(target.path)|seconds=\(Double(frames) / rate)|voice=\(voice.name)")
