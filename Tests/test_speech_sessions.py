#!/usr/bin/env python3
"""Exercise the command bar's voice sessions with deterministic Speech service fakes.

The old layered wake listener these checks also covered was removed: the plain listener (NusySimpleWake) hears now.

No microphone is opened. The production classes are extracted verbatim; fakes
replace only service results, authorization and app/UI collaborators.
"""
from pathlib import Path
import subprocess
import sys
import tempfile
root = Path(__file__).resolve().parents[1]
s = (Path(sys.argv[1]) if len(sys.argv) > 1 else root / 'main.swift').read_text()
voice = s.split('final class VoiceInput {', 1)[1].split('/// A panel that takes typing', 1)[0]
code = r'''import Foundation
import AppKit
import AVFoundation
import os
enum SFSpeechRecognitionTaskState: Int { case running }
final class SFSpeechRecognitionTask { var state=SFSpeechRecognitionTaskState.running;var cancels=0;var finishes=0;func cancel() { cancels += 1 };func finish() { finishes += 1 } }
final class SFSpeechAudioBufferRecognitionRequest {
 var shouldReportPartialResults = false; var requiresOnDeviceRecognition = false
 var contextualStrings: [String] = []; var taskHint: Hint = .search
 enum Hint { case search }
 var ended = false; var appendedAfterEnd = 0; var frames = 0
 func append(_ buffer: AVAudioPCMBuffer) { frames += Int(buffer.frameLength); if ended { appendedAfterEnd += 1 } }; func endAudio() { ended = true }
}
struct Segment { var timestamp: Double = 0; var duration: Double = 1; var substring: String; var substringRange: NSRange = NSRange(location: NSNotFound, length: 0) }
struct Transcription { var formattedString: String; var marked: [Segment]? = nil; var segments: [Segment] { marked ?? [Segment(substring: formattedString, substringRange:NSRange(location:0,length:formattedString.utf16.count))] } }
struct SFSpeechRecognitionResult {
 var bestTranscription: Transcription; var isFinal: Bool
 var transcriptions: [Transcription] { [bestTranscription] }
 init(_ text: String, final: Bool) { bestTranscription = Transcription(formattedString: text); isFinal = final }
}
final class SFSpeechRecognizer {
 enum Status: Int { case authorized, denied, notDetermined }
 static func authorizationStatus() -> Status { authorization }
 static var authorization: Status = .authorized
 var isAvailable = true; var supportsOnDeviceRecognition = true
 static var runs = 0
 init?(locale: Locale) {}
 static var pendingAuthorization: ((Status) -> Void)?
 static func requestAuthorization(_ callback: @escaping (Status) -> Void) {
  if authorization == .notDetermined { pendingAuthorization = callback } else { callback(authorization) }
 }
 func recognitionTask(with: SFSpeechAudioBufferRecognitionRequest, resultHandler: @escaping (SFSpeechRecognitionResult?, Error?) -> Void) -> SFSpeechRecognitionTask {
  Self.runs += 1; return SFSpeechRecognitionTask()
 }
}
final class Settings { static let shared = Settings(); var resolved = "pt"; var nusyWake = false; var nusyEnabled = true }
final class NusyPower { static let shared = NusyPower(); var allowsListening = true }
final class NusyTrainer {
 static let shared = NusyTrainer(); static var learned: [String] = []; static let everyday: Set<String> = ["nao", "no"]
 var active = false
 static func form(_ s: String) -> String? { s.isEmpty ? nil : s }
}
final class NusyVoiceLearning {
 static let shared = NusyVoiceLearning(); var active = false; var cooldown: Double = 0; var thresholdOverride: Float?
 var model: NusyAcousticModel?
 var usableModel: NusyAcousticModel? { nil }
}
func L(_ s: String) -> String { s }
final class NusySimpleWake { static let shared=NusySimpleWake();var running=false;func start() { running=true };func stop() { running=false };func forgetCall() {};func restartListening() {} }
final class NusyBrain { static let shared = NusyBrain(); func express(_ expression: NusyExpression) {}; var endCalls=0;func voice(_ level:Double) { voices += 1 }; var voices=0; func endListening() { endCalls += 1 } }
enum NusyCue { case call, complete, clarify }
enum NusySounds { static func play(_ cue: NusyCue) {} }
enum Haptics { enum Kind { case tap }; static func play(_ k: Kind) {} }
final class NusyBubble {
 static func reading(_ text: String) -> TimeInterval { 3 }
 static let shared = NusyBubble(); var presentationToken=UUID(); var text = ""; var shows = 0; var completions = 0; var isProcessing = false
 func show(_ s: String, linger: TimeInterval? = nil, expression: NusyExpression? = nil) { presentationToken=UUID(); text = s; shows += 1; isProcessing = expression == .thinking }
 func done(_ s: String, linger: TimeInterval = 1.4, expression: NusyExpression = .happy, sound: Bool = true) { text = s; completions += 1; isProcessing = false }
 func dismiss() { presentationToken=UUID(); text = ""; isProcessing = false }
}
struct Toast { var title: String; var detail: String?; var ok = true }
struct Command { var answers = false; var completionIsDeferred = false; var run: () -> Toast? }
enum CommandReader {
 static func refreshIfStale() {}
 static var executed = 0
 static func fold(_ s: String) -> String { s.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil) }
 static func refresh() {}
 static func understand(_ s: String) -> Command? {
  if s == "pedido demorado" { return Command(answers:true,completionIsDeferred:true) { Toast(title:"loading",detail:nil,ok:true) } }
  if s == "spotify indisponível" { return Command(answers:true,completionIsDeferred:true) { Toast(title:"spotifyMissing",detail:nil,ok:false) } }
  guard s == "abre spotify" else { return nil }
  return Command { executed += 1; return nil }
 }
}
final class NusyAI { static let shared=NusyAI();func cancel() {};func rememberDirect(_ input:String) {};func fallbackCommand(for input:String)->Command? { nil } }
final class CommandBar { static let shared = CommandBar(); var onResult: ((Toast) -> Void)? }
var failures = 0
func check(_ yes: Bool, _ name: String) { if !yes { print("FAIL: " + name); failures += 1 } }
'''
code += (root / 'NusyAudioCapture.swift').read_text()
code += 'final class NusyWake { static let shared=NusyWake();static var recognitionHints:[String] { ["Ei, Nusy"] };var paused=false;var testPaused: Bool { paused };var recognitionLocale:Locale { Locale(identifier:"pt-BR") };func pause(_ on:Bool) { paused=on } }\nfinal class VoiceInput {' + voice
code += r'''
extension NusyAudioCapture {
 func markTestSpeech() { activityLock.lock();lastVoice=Date();activityLock.unlock() }
 func seedTestAudio(_ count: Int) { worker.sync { ring.append(Array(repeating:Float(0.1),count:count)) } }
}
extension VoiceInput {
 func exercise() {
  var finals=0
  var delivered=""
  var deliveredAt:TimeInterval=0
  let speechStart=Date()
  onText = { text, final in if final { finals += 1;delivered=text;deliveredAt=Date().timeIntervalSince(speechStart) } }
  listening=true;request=SFSpeechAudioBufferRecognitionRequest()
  let fastSession=sessionID
  receive(SFSpeechRecognitionResult("abre spotify",final:false),nil,session:fastSession)
  RunLoop.main.run(until:Date().addingTimeInterval(0.85))
  check(finals == 1 && delivered == "abre spotify","manual speech commits a stable partial within 850 ms even without a final callback")
  if finals == 1 { print(String(format:"LATENCY manual stable command: %.3f s",deliveredAt)) }
  receive(SFSpeechRecognitionResult("abre spotify",final:true),nil,session:fastSession)
  check(finals == 1,"a late final callback must not submit the faster fallback twice")
  cancel()
  let beforeCorrected=finals
  listening=true;request=SFSpeechAudioBufferRecognitionRequest()
  let correctedSession=sessionID
  receive(SFSpeechRecognitionResult("abre spoti",final:false),nil,session:correctedSession)
  finish()
  receive(SFSpeechRecognitionResult("abre spotify",final:true),nil,session:correctedSession)
  RunLoop.main.run(until:Date().addingTimeInterval(0.3))
  check(finals == beforeCorrected+1 && delivered == "abre spotify","a final correction wins over the short fallback and is delivered once")
  listening=true;request=SFSpeechAudioBufferRecognitionRequest()
  receive(SFSpeechRecognitionResult("abre spotify",final:false),nil,session:sessionID)
  let beforeCancel=finals
  finish();cancel()
  RunLoop.main.run(until:Date().addingTimeInterval(0.3))
  check(finals == beforeCancel,"canceling the bar invalidates the fast completion fallback")
  onText=nil
  listening = true
  finish()
  // Start a new logical run before the old run's delayed cleanup arrives.
  sessionID = UUID()
  listening = true
  RunLoop.main.run(until: Date().addingTimeInterval(1.7))
  check(listening, "old finish timeout cannot stop a new session")
  cancel()
  start()
  cancel()
  RunLoop.main.run(until: Date().addingTimeInterval(0.1))
  check(!listening && !authorizing, "canceled authorization cannot reopen the mic")
  SFSpeechRecognizer.authorization = .denied
  NusyWake.shared.pause(true)
  start()
  RunLoop.main.run(until: Date().addingTimeInterval(0.1))
  check(!authorizing && !NusyWake.shared.testPaused, "denied retry releases previous wake pause")
 }
}
VoiceInput.shared.exercise()
if failures > 0 { exit(1) }
print("PASS: command bar voice: stale callbacks, fast completion, cancellation and the wake pause")
'''
with tempfile.TemporaryDirectory(prefix='nusy-sessions-') as tmp:
    path = Path(tmp) / 'main.swift'; path.write_text(code)
    binary = Path(tmp) / 'tests'
    subprocess.run(['swiftc', '-swift-version', '5', str(root / 'NusyExpression.swift'), str(root / 'NusyAudioDSP.swift'), str(root / 'NusyAudioPreprocessor.swift'), str(root / 'NusyWakeWordEngine.swift'), str(root / 'NusyHearing.swift'), str(path), '-o', str(binary)], check=True)
    subprocess.run([str(binary)], check=True)
