#!/usr/bin/env python3
"""Compile the production health reader and exercise synthetic + live reports."""
from pathlib import Path
import subprocess
import tempfile
root = Path(__file__).resolve().parents[1]
with tempfile.TemporaryDirectory(prefix='nusy-health-') as tmp:
    path = Path(tmp) / 'main.swift'
    path.write_text('''import Foundation
import AVFoundation
import Speech
func L(_ key: String, _ args: CVarArg...) -> String { key + args.map { String(describing: $0) }.joined(separator: ",") }
enum Battery { static func level() -> (plugged: Bool, percent: Int)? { nil } }
struct Settings { static let shared = Settings(); var nusyWake: Bool { false }; var resolved: String { "pt" } }
var failures = 0
func check(_ yes: Bool, _ name: String) { if !yes { print("FAIL: " + name); failures += 1 } }
for phrase in ["Oi, tudo bem?", "Nusy, você está bem?", "está funcionando tudo ok?", "como está meu Mac?", "hello how are you?", "hola, todo bien?"] {
 check(MacHealth.isRequest(phrase), "recognize: " + phrase)
}
for phrase in ["abre tudo bem", "pesquisa como está meu Mac", "não está tudo bem", "fecha o terminal"] {
 check(!MacHealth.isRequest(phrase), "do not intercept: " + phrase)
}
let normal = MacHealth.Snapshot(thermal: .nominal, freeDiskBytes: 100_000_000_000, memoryPressure: 1, battery: (true, 90), voiceReady: true)
let ok = MacHealth.report(normal)
check(ok.ok && ok.title == "healthOK", "measured healthy summary")
check(ok.detail.contains("healthScope"), "state limits of check")
let warning = MacHealth.Snapshot(thermal: .serious, freeDiskBytes: 1_000_000_000, memoryPressure: 4, battery: (false, 8), voiceReady: false)
let bad = MacHealth.report(warning)
check(!bad.ok && bad.title == "healthWarning", "warnings affect summary")
for key in ["healthHot", "healthDiskLow", "healthMemoryHigh", "healthBatteryLow", "healthVoiceProblem"] {
 check(bad.detail.contains(key), "includes " + key)
}
let missing = MacHealth.Snapshot(thermal: .nominal, freeDiskBytes: nil, memoryPressure: nil, battery: nil, voiceReady: nil)
check(MacHealth.report(missing).title == "healthPartial", "missing measurements not healthy")
check(MacHealth.report(missing).detail.contains("healthUnavailable"), "missing measurements visible")
check(MacHealth.report(MacHealth.Snapshot(thermal: .fair, freeDiskBytes: normal.freeDiskBytes, memoryPressure: 2, battery: (true, 5), voiceReady: nil)).detail.contains("healthMemoryHigh"), "warning memory pressure mapping")
let live = MacHealth.capture()
check(live.freeDiskBytes != nil, "read real local disk capacity")
print("Live check: disk available=\\(live.freeDiskBytes != nil), pressure=\\(String(describing: live.memoryPressure)), thermal=\\(live.thermal.rawValue)")
if failures > 0 { exit(1) }
print("PASS: health requests, warnings, missing data and live capture")
''')
    binary = Path(tmp) / 'tests'
    subprocess.run(['swiftc', '-swift-version', '5', str(root / 'MacHealth.swift'), str(path), '-o', str(binary)], check=True)
    subprocess.run([str(binary)], check=True)
