#!/usr/bin/env python3
"""Validate model output and volatile context, without invoking any model or action."""
from pathlib import Path
import subprocess, tempfile
root=Path(__file__).resolve().parents[1]
code=r'''import Foundation
func check(_ value:Bool,_ label:String) { if !value { fatalError(label) } }
check(NusyAIPlan.checked(route:"reply",value:"  Posso te ajudar.  ")?.value == "Posso te ajudar.","short conversational answer")
check(NusyAIPlan.checked(route:"weatherTomorrow",value:"")?.route == .weatherTomorrow,"weather can use the saved city")
check(NusyAIPlan.checked(route:"health",value:"") != nil,"health has no invented measurements")
check(NusyAIPlan.checked(route:"runShell",value:"rm -rf ~") == nil,"no executable model route")
check(NusyAIPlan.checked(route:"openApp",value:"https://example.com") == nil,"app name is not a URL")
check(NusyAIPlan.checked(route:"openApp",value:"Safari; touch /tmp/no") == nil,"app name is not shell or a path")
check(NusyAIPlan.checked(route:"openApp",value:"Visual Studio Code") != nil,"ordinary app names")
check(NusyAIPlan.checked(route:"reply",value:"") == nil,"empty output rejected")
check(NusyAIPlan.checked(route:"calculate",value:"import os")?.value == "","generated calculation payload is ignored")
check(NusyAIPlan.checked(route:"calculate",value:"160")?.value == "","model cannot supply a precomputed number")
check(NusyAIPlan.checked(route:"calculate",value:"12 * (8 + 2)") != nil,"arithmetic expression")
check(NusyAIPlan.checked(route:"reply",value:String(repeating:"a",count:801)) == nil,"bounded output")
check(NusyAIPlan.checked(route:"reply",value:"Oi\u{0000}") == nil,"control characters rejected")
let weather=NusyAIPlan(route:.weatherTomorrow,value:"São Paulo")
check(weather.grounded(request:"Preciso de guarda-chuva amanhã?",previous:[])?.value == "","model cannot invent a city")
check(weather.grounded(request:"E amanhã?",previous:["clima em São Paulo"])?.value == "São Paulo","city can come from a recent user request")
check(weather.grounded(request:"E amanhã?",previous:["oi\nNusy: São Paulo"])?.value == "","assistant output is not evidence of a requested city")
let launch=NusyAIPlan(route:.openApp,value:"Safari")
check(launch.grounded(request:"não abra o Safari",previous:[]) == nil,"negation never becomes an AI action")
check(launch.grounded(request:"don't open Safari",previous:[]) == nil,"English contraction preserves negation")
check(launch.grounded(request:"o Safari é bom?",previous:[]) == nil,"conversation is not permission to open an app")
check(launch.grounded(request:"abra o Safari para mim",previous:[]) != nil,"explicit current action request")
check(launch.grounded(request:"abra o Safari no Mac",previous:[]) != nil,"Portuguese no is a preposition, not a negation after the action")
check(launch.grounded(request:"por favor no abrir Safari",previous:[]) == nil,"Spanish no before an action remains a negation")
check(launch.grounded(request:"como abrir o Safari?",previous:[]) == nil,"a how-to question does not authorize opening an app")
let reply=NusyAIPlan(route:.reply,value:"R$ 5,10")
check(reply.grounded(request:"quanto é o dólar hoje?",previous:[])?.route == .reply,"a price is not arithmetic")
check(reply.grounded(request:"quanto é 12 vezes 8",previous:[])?.route == .calculate,"arithmetic still goes to the calculator")
check(NusyAIPlan.asksToOpen("abre o google e pesquisa eleições") && !NusyAIPlan.asksToOpen("pesquisa no google as eleições"),"only opening opens")
// NEW_HELPER
let apps=["Safari","Spotify","Safari"]
check(NusyAIPlan.appCandidates(for:"uma dica para estudar",installed:apps).isEmpty,"conversation needs no app inventory in the model prompt")
check(NusyAIPlan.appCandidates(for:"será que vai chover?",installed:apps).isEmpty,"weather needs no app inventory")
check(NusyAIPlan.appCandidates(for:"abra o navegador",installed:apps) == ["Safari","Spotify"],"explicit app requests receive unique candidates")
check(NusyAIPlan.appCandidates(for:"não abra nada",installed:apps).isEmpty,"negated requests need no inventory")
var context=NusyAIContext();let start=Date(timeIntervalSince1970:100)
context.remember("clima em Campo Grande",at:start)
context.remember("e amanhã?",at:start.addingTimeInterval(1))
context.remember("obrigado",at:start.addingTimeInterval(2))
check(context.recent(at:start.addingTimeInterval(3)).count == 3,"a conversation keeps its turns")
check(context.recent(at:start.addingTimeInterval(600)).count == 3,"a pause of minutes doesn't lose the thread")
check(context.recent(at:start.addingTimeInterval(903)).isEmpty,"context expires")
for n in 0..<12 { context.remember("t\(n)",at:start.addingTimeInterval(10+Double(n))) }
check(context.recent(at:start.addingTimeInterval(30)) == (4..<12).map{"t\($0)"},"only eight turns retained")
context.remember("depois",at:start.addingTimeInterval(2000))
check(context.recent(at:start.addingTimeInterval(2001)) == ["depois"],"an old conversation doesn't come back")
context.clear();check(context.recent(at:start).isEmpty,"explicit clear")
print("PASS: bounded typed model output, no executable routes, arithmetic guards and ephemeral context")
'''
with tempfile.TemporaryDirectory(prefix='nusy-ai-policy-') as tmp:
 p=Path(tmp)/'main.swift';p.write_text(code);exe=Path(tmp)/'tests'
 subprocess.run(['swiftc',str(root/'NusyAIPlan.swift'),str(p),'-o',str(exe)],check=True)
 subprocess.run([str(exe)],check=True)
