#!/usr/bin/env python3
"""Deterministic acoustic algorithm tests, not human recognition validation."""
from pathlib import Path
import subprocess,tempfile
root=Path(__file__).resolve().parents[1]
code=r'''import Foundation
func check(_ ok: Bool,_ name:String) { if !ok { fatalError(name) } }
func pattern(_ offset:Float) -> [[Float]] { (0..<40).map { i in (0..<13).map { k in offset + Float(sin(Double(i)*0.2+Double(k)*0.5)) } } }
let p=pattern(0), n=pattern(5)
let shifted=Array(repeating:[Float](repeating:8,count:13),count:12)+p+Array(repeating:[Float](repeating:8,count:13),count:12)
let found=NusyAcousticMatcher.match(p,in:shifted)
check(found.score > 0.99 && found.start == 12 && found.end == 52,"subsequence boundaries retain word within surrounding audio")
check(NusyAcousticMatcher.match(p,in:n).score < 0.3,"different features score lower")
check(NusyAcousticMatcher.score(n,positives:[p],negatives:[n]).score == 0,"negative template veto")
let fresh=NusyAcousticMatcher.score(n+p,positives:[p],negatives:[n])
check(fresh.score > 0.99 && fresh.start == n.count,"an earlier negative must not veto a fresh, non-overlapping wake word")
let quieter = p.map { frame in frame.map { $0 + 0.05 } }
let crowded = p + n + quieter
let recent = NusyAcousticMatcher.score(crowded,positives:[p],negatives:[],earliestEnd:110)
check(recent.end >= 110 && recent.score > 0.9,"an expired perfect match cannot hide a new valid call")
check(NusyAcousticMatcher.match(p,in:crowded,earliestEnd:121).score == 0,"no eligible ending")
let model=try NusyAcousticMatcher.calibrate(positives:[p,p,p],negatives:[n],calibrationPositive:[p,p,p,p],calibrationNegative:[n,n,n,n],evaluationPositive:[p,p,p,p],evaluationNegative:[n,n,n,n])
check(model.version == 3,"changed acoustic scoring requires a newly calibrated model version")
check(model.valid && model.threshold > 0 && model.threshold < 1,"data-derived threshold and independent holdout")
do { _=try NusyAcousticMatcher.calibrate(positives:[p,p,p],negatives:[],calibrationPositive:[p,p,p,p],calibrationNegative:[p,p,p,p],evaluationPositive:[p,p,p,p],evaluationNegative:[n,n,n,n]); fatalError("inseparable data must fail") } catch {}
do { _=try NusyAcousticMatcher.calibrate(positives:[p,p,p],negatives:[n],calibrationPositive:[p,p,p,p],calibrationNegative:[n,n,n,n],evaluationPositive:[n,n,n,n],evaluationNegative:[n,n,n,n]); fatalError("failed holdout must not activate") } catch {}
// A confused noisy negative is still a negative. Its paired clean recording
// cannot hide a failed holdout, and copied variants cannot count as extra people.
do {
 _ = try NusyAcousticMatcher.calibrate(positives:[p,p,p],negatives:[n],calibrationPositive:[p,p,p,p],calibrationNegative:[n,n,n,n],evaluationPositive:[p,p,p,p],evaluationNegative:[n,n,n,n],evaluationVariants:([],[p,nil,nil,nil]))
 fatalError("false wake on noise-augmented negative must block enrollment")
} catch {}
let paired=try NusyAcousticMatcher.calibrate(positives:[p,p,p,p,p],negatives:[n],calibrationPositive:[p,p,p,p],calibrationNegative:[n,n,n,n],evaluationPositive:[p,p,p,p],evaluationNegative:[n,n,n,n],evaluationVariants:([p,p,p,p],[n,n,n,n]))
check(paired.valid && paired.evaluationPositive.count == 4 && paired.evaluationNegative.count == 4,"paired noisy checks preserve the count of independent recordings")
let data=try JSONEncoder().encode(model)
check(try JSONDecoder().decode(NusyAcousticModel.self,from:data).valid,"model serialization")
let invalid=NusyAcousticModel(version:2,id:UUID(),created:Date(),positives:[p,p,p],negatives:[],threshold:0.5,release:0.2,calibrationPositive:[],calibrationNegative:[],evaluationPositive:[],evaluationNegative:[])
check(!invalid.valid,"unknown version and missing calibration fail closed")
// Streaming fixture is a synthetic chirp, not a recording of Nusy.
let wave=(0..<7200).map { i -> Float in
 let t=Double(i)/16000, envelope=sin(Double.pi*Double(i)/7200)
 return Float(envelope * (sin(2*Double.pi*(330*t+300*t*t))*0.1 + sin(2*Double.pi*790*t)*0.04))
}
let features=NusyMFCC().extract(wave)
let streamingModel=NusyAcousticModel(version:NusyAcousticModel.currentVersion,id:UUID(),created:Date(),positives:[features,features,features],negatives:[],threshold:0.96,release:0.8,calibrationPositive:[1,1,1,1],calibrationNegative:[0,0,0,0],evaluationPositive:[1,1,1,1],evaluationNegative:[0,0,0,0])
let detector=NusyPersonalWakeWordEngine(model:streamingModel)
let silence=[Float](repeating:0,count:3200)
let audio=silence+wave+silence+wave+silence
var hits:[NusyWakeDetection]=[]
for start in stride(from:0,to:audio.count,by:320) {
 let end=min(audio.count,start+320)
 if let detection=detector.process(Array(audio[start..<end]),endingAt:Int64(end)) { hits.append(detection) }
}
check(hits.count == 2,"repeated distinct acoustic calls work without an imposed cooldown")
check(hits[1].start > hits[0].end,"the same sample interval does not fire twice")
for block in [1600, 4096] {
 detector.reset()
 var largeHits=0
 for start in stride(from:0,to:audio.count,by:block) {
  let end=min(audio.count,start+block)
  if let hit=detector.process(Array(audio[start..<end]),endingAt:Int64(end)) {
   largeHits += 1
   check(hit.delayMS == Double(Int64(end)-hit.end)/16,"delay includes actual tap delivery")
  }
 }
 check(largeHits == 2,"large audio buffers must not miss confirmations")
}
detector.reset()
var resetHits=0
for start in stride(from:0,to:audio.count,by:320) {
 let end=min(audio.count,start+320)
 if detector.process(Array(audio[start..<end]),endingAt:Int64(end)) != nil { resetHits += 1 }
}
check(resetHits == 2,"reset discards old consumed positions between independent recordings")
print("PASS: subsequence DTW, negative veto, calibration separation, holdout failure and version guards (synthetic)")
'''
with tempfile.TemporaryDirectory(prefix='nusy-acoustic-') as tmp:
 p=Path(tmp)/'main.swift';p.write_text(code);exe=Path(tmp)/'tests'
 subprocess.run(['swiftc','-O',str(root/'NusyAudioDSP.swift'),str(root/'NusyWakeWordEngine.swift'),str(p),'-o',str(exe)],check=True)
 subprocess.run([str(exe)],check=True)
