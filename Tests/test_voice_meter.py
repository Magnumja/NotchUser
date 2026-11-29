#!/usr/bin/env python3
"""The command bar's voice level: quiet rooms and steady noise don't move Nusy, a voice does."""
from pathlib import Path
import subprocess, tempfile
root = Path(__file__).resolve().parents[1]
body = (root / 'main.swift').read_text().split('    struct VoiceMeter {', 1)[1].split('\n    private func receive(', 1)[0]
code = 'import Foundation\nstruct VoiceMeter {' + body + r'''
func check(_ ok: Bool, _ what: String) { if !ok { print("FAIL: " + what); exit(1) } }
func run(_ m: inout VoiceMeter, _ amp: Float, _ seconds: Double, from t: inout Double) -> [Double] {
    var out: [Double] = []
    for _ in 0..<Int(seconds / 0.02) { t += 0.02; if let l = m.feed((0..<320).map { amp * sin(Float($0) * 0.7) }, at: t) { out.append(l) } }
    return out
}
var m = VoiceMeter(), t = 0.0
let quiet = run(&m, 0.004, 2, from: &t)
check(quiet.allSatisfy { $0 == 0 } && (18...21).contains(quiet.count), "silence is still, ten times a second: \(quiet.count)")
let soft = run(&m, 0.06, 0.5, from: &t).dropFirst().reduce(0, max), loud = run(&m, 0.4, 0.5, from: &t).dropFirst().reduce(0, max)
check(soft > 0.2 && loud > soft && loud <= 1, "louder moves more: \(soft) \(loud)")
check(run(&m, 0.004, 0.5, from: &t).last == 0, "back to still")
var noisy = VoiceMeter()
check(run(&noisy, 0.015, 2, from: &t).allSatisfy { $0 == 0 }, "a fan isn't a voice")
check(noisy.feed([], at: t + 1) == 0, "nothing heard")
print("PASS: voice level follows the voice and ignores the room")
'''
with tempfile.TemporaryDirectory(prefix='meter-') as tmp:
    p = Path(tmp) / 'main.swift'; p.write_text(code); exe = Path(tmp) / 't'
    subprocess.run(['swiftc', str(p), '-o', str(exe)], check=True); subprocess.run([str(exe)], check=True)
