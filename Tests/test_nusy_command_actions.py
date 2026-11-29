#!/usr/bin/env python3
"""Exercise production command results without launching apps, searches or playback."""
from pathlib import Path
import subprocess
import tempfile
root = Path(__file__).resolve().parents[1]
source = (root / 'main.swift').read_text()
command = source.split('struct NotchCommand {', 1)[1].split('/// Reads plain sentences', 1)[0]
code = '''import AppKit
func L(_ key: String, _ args: CVarArg...) -> String { key + args.map { String(describing: $0) }.joined(separator: ",") }
enum NotchState { struct Toast { let icon: String; let title: String; let detail: String?; let ok: Bool } }
struct NotchCommand {
''' + command + '''
enum CommandReader { static func target(_ name: String) -> NotchCommand? { nil } }
final class NusyBrain { static let shared = NusyBrain(); func express(_ expression: NusyExpression) {} }
enum NusyMusic { static func begin(_ r:NusyCommandIntent.Music)->NotchState.Toast { .init(icon:"",title:"",detail:nil,ok:true) } }
final class NusyBubble {
 static let shared = NusyBubble()
 var isPresented = true; var displayedText = ""
 var presentationToken = UUID()
 func done(_ text: String, linger: Double, expression: NusyExpression) {}
}
var failures = 0
func check(_ yes: Bool, _ name: String) { if !yes { print("FAIL: " + name); failures += 1 } }
let math = NusyCommandActions.command(for: .calculate("12 vezes 8"))
let answer = math.run()!
check(math.answers && answer.ok && answer.title.hasSuffix("= 96"), "calculation returns a local visible result")
let zero = NusyCommandActions.command(for: .calculate("10 / 0")).run()!
check(!zero.ok && zero.title == "mathZero" && zero.detail != nil, "division by zero explains rather than pretending success")
let invalid = NusyCommandActions.command(for: .calculate("2 +")).run()!
check(!invalid.ok && invalid.title == "mathInvalid", "unfinished arithmetic returns help")
let missing = NusyCommandActions.command(for: .openApp("Missing App")).run()!
check(!missing.ok && missing.title.contains("Missing App") && missing.detail == "appNameHint", "missing app explains name lookup")
let conversion = NusyCommandActions.command(for: .convert("converter 25 celsius para fahrenheit")).run()!
check(conversion.ok && conversion.title == "25 °C = 77 °F", "temperature conversion is a local visible answer")
let invalidUnits = NusyCommandActions.command(for: .convert("converter 5 metros para quilos")).run()!
check(!invalidUnits.ok, "incompatible conversions do not pretend success")
let draw = NusyCommandActions.command(for: .randomNumber(7, 7)).run()!
check(draw.ok && draw.title == "7", "random result respects requested range")
let deferred = NusyCommandActions.command(for: .spotifyPlay)
check(deferred.completionIsDeferred, "starting playback is not a completed request")
let help = NusyCommandActions.command(for: .help)
check(help.answers && help.run()?.detail == "commandHelpBody", "help is a local answer")
let search = NusyCommandActions.command(for: .youtubeSearch("Beyoncé"))
check(search.answers && search.title.contains("Beyoncé"), "YouTube preview preserves the actual query")
if failures > 0 { exit(1) }
print("PASS: local command execution, math errors, app feedback and help")
'''
with tempfile.TemporaryDirectory(prefix='nusy-actions-') as tmp:
    path = Path(tmp) / 'main.swift'; path.write_text(code)
    binary = Path(tmp) / 'tests'
    files = ['NusyCommandActions.swift', 'NusyAIPlan.swift', 'NusyCommandIntent.swift', 'NusyUtilities.swift', 'NusyCalculator.swift', 'NusyExpression.swift']
    subprocess.run(['swiftc', '-swift-version', '5', *[str(root / f) for f in files], str(path), '-o', str(binary)], check=True)
    subprocess.run([str(binary)], check=True)
