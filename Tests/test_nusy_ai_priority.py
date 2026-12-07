#!/usr/bin/env python3
"""Actual command-bar model: native commands bypass AI; unsupported models keep search."""
from pathlib import Path
import subprocess,tempfile
root=Path(__file__).resolve().parents[1]
source=(root/'main.swift').read_text()
model=source.split('    final class Model: ObservableObject {',1)[1].split('\n    }',1)[0]
code='''import Foundation
import Combine
struct NotchCommand { var id:String }
enum CommandReader {
 static var searches=0
 static func understand(_ input:String)->NotchCommand? { input == "abrir Spotify" ? .init(id:"native") : nil }
 static func read(_ input:String)->NotchCommand? { searches += 1;return input.isEmpty ? nil : .init(id:"search") }
}
final class Settings { static let shared=Settings();var resolved="pt" }
final class NusyAI {
 static let shared=NusyAI();var available=true;var previews=0
 func fallbackCommand(for input:String)->NotchCommand? { previews += 1;return available && !input.isEmpty ? .init(id:"localAI") : nil }
}
final class Model: ObservableObject {
'''+model+'''
}
func check(_ yes:Bool,_ label:String) { if !yes { fatalError(label) } }
let model=Model();model.text="abrir Spotify"
check(model.command?.id == "native" && NusyAI.shared.previews == 0,"known native command never checks the model")
model.text="me dê uma ideia para organizar meu dia"
check(model.command?.id == "localAI" && CommandReader.searches == 0,"unknown request uses the AI preview without searching")
NusyAI.shared.available=false
check(model.command?.id == "search" && CommandReader.searches == 1,"unavailable AI preserves explicit command-bar search")
print("PASS: native priority, model fallback and existing search when AI is unavailable")
'''
with tempfile.TemporaryDirectory(prefix='nusy-ai-priority-') as tmp:
 p=Path(tmp)/'main.swift';p.write_text(code);exe=Path(tmp)/'tests'
 subprocess.run(['swiftc',str(p),str(root/'NusyDiscovery.swift'),'-o',str(exe)],check=True)
 subprocess.run([str(exe)],check=True)
