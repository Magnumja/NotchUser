#!/usr/bin/env python3
"""Audio watchdog and ephemeral hearing diagnostics; no microphone is opened."""
from pathlib import Path
import subprocess
import tempfile
root = Path(__file__).resolve().parents[1]
code = r'''import Foundation
func check(_ yes: Bool, _ label: String) { if !yes { fatalError(label) } }
let start = Date(timeIntervalSince1970: 100)
var health = NusyAudioHealth(started: start)
check(!health.needsRecovery(at: start.addingTimeInterval(2), engineRunning: true), "startup grace")
check(health.needsRecovery(at: start.addingTimeInterval(4), engineRunning: true), "missing buffers must recover")
health.recordFrame(at: start.addingTimeInterval(4), peak: 0.001)
check(!health.needsRecovery(at: start.addingTimeInterval(5), engineRunning: true), "quiet room is healthy")
check(health.needsRecovery(at: start.addingTimeInterval(5), engineRunning: false), "stopped engine must recover")
for tick in 5...14 { health.recordFrame(at: start.addingTimeInterval(Double(tick)), peak: 0.03) }
check(!health.needsRecovery(at: start.addingTimeInterval(14), engineRunning: true), "first recognition gets time to load its local model")
for tick in 15...35 { health.recordFrame(at: start.addingTimeInterval(Double(tick)), peak: 0.03) }
check(!health.needsRecovery(at: start.addingTimeInterval(35.1), engineRunning: true), "music energy without transcription must not restart healthy capture")
health.recognitionAnswered()
check(!health.needsRecovery(at: start.addingTimeInterval(35), engineRunning: true), "responsive recognizer does not restart")
for tick in 36...45 { health.recordFrame(at: start.addingTimeInterval(Double(tick)), peak: 0.03) }
check(!health.needsRecovery(at: start.addingTimeInterval(45), engineRunning: true), "energy is not evidence of a stuck speech recognizer")
let status = NusyHearing.shared
status.receive("private phrase")
check(status.transcript.isEmpty, "background speech is not retained outside diagnostics")
status.isTesting = true
status.receive("Nuzi")
check(status.transcript == "Nuzi", "test displays current interpretation")
status.endTest()
check(status.transcript.isEmpty && !status.isTesting, "closing diagnostics forgets speech")
var resourceReads=0
func resources()->String { resourceReads += 1;return "CPU sample" }
status.publishDiagnostics(rms:0.1,active:true,dropped:0,sampleRate:44100,resources:resources)
check(resourceReads == 0,"hidden diagnostics never poll process resources or publish audio telemetry")
status.diagnosticsVisible=true
status.publishDiagnostics(rms:0.1,active:true,dropped:0,sampleRate:44100,resources:resources)
check(resourceReads == 1 && status.rawRMS == 0.1,"visible diagnostics receive a snapshot")
status.diagnosticsVisible=false
status.beginTest()
status.publishDiagnostics(rms:0.2,active:true,dropped:1,sampleRate:48000,resources:resources)
check(resourceReads == 2 && status.rawRMS == 0.2,"explicit hearing test can still receive telemetry")
status.endTest()
print("PASS: missing audio, stopped engine, continuous speech stalls and private diagnostics")
'''
with tempfile.TemporaryDirectory(prefix='nusy-health-') as tmp:
    path = Path(tmp) / 'main.swift'; path.write_text(code)
    binary = Path(tmp) / 'tests'
    subprocess.run(['swiftc', str(root / 'NusyHearing.swift'), str(path), '-o', str(binary)], check=True)
    subprocess.run([str(binary)], check=True)
