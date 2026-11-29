#!/usr/bin/env python3
"""Coming to Nusy from any side of its end of the notch is coming to Nusy; the rest still opens the notch."""
from pathlib import Path
import subprocess, tempfile
root = Path(__file__).resolve().parents[1]
fn = '    static func zone(of nusy: CGRect, in notch: CGRect) -> CGRect? {' + (root / 'main.swift').read_text().split('    static func zone(of nusy: CGRect, in notch: CGRect) -> CGRect? {', 1)[1].split('\n    }\n', 1)[0] + '\n    }\n'
code = 'import AppKit\nenum B {\n' + fn + '}\n' + r'''
func check(_ ok: Bool, _ what: String) { if !ok { print("FAIL: " + what); exit(1) } }
let notch = CGRect(x: 700, y: 900, width: 310, height: 32)
for (nusy, right) in [(CGRect(x: 955, y: 908, width: 30, height: 16), true), (CGRect(x: 725, y: 908, width: 30, height: 16), false)] {
    let z = B.zone(of: nusy, in: notch)!
    check(z.contains(nusy), "Nusy itself")
    for y in [901.0, 916, 931] { check(z.contains(CGPoint(x: right ? 1008 : 702, y: y)), "from the edge, at any height") }
    check(!z.contains(CGPoint(x: 855, y: 916)), "the camera's part isn't Nusy")
    check(!z.contains(CGPoint(x: right ? 720 : 990, y: 916)), "the other side isn't Nusy")
    check(z.width < notch.width / 2, "most of the notch still opens it")
}
check(B.zone(of: CGRect(x: 100, y: 100, width: 30, height: 16), in: notch) == nil, "another screen's Nusy")
print("PASS: Nusy's side is Nusy's, the rest opens the notch")
'''
with tempfile.TemporaryDirectory(prefix='zone-') as tmp:
    p = Path(tmp) / 'main.swift'; p.write_text(code); exe = Path(tmp) / 't'
    subprocess.run(['swiftc', str(p), '-o', str(exe)], check=True); subprocess.run([str(exe)], check=True)
