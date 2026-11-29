import Foundation
let frontend=NusyMFCC()
let voice=(0..<9600).map { Float(sin(2*Double.pi*Double($0)/16000*430))*0.1 }
let features=frontend.extract(voice)
let negatives=(0..<4).map { band in (0..<120).map { i in (0..<13).map { k in Float(sin(Double(i+k+band)*0.13)+Double(band)) } } }
let model=NusyAcousticModel(version:NusyAcousticModel.currentVersion,id:UUID(),created:Date(),positives:[features,features,features,features],negatives:negatives,threshold:0.999,release:0.8,calibrationPositive:[1,1,1,1],calibrationNegative:[0,0,0,0],evaluationPositive:[1,1,1,1],evaluationNegative:[0,0,0,0])
let detector=NusyPersonalWakeWordEngine(model:model)
var usage=rusage(); getrusage(RUSAGE_SELF,&usage)
func cpu(_ u:rusage)->Double { Double(u.ru_utime.tv_sec+u.ru_stime.tv_sec)+Double(u.ru_utime.tv_usec+u.ru_stime.tv_usec)/1e6 }
let before=cpu(usage),wall=Date(),duration=60.0
var seed:UInt64=12345
let chunk=(0..<320).map { _ -> Float in seed = seed &* 6364136223846793005 &+ 1;return Float(Int64(bitPattern:seed)>>40)/8388608*0.015 }
var cursor:Int64=0,hits=0
for _ in 0..<Int(duration*50) { cursor += Int64(chunk.count); if detector.process(chunk,endingAt:cursor) != nil { hits += 1 } }
getrusage(RUSAGE_SELF,&usage)
let result:[String:Any] = ["kind":"synthetic DSP workload; NOT acoustic accuracy", "simulatedAudioSeconds":duration,"references":8,"negativeReferenceFrames":120,"wallSeconds":Date().timeIntervalSince(wall),"cpuSeconds":cpu(usage)-before,"realtimeEquivalentCPUPercent":(cpu(usage)-before)/duration*100,"maxRSSBytes":usage.ru_maxrss,"emittedEventsInFixture":hits,"limits":"Offline throughput, fixed repeated synthetic noise, not real microphone/voices, no end-to-end latency or production stability claim."]
print(String(data:try JSONSerialization.data(withJSONObject:result,options:[.prettyPrinted,.sortedKeys]),encoding:.utf8)!)
