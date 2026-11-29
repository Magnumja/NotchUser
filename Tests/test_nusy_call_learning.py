#!/usr/bin/env python3
"""Learning the person's own call: only a short "Ei, …" missed and then heard, twice. No microphone."""
from pathlib import Path
import subprocess, tempfile
root = Path(__file__).resolve().parents[1]
code = r'''import Foundation
var bad = 0
func check(_ y: Bool, _ l: String) { if !y { print("FAIL", l); bad += 1 } }
let known: Set<String> = ["nusy", "nuzi", "nu zi"], everyday: Set<String> = ["isso", "nossa", "use", "usa", "de", "que"]
func g(_ s: String) -> String? { NusyCallLearning.guess(s, known: known, everyday: everyday) }
check(g("Ei, Usei") == "usei", "a short call written another way")
check(g("Ei, Nossi") == "nossi" && g("ei nu ze") == "nu ze", "one or two words after the greeting")
for s in ["Ei, que horas são", "Ei, Nuzi", "Ei, nossa", "Ei, isso", "ei você", "Ei, Siri", "abre o safari", "nossi", "Ei", "ei 12", "Ei, mano", "ei u"] { check(g(s) == nil, "not a guess: \(s)") }
var l = NusyCallLearning()
let t0 = Date(timeIntervalSince1970: 1_000_000)
l.missed("usei", at: t0)
check(l.called(at: t0.addingTimeInterval(3)) == nil, "once isn't enough")
l.missed("usei", at: t0.addingTimeInterval(20))
check(l.called(at: t0.addingTimeInterval(23)) == nil, "the same occasion again doesn't count twice")
l.missed("usei", at: t0.addingTimeInterval(500))
check(l.called(at: t0.addingTimeInterval(505)) == "usei", "twice, on different occasions: learned")
check(l.guesses["usei"] == nil, "and forgotten as a guess")
l.missed("nossi", at: t0)
check(l.called(at: t0.addingTimeInterval(15)) == nil && l.guesses["nossi"] == nil, "too long after the miss doesn't count")
l.missed("nossi", at: t0.addingTimeInterval(1000))
_ = l.called(at: t0.addingTimeInterval(1003))
l.missed("nossi", at: t0.addingTimeInterval(1000 + 20 * 86400))
check(l.called(at: t0.addingTimeInterval(1003 + 20 * 86400)) == nil, "old guesses are forgotten after two weeks")
check(l.called(at: t0.addingTimeInterval(2_000_000)) == nil, "a call with no miss before it learns nothing")
if bad > 0 { exit(1) }
print("PASS: call learning: short misses only, twice on different occasions, forgotten after two weeks")
'''
with tempfile.TemporaryDirectory(prefix='nusy-call-learning-') as tmp:
    p = Path(tmp) / 'main.swift'; p.write_text(code); exe = Path(tmp) / 't'
    subprocess.run(['swiftc', str(root / 'NusyCallLearning.swift'), str(p), '-o', str(exe)], check=True)
    subprocess.run([str(exe)], check=True)
