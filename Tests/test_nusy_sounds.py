#!/usr/bin/env python3
"""Technical identity contract: actual 24-bit taps, timing and playback/mute policy."""
from pathlib import Path
import importlib.util, json, math, subprocess, tempfile, wave
root = Path(__file__).resolve().parents[1]
spec = importlib.util.spec_from_file_location('tap_generator', root / 'Tools/make_nusy_sounds.py')
generator = importlib.util.module_from_spec(spec); spec.loader.exec_module(generator)
manifest = json.loads((root / 'Assets/NusySounds/nusy_sound_identity.json').read_text())
expected = {'call': ('nusy_call.wav', 2, .45, .70), 'complete': ('nusy_success.wav', 3, .60, .90), 'clarify': ('nusy_clarification.wav', 2, .50, .80)}
for cue, (filename, count, minimum, maximum) in expected.items():
    definition = manifest[cue]
    assert definition['file'] == filename and len(definition['taps']) == count
    assert 0 <= definition['taps'][0] < .025
    with wave.open(str(root / 'Assets/NusySounds' / filename)) as f:
        assert f.getframerate() == 48000 and f.getsampwidth() == 3, '48 kHz / 24-bit PCM'
        assert f.getnchannels() == 1, 'centered, fully mono-compatible tapping'
        duration = f.getnframes() / f.getframerate()
        assert minimum <= duration <= maximum
        assert abs(duration - definition['duration']) < 1 / 48000
        raw = f.readframes(f.getnframes())
    signal = [int.from_bytes(raw[i:i+3], 'little', signed=True) / 8388608 for i in range(0, len(raw), 3)]
    peak = max(abs(value) for value in signal)
    true_peak = generator.true_peak(signal)
    assert true_peak < 10 ** (-3 / 20), 'true-peak ceiling -3 dBTP'
    assert .4 <= peak <= .55 and abs(sum(signal) / len(signal)) < .0003
    assert max(abs(value) for value in signal[-240:]) < .0001, 'clean natural tail'
    first_audible = next(i for i, value in enumerate(signal) if abs(value) > peak * .1) / 48000
    assert first_audible < .025, 'immediate asset response'
    assert any(abs(v) > peak * .01 for v in signal[-int(.08*48000):]), 'no excessive empty tail'
    # Each annotated beat must contain an audible rounded impact, separated by a quieter valley.
    for time in definition['taps']:
        region = signal[int(time*48000):int((time+.055)*48000)]
        assert max(abs(v) for v in region) > peak * .35
    for before, after in zip(definition['taps'], definition['taps'][1:]):
        middle = signal[int((after-.035)*48000):int((after-.008)*48000)]
        assert math.sqrt(sum(v*v for v in middle)/len(middle)) < peak * .18, 'separate tactile taps, not a sustained jingle'
    print(f'{filename}: {duration:.2f}s, {count} taps, true peak {20*math.log10(true_peak):.2f} dBTP, onset {first_audible*1000:.1f}ms')
assert manifest['clarify']['taps'][1] - manifest['clarify']['taps'][0] > manifest['call']['taps'][1] - manifest['call']['taps'][0] + .07
code = r'''import Foundation
import AVFoundation
var gate = NusySoundGate()
func check(_ yes: Bool) { if !yes { fatalError("sound policy") } }
check(gate.accept(.call, at: 10, enabled: true, volume: 0.4))
check(!gate.accept(.call, at: 10.1, enabled: true, volume: 0.4))
check(gate.accept(.complete, at: 10.2, enabled: true, volume: 0.4))
check(!gate.accept(.call, at: 10.3, enabled: true, volume: 0.4))
check(!gate.accept(.clarify, at: 11, enabled: false, volume: 0.4))
check(!gate.accept(.clarify, at: 12, enabled: true, volume: 0))
check(gate.accept(.clarify, at: 13, enabled: true, volume: 0.4))
let data = try Data(contentsOf: URL(fileURLWithPath: CommandLine.arguments[1]))
let definitions = try JSONDecoder().decode([String: NusySoundDefinition].self, from: data)
check(definitions["complete"]?.taps.count == 3)
check(definitions.values.allSatisfy { $0.isValid })
let directory = URL(fileURLWithPath: CommandLine.arguments[1]).deletingLastPathComponent()
for definition in definitions.values {
 let file = try AVAudioFile(forReading: directory.appendingPathComponent(definition.file))
 check(file.fileFormat.sampleRate == 48000 && file.fileFormat.streamDescription.pointee.mBitsPerChannel == 24)
 check(file.fileFormat.channelCount == 1 && abs(Double(file.length) / 48000 - definition.duration) < 0.0001)
}
let sequence = NusySoundPulseSequence()
var beats: [Int] = []
sequence.start([0, 0.02, 0.04], after: 0) { beats.append($0) }
RunLoop.main.run(until: Date().addingTimeInterval(0.07))
check(beats == [0, 1, 2])
beats = []
sequence.start([0, 0.04, 0.08], after: 0) { beats.append($0) }
RunLoop.main.run(until: Date().addingTimeInterval(0.015))
sequence.cancel()
RunLoop.main.run(until: Date().addingTimeInterval(0.10))
check(beats == [0])
beats = []
sequence.start([0.04, 0.08], after: 0) { _ in beats.append(9) }
sequence.start([0], after: 0) { _ in beats.append(1) }
RunLoop.main.run(until: Date().addingTimeInterval(0.10))
check(beats == [1])
print("PASS: tactile PCM assets, beat alignment, replacement/cancellation, repeat limiting and mute")
'''
with tempfile.TemporaryDirectory(prefix='nusy-sounds-') as tmp:
    p = Path(tmp) / 'main.swift'; p.write_text(code)
    exe = Path(tmp) / 'tests'
    subprocess.run(['swiftc', str(root / 'NusySound.swift'), str(p), '-o', str(exe)], check=True)
    subprocess.run([str(exe), str(root / 'Assets/NusySounds/nusy_sound_identity.json')], check=True)
