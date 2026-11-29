#!/usr/bin/env python3
"""DSP correctness uses synthetic signals, not a benchmark of human wake-word accuracy."""
from pathlib import Path
import subprocess, tempfile
root=Path(__file__).resolve().parents[1]
code=r'''import Foundation
func check(_ yes: Bool, _ label: String) { if !yes { fatalError(label) } }
var ring = NusyAudioRing(capacity: 8)
ring.append([0,1,2,3,4]); ring.append([5,6,7,8,9,10])
check(ring.endSample == 11 && ring.startSample == 3, "monotonic sample clock and bounded history")
check(ring.samples(from: 7) == [7,8,9,10], "replay begins at an exact sample boundary")
check(ring.samples(from: 0) == [3,4,5,6,7,8,9,10], "old history is clamped")
ring.clear(); check(ring.count == 0 && ring.endSample == 11, "gaps clear history without rewinding time")
let mfcc = NusyMFCC()
let wave=(0..<8000).map { Float(sin(2*Double.pi*430*Double($0)/16000)) * 0.1 }
let a=mfcc.extract(wave), b=mfcc.extract(wave.map { $0*0.2 })
check(a.count > 40 && a.allSatisfy { $0.count == 13 && $0.allSatisfy(\.isFinite) }, "MFCC dimensions and finite output")
check(zip(a[10],b[10]).allSatisfy { abs($0-$1)<0.01 }, "cepstra exclude gain-dependent energy coefficient")
check(NusySampleQuality.analyze([Float](repeating:0,count:16000)).accepted == false, "silence rejected")
check(NusySampleQuality.analyze([Float](repeating:1,count:16000)).accepted == false, "clipped/DC samples rejected")
var activity=NusyVoiceActivity()
for _ in 0..<60 { _=activity.update(rms:0.001) }
check(activity.update(rms:0.04), "activity relative to room floor")
check(!activity.update(rms:0.0005) || activity.hangoverFrames > 0, "hangover preserves a word ending")
print("PASS: bounded sample history, exact replay, native MFCC, level invariance and quality guards (synthetic)")
'''
with tempfile.TemporaryDirectory(prefix='nusy-audio-core-') as tmp:
 p=Path(tmp)/'main.swift';p.write_text(code);exe=Path(tmp)/'tests'
 subprocess.run(['swiftc','-O',str(root/'NusyAudioDSP.swift'),str(p),'-o',str(exe)],check=True)
 subprocess.run([str(exe)],check=True)
