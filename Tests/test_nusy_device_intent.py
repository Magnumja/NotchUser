#!/usr/bin/env python3
"""Timers and the volume, the way they are really asked for; and how a length of time is said back."""
from pathlib import Path
import subprocess, tempfile
root=Path(__file__).resolve().parents[1]
main=(root/'main.swift').read_text()
def cut(start,end):
    a=main.index(start); return main[a:main.index(end,a)]
parse=cut('    static func parse(_ text: String) -> TimeInterval? {','    /// "Other…" in the menu')
duration=cut('    static func duration(_ text: String) -> TimeInterval? {','    /// The words that ask for something')
code=r'''import Foundation
enum FocoTimer {
'''+parse+r'''}
enum Reader {
 static func fold(_ s: String) -> String { s.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil).trimmingCharacters(in: .whitespaces) }
'''+duration+r'''}
var bad=0
func check(_ y:Bool,_ l:String) { if !y { print("FAIL",l);bad += 1 } }
func read(_ s:String)->NusyDeviceIntent? { NusyDeviceIntent.parse(Reader.fold(s)) }
func timer(_ s:String,_ secs:TimeInterval) { var got:TimeInterval?; if case .start(let a)? = read(s) { got = Reader.duration(a) }; check(got == secs,"\(s) -> \(String(describing:got))") }
timer("timer de 5 minutos",300);timer("Timer de 1 hora e meia",5400);timer("coloca um timer de 10 minutos",600);timer("timer pra 20 min",1200)
timer("timer de cinco minutos",300);timer("timer de meia hora",1800);timer("timer de uma hora",3600);timer("cronômetro de 1h30",5400);timer("timer de 2 minutos e meio",150)
timer("set a timer for 5 minutes",300);timer("timer for an hour",3600);timer("timer for an hour and a half",5400);timer("5 minute timer",300);timer("pon un temporizador de 10 minutos",600);timer("timer 90 segundos",90);timer("timer 25",1500);timer("timer 1:30",90)
for s in ["cancela o timer","para o timer","cancel the timer","desliga o cronômetro"] { check(read(s) == .cancel,s) }
for s in ["quanto falta pro timer","quanto tempo falta no timer","quanto falta pro timer acabar"] { check(read(s) == .left,s) }
for (s,n) in [("abaixa o volume para 30",30),("bota o volume em 30",30),("aumenta o volume pra 80%",80),("volume máximo",100),("volume no mínimo",0),("volume 50%",50),("set the volume to 40",40),("turn the volume up to 50",50),("turn the volume down to 10%",10)] { check(read(s) == .volume(n),s) }
for s in ["volume 300","timer","cancela","para","alarme para 7h","o que é um timer","timer de cozinha","aumenta o volume","quanto falta pro natal","toca timer","volume 2 do livro"] { check(read(s) == nil,"\(s) -> \(String(describing:read(s)))") }
var c=Calendar(identifier:.gregorian);c.timeZone=TimeZone(identifier:"UTC")!
let ten=Date(timeIntervalSince1970:10*3600)
func awake(_ s:String,_ secs:TimeInterval?) { let got=NusyDeviceIntent.awake(Reader.fold(s),now:ten,calendar:c,length:Reader.duration);check(got == secs,"awake \(s) -> \(String(describing:got))") }
awake("for an hour",3600);awake("for half an hour",1800);awake("until 6 pm",8*3600);awake("until 12 am",14*3600);awake("until 13 pm",nil);awake("por una hora",3600);awake("por uma hora",3600);awake("por 2 horas",7200);awake("for 30 minutes",1800);awake("até as 18h",8*3600);awake("até 9:30",23.5*3600);awake("meia hora",1800);awake("da manhã",nil);awake("com leite",nil)
check(FocoTimer.spoken(90) == "1 min 30 s","90 s");check(FocoTimer.spoken(300) == "5 min","5 min");check(FocoTimer.spoken(5400) == "1 h 30 min","1 h 30");check(FocoTimer.spoken(45) == "45 s","45 s")
print(bad == 0 ? "OK device intent" : "FAILED \(bad)");exit(bad == 0 ? 0 : 1)
'''
with tempfile.TemporaryDirectory() as t:
    f=Path(t)/'main.swift'; f.write_text(code); exe=Path(t)/'x'
    subprocess.run(['swiftc',str(f),str(root/'NusyDeviceIntent.swift'),'-o',str(exe)],check=True)
    raise SystemExit(subprocess.run([str(exe)]).returncode)
