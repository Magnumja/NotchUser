#!/usr/bin/env python3
"""What sits beside the camera ends before the camera does, at every size of the notch, closed or open."""
from pathlib import Path
import subprocess, tempfile
root = Path(__file__).resolve().parents[1]
src = (root / 'main.swift').read_text()
enum = 'enum ClosedSide {' + src.split('enum ClosedSide {', 1)[1].split('\n}\n', 1)[0] + '\n}\n'
band = 'struct OpenBand {' + src.split('struct OpenBand {', 1)[1].split('\n}\n', 1)[0] + '\n}\n'
code = 'import Foundation\n' + band + enum + r'''
func check(_ ok: Bool, _ what: String) { if !ok { print("FAIL: " + what); exit(1) } }
for h in [28.0, 32, 37] as [CGFloat] {
    for s in stride(from: 0.7, through: 1.6, by: 0.05) {
        let side = ClosedSide.width(notchH: h, .picture, scale: s), room = ClosedSide.room(side: side, notchH: h)
        check(ClosedSide.wave(side: side, notchH: h) <= room, "the wave at \(s), \(h)")
        check(ClosedSide.wave(side: side, notchH: h) >= 16, "the wave still reads as one at \(s), \(h)")
        check(h - 12 <= room, "the cover at \(s), \(h)")
        check(18 <= room, "the bars at \(s), \(h)")
        let wide = ClosedSide.width(notchH: h, .clock, scale: s)
        check(ClosedSide.room(side: wide, notchH: h) >= 45, "a clock at \(s), \(h)")
        let widest = ClosedSide.width(notchH: h, .symbolAndClock, scale: s)
        check(ClosedSide.room(side: widest, notchH: h) >= 59, "10 min with its symbol at \(s), \(h)")
    }
}
let normal = ClosedSide.width(notchH: 32, .picture, scale: 1)
check(normal == 44 && ClosedSide.padding(side: normal, notchH: 32) == 13 && ClosedSide.wave(side: normal, notchH: 32) == 26, "the normal size is as it was")
for scale in [0.85, 1, 1.1] as [CGFloat] {
    let band = OpenBand(width: 480, notchW: 179, scale: scale)
    // Where the mic starts on screen, from the camera's middle: past the camera's edge.
    check(band.camera / 2 * scale >= 179 / 2 + 4, "the mic clears the camera at \(scale)")
    check(band.ear >= 22, "the mic has room at \(scale)")
}
print("PASS: nothing beside the camera goes under it")
'''
with tempfile.TemporaryDirectory(prefix='side-') as tmp:
    p = Path(tmp) / 'main.swift'; p.write_text(code); exe = Path(tmp) / 't'
    subprocess.run(['swiftc', str(p), '-o', str(exe)], check=True); subprocess.run([str(exe)], check=True)
