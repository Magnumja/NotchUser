#!/usr/bin/env python3
from pathlib import Path
import subprocess, tempfile
root = Path(__file__).resolve().parents[1]
code = r'''import Foundation
func check(_ yes: Bool, _ label: String) { if !yes { fatalError(label) } }
func converts(_ request: String, _ expected: Double) {
 guard let request = NusyConversion.parse(request), case .success(let value) = request.result else { fatalError("parse: " + request) }
 check(abs(value - expected) < 0.0001, "conversion accuracy")
}
converts("converter 5 quilômetros para metros", 5000)
converts("quanto é 25 graus Celsius em Fahrenheit", 77)
converts("converter 32 fahrenheit para celsius", 0)
converts("converter 500 gramas para quilos", 0.5)
converts("converter 2 horas para minutos", 120)
converts("converter -40 celsius para fahrenheit", -40)
converts("convert 5 km to meters", 5000)
converts("convertir 5 km a metros", 5000)
check(NusyCommandIntent.parse("cara ou coroa") == .coinFlip, "coin flip")
check(NusyCommandIntent.parse("sortear um número de 1 a 10") == .randomNumber(1, 10), "random range")
check(NusyCommandIntent.parse("sortear número de 10 a 1") == .unsupported, "backward range rejected")
check(NusyCommandIntent.parse("não converter 5 km para metros") == nil, "negation preserved")
if let request = NusyConversion.parse("converter 5 metros para quilos"), case .failure = request.result {} else { fatalError("incompatible units") }
check(NusyConversion.parse("converter 1 km para metros e abrir Safari") == nil, "no partial compound action")
print("PASS: unit and temperature conversions, local random requests and invalid inputs")
'''
with tempfile.TemporaryDirectory(prefix='nusy-utils-') as tmp:
    p = Path(tmp) / 'main.swift'; p.write_text(code)
    exe = Path(tmp) / 'tests'
    subprocess.run(['swiftc', *[str(root / f) for f in ['NusyUtilities.swift','NusyAIPlan.swift', 'NusyCommandIntent.swift']], str(p), '-o', str(exe)], check=True)
    subprocess.run([str(exe)], check=True)
