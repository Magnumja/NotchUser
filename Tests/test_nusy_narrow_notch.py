#!/usr/bin/env python3
"""At the smallest side pieces Nusy's face leaves the closed notch (and only its face), and Settings says so."""
from pathlib import Path
import re, subprocess, tempfile
root = Path(__file__).resolve().parents[1]
src = (root / 'main.swift').read_text()
def line(start):
    found = [l for l in src.splitlines() if l.strip().startswith(start)]
    assert len(found) == 1, (start, len(found))
    return found[0] + '\n'
body = line('static let sideRange') + line('var sidesTooNarrow') + line('var nusyInNotch: Bool') + line('var nusyFaceInNotch')
code = 'import Foundation\nenum Place { case notch, floating }\nstruct Settings {\nvar sideScale: Double; var nusyEnabled = true; var nusyPlace = Place.notch\n' + body + '}\n' + r'''
func check(_ ok: Bool, _ what: String) { if !ok { print("FAIL: " + what); exit(1) } }
check(!Settings(sideScale: 0.7).nusyFaceInNotch, "gone at the minimum")
check(Settings(sideScale: 0.7).nusyInNotch, "but still answers in the notch")
check(!Settings(sideScale: 0.705).nusyFaceInNotch, "a hair above counts as the minimum")
check(Settings(sideScale: 0.75).nusyFaceInNotch && Settings(sideScale: 1).nusyFaceInNotch, "there above it")
check(!Settings(sideScale: 1, nusyEnabled: false).nusyFaceInNotch, "off is off")
check(!Settings(sideScale: 1, nusyPlace: .floating).nusyFaceInNotch, "floating isn't in the notch")
'''
with tempfile.TemporaryDirectory(prefix='narrow-') as tmp:
    p = Path(tmp) / 'main.swift'; p.write_text(code); exe = Path(tmp) / 't'
    subprocess.run(['swiftc', str(p), '-o', str(exe)], check=True); subprocess.run([str(exe)], check=True)
assert '$settings.sideScale, Settings.sideRange)' in src, 'the slider and the rule share one minimum'
for key in ('nusyNarrowHint', 'nusyNarrowOut'):
    entry = re.search(r'"%s": \[(.*)\]' % key, src).group(1)
    assert all('"%s":' % l in entry for l in ('en', 'pt', 'es')), key
print("PASS: Nusy leaves the closed notch at its narrowest, with a warning")
