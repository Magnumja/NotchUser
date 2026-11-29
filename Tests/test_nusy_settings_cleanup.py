#!/usr/bin/env python3
"""Closing the real settings host stops temporary hearing/training activity."""
from pathlib import Path
import subprocess,tempfile
root=Path(__file__).resolve().parents[1]
source=(root/'main.swift').read_text()
body=source.split('    func windowWillClose(_ notification: Notification) {',1)[1].split('\n    }',1)[0]
code='''import AppKit
final class Settings { static let shared=Settings();var onboarded=false }
final class Permissions { var stopped=false;func stop() { stopped=true } }
final class NusyTrainer { static let shared=NusyTrainer();var active=true;var cancels=0;func cancel() { active=false;cancels += 1 } }
final class NusyVoiceLearning { static let shared=NusyVoiceLearning();var active=true;var cancels=0;func cancel() { active=false;cancels += 1 } }
final class Host { let perms=Permissions();var window:NSWindow?;var forgotten=0;func forgetReturn() { forgotten += 1 };func windowWillClose(_ notification:Notification) {
'''+body+'''
}}
func check(_ ok:Bool,_ label:String) { if !ok { fatalError(label) } }
NusyHearing.shared.diagnosticsVisible=true
NusyHearing.shared.beginTest();NusyHearing.shared.receive("temporary test transcription")
let host=Host();host.windowWillClose(Notification(name:Notification.Name("close")))
check(!NusyHearing.shared.diagnosticsVisible && !NusyHearing.shared.isTesting && NusyHearing.shared.transcript.isEmpty,"closed settings stop diagnostics and clear test text")
check(NusyTrainer.shared.cancels == 1 && NusyVoiceLearning.shared.cancels == 1,"closing cancels only active training")
host.windowWillClose(Notification(name:Notification.Name("close")))
check(NusyTrainer.shared.cancels == 1 && NusyVoiceLearning.shared.cancels == 1,"repeated cleanup never touches inactive saved learning")
check(host.forgotten == 2,"a closed window is never reopened by a permission");check(host.perms.stopped,"permission polling stops")
print("PASS: settings close stops temporary diagnostics and active training without resetting saved learning")
'''
with tempfile.TemporaryDirectory(prefix='nusy-settings-close-') as tmp:
 p=Path(tmp)/'main.swift';p.write_text(code);exe=Path(tmp)/'tests'
 subprocess.run(['swiftc',str(root/'NusyHearing.swift'),str(p),'-o',str(exe)],check=True)
 subprocess.run([str(exe)],check=True)
