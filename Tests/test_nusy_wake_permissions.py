#!/usr/bin/env python3
"""Turning "Ei, Nusy" on asks macOS for speech, then the microphone. With answers held back and given later:
an attempt turned off meanwhile asks nothing more, shows no "no" and never starts hearing; only the newest
attempt goes on; a "no" to the attempt in flight still shows the right guidance."""
from pathlib import Path
import subprocess, tempfile, re, sys
root = Path(__file__).resolve().parents[1]
code = r'''import Foundation
func check(_ ok: Bool, _ what: String) { if !ok { print("FAIL: " + what); exit(1) } }
// macOS, simulated: each question is held until the test answers it.
var speechAsks: [(Bool) -> Void] = [], micAsks: [(Bool) -> Void] = []
var began = 0, refused: [NusyWakePermissions.Refused] = []
func fresh() -> NusyWakePermissions {
    speechAsks = []; micAsks = []; began = 0; refused = []
    let p = NusyWakePermissions(asker: .init(speech: { speechAsks.append($0) }, microphone: { micAsks.append($0) }))
    p.onGranted = { began += 1 }
    p.onRefused = { refused.append($0) }
    return p
}
func quiet() -> Bool { began == 0 && refused.isEmpty }

// On, off, then the speech answer: no microphone question, no notice, no hearing.
var p = fresh()
p.start(); p.invalidate()
speechAsks[0](true)
check(micAsks.isEmpty && quiet(), "late speech yes after off")
speechAsks[0](false)
check(quiet(), "late speech no after off shows nothing")

// On, speech yes, off, then the microphone answer (yes or no): nothing.
p = fresh()
p.start(); speechAsks[0](true)
check(micAsks.count == 1, "the microphone is asked next")
p.invalidate()
micAsks[0](true); check(quiet(), "late microphone yes after off")
micAsks[0](false); check(quiet(), "late microphone no after off")

// On, off, on: only the newest attempt goes on, whatever order the answers come in.
p = fresh()
p.start(); p.invalidate(); p.start()
check(speechAsks.count == 2, "the new attempt asks for itself")
speechAsks[0](true)
check(micAsks.isEmpty && quiet(), "the old attempt's answer is dropped")
speechAsks[1](true)
check(micAsks.count == 1, "the newest asks for the microphone, once")
micAsks[0](true)
check(began == 1 && refused.isEmpty, "and only it starts hearing")
// The same, the newest answering first.
p = fresh()
p.start(); p.invalidate(); p.start()
speechAsks[1](true); micAsks[0](true)
check(began == 1, "newest first")
speechAsks[0](true)
check(micAsks.count == 1 && began == 1 && refused.isEmpty, "the old one, late, changes nothing")

// Asked to start again while macOS is still asking: one question, one start.
p = fresh()
p.start(); p.start(); p.start()
check(speechAsks.count == 1 && p.asking, "no second question while one is open")
speechAsks[0](true); p.start()
check(micAsks.count == 1, "nor while the microphone is being asked")
micAsks[0](true)
check(began == 1 && !p.asking, "started once")

// A "no" to the attempt in flight still says what to do.
p = fresh()
p.start(); speechAsks[0](false)
check(refused == [.speech] && micAsks.isEmpty && began == 0, "speech refused: speech guidance, no microphone question")
p.start()
check(speechAsks.count == 2, "after a no, turning it on asks again")
speechAsks[1](true); micAsks[0](false)
check(refused == [.speech, .microphone] && began == 0, "microphone refused: microphone guidance")
print("PASS: only the newest 'ligar' may ask, warn or start hearing")
'''
with tempfile.TemporaryDirectory(prefix='nusy-wake-perm-') as tmp:
    p = Path(tmp) / 'main.swift'; p.write_text(code); exe = Path(tmp) / 'tests'
    subprocess.run(['swiftc', '-swift-version', '5', str(root/'NusyWakePermissions.swift'), str(p), '-o', str(exe)], check=True)
    subprocess.run([str(exe)], check=True)

# The listener uses it: no permission asked outside it, and off/suspended drops what's in flight.
src = (root/'NusySimpleWake.swift').read_text()
start = re.search(r'func start\(\) \{(.*?)\n    \}', src, re.S).group(1)
stop = re.search(r'func stop\(\) \{(.*?)\n    \}', src, re.S).group(1)
fail = []
if 'permissions.start()' not in start or 'requestAuthorization' in start: fail.append('start goes through the attempt')
if 'permissions.invalidate()' not in stop: fail.append('stop invalidates the attempt')
if src.count('requestAuthorization') != 1 or src.count('requestAccess(for: .audio)') != 1: fail.append('asked only in the asker')
if 'NusySimpleWake.shared.stop()' not in (root/'main.swift').read_text(): fail.append('suspending goes through stop')
for f in fail: print('FAIL: ' + f)
sys.exit(1 if fail else 0)
