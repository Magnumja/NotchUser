#!/usr/bin/env python3
"""Consumer teardown must drain queued PCM before ending/canceling Speech. No microphone opened."""
from pathlib import Path
import subprocess,tempfile
root=Path(__file__).resolve().parents[1];source=(root/'main.swift').read_text()
trainer=source.split('final class NusyTrainer: ObservableObject {',1)[1].split('/// The teaching flow',1)[0]
voice=source.split('final class VoiceInput {',1)[1].split('/// A panel that takes typing',1)[0]
code=r'''import AppKit
import AVFoundation
import Combine
import os
final class SFSpeechAudioBufferRecognitionRequest {
 enum Hint { case search }; var taskHint:Hint = .search
 var shouldReportPartialResults=false;var requiresOnDeviceRecognition=false;var contextualStrings:[String]=[]
 var ended=false;var appendedAfterEnd=0
 func append(_ b:AVAudioPCMBuffer) { if ended { appendedAfterEnd += 1 } }
 func endAudio() { ended=true }
}
final class SFSpeechRecognitionTask { func cancel() {};func finish() {} }
struct SFSpeechRecognitionResult {
 struct Transcription { var formattedString:String }
 var bestTranscription:Transcription;var isFinal:Bool
}
final class SFSpeechRecognizer {
 enum Status:Int { case authorized,denied };var isAvailable=true;var supportsOnDeviceRecognition=true
 init?(locale:Locale) {}
 static func requestAuthorization(_ action:(Status)->Void) { action(.denied) }
 func recognitionTask(with:SFSpeechAudioBufferRecognitionRequest,resultHandler:@escaping(SFSpeechRecognitionResult?,Error?)->Void)->SFSpeechRecognitionTask { SFSpeechRecognitionTask() }
}
final class NusyAudioCapture {
 var voiceIsRecent=false; static let shared=NusyAudioCapture();let engine=AVAudioEngine();var pending:(()->Void)?
 func subscribe(_ key:String,priority:Int,callback:((AVAudioPCMBuffer,[Float],Int64)->Void)?) throws { fatalError("No microphone in teardown tests") }
 func unsubscribe(_ key:String,keepAlive:Bool=false) { let drain=pending;pending=nil;drain?() }
}
final class NusyWake { static let recognitionHints = ["Nuzi"]; static let shared=NusyWake();var recognitionLocale:Locale { Locale(identifier:"pt-BR") };func pause(_ flag:Bool) {} }
final class NusyVoiceLearning { static let shared=NusyVoiceLearning();var active=false }
final class NusyBrain { static let shared=NusyBrain();func express(_ e:NusyExpression) {};func voice(_ level:Double) { voices += 1 }; var voices=0; func endListening() {} }
final class Settings { static let shared=Settings();var nusyEnabled=true;var nusyWake=true;var resolved="pt" }
enum CommandReader { static func fold(_ s:String)->String { s.lowercased() } }
func L(_ s:String)->String { s }
var failures=0
func check(_ ok:Bool,_ label:String) { if !ok { print("FAIL: "+label);failures += 1 } }
'''+ 'final class NusyTrainer: ObservableObject {'+trainer+'final class VoiceInput {'+voice+r'''
let pcm=AVAudioPCMBuffer(pcmFormat:AVAudioFormat(standardFormatWithSampleRate:16000,channels:1)!,frameCapacity:160)!
pcm.frameLength=160
extension VoiceInput {
 func exercise() {
  let req=SFSpeechAudioBufferRecognitionRequest();request=req;listening=true
  NusyAudioCapture.shared.pending = { req.append(pcm) }
  finish()
  check(req.ended && req.appendedAfterEnd == 0,"manual voice finish drains PCM before ending the Speech request")
  cancel()
 }
}
extension NusyTrainer {
 func exercise() {
  let req=SFSpeechAudioBufferRecognitionRequest();request=req;step = .listening
  NusyAudioCapture.shared.pending = { req.append(pcm) }
  cancel()
  check(req.ended && req.appendedAfterEnd == 0,"teaching cancellation drains PCM before ending the Speech request")
 }
}
VoiceInput.shared.exercise();NusyTrainer.shared.exercise()
if failures>0 { exit(1) }
print("PASS: manual voice and textual teaching drain PCM before ending Speech")
'''
with tempfile.TemporaryDirectory(prefix='nusy-teardown-') as tmp:
 p=Path(tmp)/'main.swift';p.write_text(code);exe=Path(tmp)/'tests'
 subprocess.run(['swiftc','-swift-version','5',str(root/'NusyExpression.swift'),str(p),'-o',str(exe)],check=True)
 subprocess.run([str(exe)],check=True)
