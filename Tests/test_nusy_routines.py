#!/usr/bin/env python3
from pathlib import Path
import subprocess, tempfile
root=Path(__file__).resolve().parents[1]
code=r'''import Foundation
var bad=0
let names=["estudo","Foco total"]
func check(_ s:String,_ w:NusyRoutineIntent?) { let g=NusyRoutineIntent.parse(s,names:names);if g != w { bad += 1;print("FAIL",s,"->",String(describing:g)) } }
check("cria a rotina estudo: abre o Notion, toca lo-fi e timer de 25 minutos",.create(name:"estudo",steps:["abre o Notion","toca lo-fi","timer de 25 minutos"]))
check("cria uma rotina chamada trabalho, abre o Slack, abre o Mail",.create(name:"trabalho",steps:["abre o Slack","abre o Mail"]))
check("cria a rotina festa: toca rock e pop e volume 60",.create(name:"festa",steps:["toca rock e pop","volume 60"]))
check("cria o modo leitura que abre o Livros e depois pausa",.create(name:"leitura",steps:["abre o Livros","pausa"]))
check("create routine study: open Notion then timer 25 min",.create(name:"study",steps:["open Notion","timer 25 min"]))
check("modo estudo",.run("estudo"));check("Modo Estudo!",.run("estudo"));check("ativa o modo foco total",.run("Foco total"))
check("inicia a rotina de estudo",.run("estudo"));check("hora de estudo",.run("estudo"));check("rotina estudo",.run("estudo"))
check("minhas rotinas",.list);check("apaga a rotina estudo",.remove("estudo"))
for s in ["modo aleatorio","modo escuro","cria uma rotina","hora de dormir","rotina","apaga a rotina x","faz uma conta","toca lo-fi","estudo","qual a melhor rotina de estudo?"] { check(s,nil) }
if bad>0 { exit(1) };print("PASS: routines")
'''
with tempfile.TemporaryDirectory(prefix='nusy-routines-') as tmp:
 p=Path(tmp)/'main.swift';p.write_text(code);exe=Path(tmp)/'t'
 subprocess.run(['swiftc',str(root/'NusyRoutineIntent.swift'),str(p),'-o',str(exe)],check=True);subprocess.run([str(exe)],check=True)
