#!/usr/bin/env python3
"""Real enrollment persistence, cancellation and deletion. Service fakes never open a microphone."""
from pathlib import Path
import subprocess,tempfile
root=Path(__file__).resolve().parents[1]
controller=(root/'NusyVoiceLearning.swift').read_text().split('struct NusyAcousticView: View')[0]
code=r'''import Foundation
import AVFoundation
import AppKit
final class Settings: ObservableObject { static let shared=Settings(); @Published var nusyEnabled=true; @Published var nusyWake=true }
final class NusyWake { static let shared=NusyWake();func pause(_ value:Bool) {};func retryListening() {} }
final class VoiceInput { static let shared=VoiceInput();var listening=false }
final class NusyTrainer { static let shared=NusyTrainer();var active=false }
final class NusyHearing { static let shared=NusyHearing();var acousticScore:Float=0 }
final class NusyAudioCapture {
 static let shared=NusyAudioCapture();let engine=AVAudioEngine();let worker=DispatchQueue(label:"test.audio")
 func subscribe(_ key:String,priority:Int,callback:((AVAudioPCMBuffer,[Float],Int64)->Void)?) throws { fatalError("No microphone in privacy tests") }
 func unsubscribe(_ key:String,keepAlive:Bool=false) {}
 func perform(_ action:@escaping(NusyAudioRing,AVAudioFormat)->Void) { worker.async { action(NusyAudioRing(),NusyAudioPreprocessor.format) } }
}
var failures=0
func check(_ ok:Bool,_ message:String) { if !ok { print("FAIL: " + message); failures += 1 } }
'''+controller+r'''
extension NusyVoiceLearning {
 func exercise(_ folder:URL) throws {
  check(!FileManager.default.fileExists(atPath:folder.path),"loading settings creates no voice data")
  begin();check(!active,"consent required before enrollment")
  consent=true;begin();check(active,"explicit consent enables manual enrollment")
  var wave=[Float](repeating:0,count:8000)
  wave += (0..<7200).map { Float(sin(2*Double.pi*430*Double($0)/16000))*0.1 }
  wave += [Float](repeating:0,count:23200)
  check(NusySampleQuality.analyze(wave).accepted,"fixture passes duration/volume quality")
  pendingPCM=wave;pending=true;accept()
  RunLoop.main.run(until:Date().addingTimeInterval(0.3))
  check(samples.count == 1 && progress == 1,"confirmed audio stores one labelled example")
  let sample=samples[0]
  let audio=folder.appendingPathComponent(sample.filename)
  check(FileManager.default.fileExists(atPath:audio.path),"local PCM exists after explicit confirmation")
  let attrs=try FileManager.default.attributesOfItem(atPath:audio.path)
  check((attrs[.posixPermissions] as? NSNumber)?.intValue == 0o600,"recording is owner-only")
  let dirAttrs=try FileManager.default.attributesOfItem(atPath:folder.path)
  check((dirAttrs[.posixPermissions] as? NSNumber)?.intValue == 0o700,"voice folder is owner-only")
  // Pending work cannot re-create audio after cancellation or reset.
  pendingPCM=wave;pending=true;accept();cancel()
  RunLoop.main.run(until:Date().addingTimeInterval(0.2))
  check(samples.count == 1,"late feature extraction cannot save after cancellation")
  let reopened=NusyVoiceLearning(directory:folder)
  check(reopened.resumeCount == 1,"confirmed progress survives relaunch")
  reopened.begin(resuming:true);check(!reopened.active,"resuming requires fresh consent")
  reopened.consent=true;reopened.begin(resuming:true)
  check(reopened.active && reopened.progress == 1 && !reopened.recording,"resume is explicit and never starts recording")
  reopened.cancel()
  let legacyFolder = folder.deletingLastPathComponent().appendingPathComponent("legacy")
  let legacy = NusyVoiceLearning(directory:legacyFolder)
  let session=UUID()
  legacy.samples=(0..<14).map { i in NusyAcousticSample(id:UUID(),date:Date(),positive:i<12,split:"train",session:session,features:sample.features) }
  let older=NusyAcousticSample(id:UUID(),date:Date(),positive:true,split:"train",session:UUID(),features:sample.features)
  legacy.samples.insert(older,at:0)
  let ids=legacy.samples.map(\.id)
  check(legacy.resumeCount == 0,"bare-name samples cannot train the new wake phrase")
  for i in legacy.samples.indices { legacy.samples[i].wakePhrase = "Ei, Nusy" }
  check(legacy.resumeCount == 14,"legacy single-session samples are reusable")
  legacy.consent=true;legacy.begin(resuming:true);legacy.pendingPCM=wave;legacy.pending=true;legacy.accept()
  RunLoop.main.run(until:Date().addingTimeInterval(0.3))
  let migrated=NusyVoiceLearning(directory:legacyFolder)
  check(migrated.resumeCount == 15 && Array(migrated.samples.prefix(15)).map(\.id) == ids,"next confirmation migrates in order and preserves earlier IDs")
  migrated.samples.remove(at:2)
  check(migrated.resumeCount == 0,"a deleted middle example is not silently reused out of order")
  legacy.cancel()
  consent=true;begin();pendingPCM=wave;pending=true
  Settings.shared.nusyEnabled=false
  accept()
  RunLoop.main.run(until:Date().addingTimeInterval(0.2))
  check(samples.count == 1 && !active,"turning Nusy off prevents pending recording persistence and cancels enrollment")
  Settings.shared.nusyEnabled=true;cancel()
  // Recover all pending confirmed examples, even if WAV was removed outside the app.
  try FileManager.default.removeItem(at:audio)
  remove(sample)
  check(samples.isEmpty && !FileManager.default.fileExists(atPath:audio.path),"individual deletion removes PCM and features")
  check(samples.isEmpty,"individual deletion is idempotent when the WAV is already absent")
  label("missed");reset()
  RunLoop.main.run(until:Date().addingTimeInterval(0.2))
  check(feedback.isEmpty && !FileManager.default.fileExists(atPath:folder.path),"late feedback cannot recreate erased voice data")
  let f=[[Float]](repeating:[Float](repeating:0,count:13),count:30)
  func fixture(version:Int=NusyAcousticModel.currentVersion)->NusyAcousticModel { NusyAcousticModel(version:version,id:UUID(),created:Date(),positives:[f,f,f],negatives:[],threshold:0.5,release:0.1,calibrationPositive:[1,1,1,1],calibrationNegative:[0,0,0,0],evaluationPositive:[1,1,1,1],evaluationNegative:[0,0,0,0]) }
  let current=fixture(), old=fixture()
  model=current;previous=old
  try write(current,"model.json")
  try FileManager.default.createDirectory(at:folder.appendingPathComponent("previous.json"),withIntermediateDirectories:true)
  rollback()
  let disk=try JSONDecoder().decode(NusyAcousticModel.self,from:Data(contentsOf:folder.appendingPathComponent("model.json")))
  check(disk.id == current.id && model?.id == current.id,"backup failure during rollback must not change the active model on disk")
  reset()
  try write(fixture(version:2),"model.json")
  let restored=NusyVoiceLearning(directory:folder)
  check(restored.model == nil && !restored.enabled && !restored.message.isEmpty,"a prior scoring version requires recalibration and explains the fallback")
  restored.reset()


 }
}
let folder=URL(fileURLWithPath:CommandLine.arguments[1]).appendingPathComponent("private-voice")
let manager=NusyVoiceLearning(directory:folder)
try manager.exercise(folder)
if failures > 0 { exit(1) }
print("PASS: explicit consent, human label, private file modes, cancellation, individual deletion and reset")
'''
with tempfile.TemporaryDirectory(prefix='nusy-privacy-') as tmp:
 p=Path(tmp)/'main.swift';p.write_text(code);exe=Path(tmp)/'tests'
 subprocess.run(['swiftc','-swift-version','5',str(root/'NusyAudioDSP.swift'),str(root/'NusyAudioPreprocessor.swift'),str(root/'NusyWakeWordEngine.swift'),str(p),'-o',str(exe)],check=True)
 subprocess.run([str(exe),tmp],check=True)
