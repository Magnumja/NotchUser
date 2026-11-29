#!/usr/bin/env python3
"""Only the system's own tidying up is refused; everything else still quits the app."""
from pathlib import Path
import subprocess, tempfile
root = Path(__file__).resolve().parents[1]
rule = 'enum QuitRequest {' + (root / 'main.swift').read_text().split('enum QuitRequest {', 1)[1].split('\n}\n', 1)[0] + '\n}\n'
code = 'import Foundation\n' + rule + r'''
func check(_ ok: Bool, _ what: String) { if !ok { print("FAIL: " + what); exit(1) } }
check(QuitRequest.ignored(from: "/usr/libexec/linkd", reason: nil), "Siri's service")
for p in ["", "/System/Library/CoreServices/loginwindow.app/Contents/MacOS/loginwindow", "/usr/bin/osascript", "/System/Library/CoreServices/Dock.app/Contents/MacOS/Dock", "/tmp/usr/libexec/linkd", "/Applications/NotchUser.app/Contents/MacOS/NotchUser"] {
    check(!QuitRequest.ignored(from: p, reason: nil), p)
}
check(!QuitRequest.ignored(from: "/usr/libexec/linkd", reason: 0x6C6F676F), "with a reason, the session is ending")
print("PASS: only the system's own tidying up is refused")
'''
with tempfile.TemporaryDirectory(prefix='quit-') as tmp:
    p = Path(tmp) / 'main.swift'; p.write_text(code); exe = Path(tmp) / 't'
    subprocess.run(['swiftc', str(p), '-o', str(exe)], check=True); subprocess.run([str(exe)], check=True)
