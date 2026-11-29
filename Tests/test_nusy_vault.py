#!/usr/bin/env python3
"""The key sealed to this Mac: opens again, isn't readable in the file, and only for its own name. Fake values, temporary folder."""
from pathlib import Path
import subprocess, tempfile
root = Path(__file__).resolve().parents[1]
code = r'''import Foundation
func check(_ ok: Bool, _ what: String) { if !ok { print("FAIL: " + what); exit(1) } }
NusyVault.folder = URL(fileURLWithPath: CommandLine.arguments[1] + "/vault")
guard NusyVault.available else { print("PASS: no Secure Enclave here, so it isn't offered"); exit(0) }
check(!NusyVault.has("a") && NusyVault.load("a") == nil, "nothing yet")
check(NusyVault.save("FAKE-VALUE-1", as: "a") && NusyVault.has("a") && NusyVault.load("a") == "FAKE-VALUE-1", "opens again")
let f = NusyVault.folder.appendingPathComponent("a.sealed"), d = try! Data(contentsOf: f)
check(!String(decoding: d, as: UTF8.self).contains("FAKE") && !d.base64EncodedString().contains(Data("FAKE-VALUE-1".utf8).base64EncodedString().prefix(12)), "not readable")
check((try! FileManager.default.attributesOfItem(atPath: f.path)[.posixPermissions] as! NSNumber).intValue == 0o600, "only its owner")
check(NusyVault.save("FAKE-VALUE-2", as: "a") && NusyVault.load("a") == "FAKE-VALUE-2", "replaced")
try! FileManager.default.copyItem(at: f, to: NusyVault.folder.appendingPathComponent("b.sealed"))
check(NusyVault.load("b") == nil, "sealed to its own name")
// Damaged anywhere, it just doesn't open: the app goes on.
let good = try! Data(contentsOf: f)
for k in stride(from: 0, to: good.count, by: 7) {
    var broken = good; broken[k] ^= 1; try! broken.write(to: f)
    check(NusyVault.load("a") != "FAKE-VALUE-1", "altered at \(k)")
}
for cut in [0, 1, good.count / 3, good.count - 1] { try! good.prefix(cut).write(to: f); check(NusyVault.load("a") == nil, "cut at \(cut)") }
try! good.write(to: f); check(NusyVault.load("a") == "FAKE-VALUE-2", "whole again")
NusyVault.remove("a"); check(!NusyVault.has("a"), "gone")
print("PASS: sealed to this Mac, unreadable, per name")
'''
with tempfile.TemporaryDirectory(prefix='vault-') as tmp:
    p = Path(tmp) / 'main.swift'; p.write_text(code); exe = Path(tmp) / 't'
    subprocess.run(['swiftc', str(root/'NusyVault.swift'), str(p), '-o', str(exe)], check=True); subprocess.run([str(exe), tmp], check=True)
