#!/usr/bin/env python3
"""The command field comes out of the loose mascot, wherever it is, and stays on its screen."""
from pathlib import Path
import subprocess, tempfile
root = Path(__file__).resolve().parents[1]
code = r'''import AppKit
import SwiftUI
struct NusyAction: Equatable { var title="" }
struct NusyActionRow: View { let actions:[NusyAction]; var body: some View { EmptyView() } }
func check(_ ok: Bool, _ what: String) { if !ok { print("FAIL: " + what); exit(1) } }
let size = CGSize(width: 470, height: 52)
for visible in [CGRect(x: 0, y: 70, width: 1710, height: 1000), CGRect(x: 1710, y: -200, width: 1920, height: 1050), CGRect(x: -1280, y: 0, width: 1280, height: 700)] {
    for fx in [0.0, 0.2, 0.5, 0.8, 1.0] { for fy in [0.0, 0.1, 0.5, 1.0] {
        let m = CGRect(x: visible.minX + fx * (visible.width - 60), y: visible.minY + fy * (visible.height - 30), width: 60, height: 30)
        let p = NusyCommandLayout.place(size, mascot: m, visible: visible)
        check(visible.contains(p.frame), "on screen \(p.frame) \(visible)")
        check(!p.frame.intersects(m), "never over the mascot \(m) \(p.frame)")
        check((0...1).contains(p.anchorX) && abs(p.frame.minX + p.anchorX * p.frame.width - m.midX) < 1, "grows from the mascot")
        check(p.above == (p.frame.minY > m.minY), "side")
    } }
}
print("PASS: the command field grows from the loose mascot and stays on its screen")
'''
with tempfile.TemporaryDirectory(prefix='nusy-command-') as tmp:
    p = Path(tmp) / 'main.swift'; p.write_text(code); exe = Path(tmp) / 'tests'
    subprocess.run(['swiftc', str(root/'NusyAIPlan.swift'), str(root/'NusyThoughtBubble.swift'), str(p), '-o', str(exe)], check=True)
    subprocess.run([str(exe)], check=True)
