#!/usr/bin/env python3
"""Offline evaluator acceptance/failure paths with explicitly synthetic audio only."""
from pathlib import Path
import subprocess,tempfile,json,wave,struct,math,shutil
root=Path(__file__).resolve().parents[1]
fixture=r'''import Foundation
let wave=(0..<7200).map { i -> Float in
 let t=Double(i)/16000, e=sin(Double.pi*Double(i)/7200)
 return Float(e*(sin(2*Double.pi*(330*t+300*t*t))*0.1+sin(2*Double.pi*790*t)*0.04))
}
let pcm=wave.map { Float(Int16(($0 * 32767).rounded())) / 32768 }
let f=NusyMFCC().extract(pcm)
let model=NusyAcousticModel(version:NusyAcousticModel.currentVersion,id:UUID(),created:Date(),positives:[f,f,f],negatives:[],threshold:0.96,release:0.8,calibrationPositive:[1,1,1,1],calibrationNegative:[0,0,0,0],evaluationPositive:[1,1,1,1],evaluationNegative:[0,0,0,0])
try JSONEncoder().encode(model).write(to:URL(fileURLWithPath:CommandLine.arguments[1]))
'''
with tempfile.TemporaryDirectory(prefix='nusy-evaluator-') as tmp:
 d=Path(tmp);main=d/'main.swift';main.write_text(fixture)
 gen=d/'generate';binary=d/'evaluate'
 sources=[str(root/'NusyAudioDSP.swift'),str(root/'NusyAudioPreprocessor.swift'),str(root/'NusyWakeWordEngine.swift')]
 subprocess.run(['swiftc','-O',*sources,str(main),'-o',str(gen)],check=True)
 subprocess.run([str(gen),str(d/'model.json')],check=True)
 main.write_text((root/'Tools/evaluate_nusy_hearing.swift').read_text())
 subprocess.run(['swiftc','-O',*sources,str(main),'-o',str(binary)],check=True)
 samples=[0.0]*3200+[math.sin(math.pi*i/7200)*(math.sin(2*math.pi*(330*(i/16000)+300*(i/16000)**2))*0.1+math.sin(2*math.pi*790*i/16000)*0.04) for i in range(7200)]+[0.0]*8000
 with wave.open(str(d/'synthetic.wav'),'wb') as w:
  w.setnchannels(1);w.setsampwidth(2);w.setframerate(16000);w.writeframes(b''.join(struct.pack('<h',round(x*32767)) for x in samples))
 row={'id':'synthetic-1','path':'synthetic.wav','split':'evaluation','session':'held-out','group':'held-out','events':[{'start':0.2,'end':0.65}]}
 manifest={'model':'model.json','datasetKind':'synthetic','recordings':[row]}
 def run(m):
  path=d/'manifest.json';path.write_text(json.dumps(m));return subprocess.run([str(binary),str(path)],text=True,capture_output=True)
 result=run(manifest);assert result.returncode==0,result.stderr
 report=json.loads(result.stdout);assert report['datasetKind']=='synthetic' and report['calls']==1 and report['hits']==1,report
 assert report['negativeHours']>0 and report['algorithmicLatencyMS']['p50'] is not None
 shutil.copyfile(d/'synthetic.wav',d/'copy.wav')
 result=run({**manifest,'recordings':[row,{**row,'id':'copy','path':'copy.wav'}]});assert result.returncode!=0 and 'duplicado' in result.stderr,result.stderr
 result=run({**manifest,'recordings':[row,{**row,'id':'leak','split':'train'}]});assert result.returncode!=0 and 'Vazamento' in result.stderr,result.stderr
 result=run({**manifest,'recordings':[{**row,'events':[],'needsWordBoundaryAnnotation':True}]});assert result.returncode!=0 and 'Anote' in result.stderr
 result=run({**manifest,'recordings':[]});assert result.returncode!=0 and 'Sem gravações' in result.stderr
 # A negative-only experiment has no fabricated recall or latency.
 result=run({**manifest,'recordings':[{**row,'events':[]}]});assert result.returncode==0,result.stderr
 report=json.loads(result.stdout);assert report['recall'] is None and report['algorithmicLatencyMS']['p50'] is None
 print('PASS: offline synthetic evaluation, null missing metrics, audio/session leakage guards and required annotations')
