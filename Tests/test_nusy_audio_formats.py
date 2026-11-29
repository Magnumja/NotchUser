#!/usr/bin/env python3
from pathlib import Path
import subprocess,tempfile
root=Path(__file__).resolve().parents[1]
code=r'''import Foundation
import AVFoundation
func check(_ ok:Bool,_ label:String) { if !ok { fatalError(label) } }
for rate in [8000.0, 16000.0, 24000.0, 44100.0, 48000.0] {
 for channels in [1,2] {
  let format=AVAudioFormat(commonFormat:.pcmFormatFloat32,sampleRate:rate,channels:AVAudioChannelCount(channels),interleaved:false)!
  let converter=NusyAudioPreprocessor(input:format)!
  var count=0;var total:Float=0
  for start in stride(from:0,to:Int(rate),by:1024) {
   let length=min(1024,Int(rate)-start)
   let input=AVAudioPCMBuffer(pcmFormat:format,frameCapacity:AVAudioFrameCount(length))!;input.frameLength=AVAudioFrameCount(length)
   for channel in 0..<channels { for i in 0..<length { input.floatChannelData![channel][i]=Float(sin(2*Double.pi*440*Double(start+i)/rate))*0.1 } }
   if let output=converter.process(input) {
    check(output.format.sampleRate == 16000 && output.format.channelCount == 1,"canonical format")
    for i in 0..<Int(output.frameLength) { let x=output.floatChannelData![0][i]; check(x.isFinite,"finite conversion"); total += x*x }
    count += Int(output.frameLength)
   }
  }
  check(abs(count-16000)<128,"streaming duration across sample rates")
  check(sqrt(total/Float(count))>0.04 && sqrt(total/Float(count))<0.15,"no silent downmix or destructive gain")
  converter.reset()
 }
}
print("PASS: mono/stereo 8, 16, 24, 44.1 and 48 kHz → native 16 kHz streaming (synthetic, no microphone)")
'''
with tempfile.TemporaryDirectory(prefix='nusy-formats-') as tmp:
 p=Path(tmp)/'main.swift';p.write_text(code);exe=Path(tmp)/'tests'
 subprocess.run(['swiftc',str(root/'NusyAudioPreprocessor.swift'),str(p),'-o',str(exe)],check=True)
 subprocess.run([str(exe)],check=True)
