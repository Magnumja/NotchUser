#!/usr/bin/env python3
"""File and terminal requests: what they mean, and what is never offered. Pure logic, no disk."""
from pathlib import Path
import subprocess, tempfile
root=Path(__file__).resolve().parents[1]
code=r'''import Foundation
var bad=0
func eq(_ t:String,_ want:NusyFileIntent?) { let got=NusyFileIntent.parse(t); if got != want { bad += 1;print("FAIL",t,"->",String(describing:got)) } }
func bring(_ q:String,_ p:String?=nil)->NusyFileIntent { .bring(query:q,place:p.map{.init(name:$0)}) }
eq("me traz o arquivo contrato",bring("contrato"))
eq("Me traz o arquivo relatório final que está em Downloads",bring("relatorio final","downloads"))
eq("traz o arquivo orçamento que tá na pasta Clientes",bring("orcamento","clientes"))
eq("pega o documento proposta na pasta de projetos",bring("proposta documento","projetos"))
for q in ["me traga o pdf de LFA","me traz o pdf de lfa","traga o pdf LFA","Nusy, me traga o PDF de LFA","me traga o pdf de LFA por favor","quero o pdf de LFA","me manda o pdf da LFA","cadê o pdf de LFA","cadê meu pdf de LFA?","me traga o arquivo de LFA em pdf","pdf de LFA","me dá o pdf de LFA","preciso do pdf de LFA","onde está o pdf de LFA","você pode me trazer o pdf de LFA","passa o pdf sobre LFA pra mim","acha o pdf chamado LFA","bring me the pdf of LFA","procura aquele pdf de LFA","traz o pdf da minha LFA aqui"] { eq(q,bring("lfa pdf")) }
eq("me traga o pdf de LFA que está em downloads",bring("lfa pdf","downloads"))
eq("preciso da planilha de gastos",bring("gastos planilha"))
eq("me traz os slides da apresentação final",bring("apresentacao final slides"))
eq("abre o pdf de LFA",.openFile(query:"lfa pdf",place:nil))
eq("abre a planilha de gastos em documentos",.openFile(query:"gastos planilha",place:.init(name:"documentos")))
eq("traz o outro",.others);eq("me traz os outros",.others)
for q in ["quero um café","quero um vídeo de gatos","me mostra fotos de gatos","abre o Photo Booth","abre o word","abre o excel","preciso dormir","me dá uma dica","cadê o Wally","tem previsão de chuva","quero o resultado das eleições","me traga os resultados das eleições 2026","passa a música","mostra o tempo","de onde vem o pdf"] { eq(q,nil) }
eq("busca o arquivo nota fiscal nos documentos",bring("nota fiscal","documentos"))
eq("encontra o pdf do boleto",bring("boleto pdf"))
eq("me traz relatório ponto pdf",bring("relatorio.pdf"))
eq("coloca o contrato na prateleira",bring("contrato"))
eq("acha a foto da praia na área de trabalho",bring("praia foto","area de trabalho"))
eq("bring me the file budget from documents",bring("budget","documents"))
eq("abre a pasta Downloads",.openFolder("downloads"))
eq("abrir a pasta do cliente novo",.openFolder("cliente novo"))
eq("o que está rodando no terminal",.terminal)
eq("como está o terminal?",.terminal)
eq("o que meus agentes estão fazendo",.terminal)
for t in ["busca gatos no youtube","procura receita de bolo","abre o Safari","abre a calculadora","não traz o arquivo contrato","pesquisa arquivo no google","toca música","que horas são","busca the weeknd no spotify","me traz um café"] { eq(t,nil) }
let home="/Users/x"
func allowed(_ p:String,_ yes:Bool) { if NusyFileIntent.allowed(home+p,home:home) != yes { bad += 1;print("FAIL allowed",p) } }
allowed("/Documents/Contrato.pdf",true);allowed("/Downloads/a.txt",true)
for p in ["/Library/x.txt","/.ssh/id_rsa","/code/node_modules/a.js","/Apps/Foo.app/Contents/a","/Documents/chave.pem","/Documents/.env","/proj/prod.env","/id_ed25519"] { allowed(p,false) }
if NusyFileIntent.allowed("/etc/passwd",home:home) { bad += 1;print("FAIL outside home") }
// What's asked of Spotlight can't be broken out of.
for evil in ["a\" || kMDItemFSName == \"*","x*\\\" && 1","'; echo oi","$(whoami)","lfa\") || (\"a"] {
 let m=NusyFileMatch(evil)
 for q in [m.exact,m.loose,m.inside,m.folders,m.kind].compactMap({$0}) {
  let parts=q.components(separatedBy:"\""),values=parts.enumerated().filter { $0.offset % 2 == 1 }.map(\.element)
  if parts.count % 2 == 0 || values.contains(where:{ $0 != "public.folder" && $0.contains { !$0.isLetter && !$0.isNumber && !"*.".contains($0) } }) { bad += 1;print("FAIL injection",evil,q) } } }
if NusyFileMatch("\"***\"").exact != nil { bad += 1;print("FAIL empty query") }
// Which of these files is meant, best first.
func pick(_ q:String,_ files:[String],_ want:[String]) { let m=NusyFileMatch(q);let got=files.map{($0,m.score($0))}.filter{$0.1>0}.sorted{$0.1>$1.1}.map(\.0);if Array(got.prefix(want.count)) != want || (want.isEmpty && !got.isEmpty) { bad += 1;print("FAIL pick",q,files.map{"\($0)=\(m.score($0))"}) } }
let uni=["AbrilFatface.js","p1_lfa_26a.pdf","LFA_CC.pdf","toolFamilies.ts","alfabeto.pdf","LFA_CC.docx","calculo.pdf"]
pick("lfa pdf",uni,["LFA_CC.pdf","p1_lfa_26a.pdf"])
pick("lfa",uni,["LFA_CC.pdf"])
pick("l f a pdf",uni,["LFA_CC.pdf","p1_lfa_26a.pdf"])
pick("lfa cc pdf",uni,["LFA_CC.pdf"])
pick("p1 de lfa pdf",uni,["p1_lfa_26a.pdf"])
pick("lfa docx",uni,["LFA_CC.docx"])
pick("linguagens formais e automatos pdf",uni,["LFA_CC.pdf"])
pick("lfa pdf",["Linguagens Formais e Autômatos.pdf","outro.pdf"],["Linguagens Formais e Autômatos.pdf"])
pick("relatorio final",["RelatorioFinal_v2.docx","relatorio.docx","final.docx"],["RelatorioFinal_v2.docx"])
pick("contarto pdf",["contrato-2025.pdf","conta.pdf"],["contrato-2025.pdf"])
pick("orcamento",["Orçamento Cliente.xlsx"],["Orçamento Cliente.xlsx"])
pick("boletos pdf",["boleto_nov.pdf"],["boleto_nov.pdf"])
pick("prova 1 calculo",["Calculo_P1.pdf","prova_01_calculo.pdf","prova_2_calculo.pdf"],["prova_01_calculo.pdf"])
pick("gastos planilha",["gastos.pdf","gastos.xlsx"],["gastos.xlsx"])
pick("planilha",["planilha.xlsx"],["planilha.xlsx"])
pick("relatorio.pdf",["relatorio.pdf","relatorio.docx"],["relatorio.pdf"])
pick("curriculo pdf",["meu_currículo_2026.pdf"],["meu_currículo_2026.pdf"])
pick("NusySimpleWake.swift",["NusySimpleWake.swift","two_nodes.ns.rcgu.o","SimpleWake.md"],["NusySimpleWake.swift"])
pick("gato pdf",["cachorro.pdf"],[])
pick("ata pdf",["batata.pdf","data.pdf"],[])
if NusyFileMatch("lfa pdf").score("prova1.pdf",folder:"LFA") <= 0 || NusyFileMatch("lfa pdf").score("prova1.pdf",folder:"LFA") >= NusyFileMatch("lfa pdf").score("LFA_CC.pdf") { bad += 1;print("FAIL folder") }
if NusyFileMatch.opens.contains("command") || NusyFileMatch.opens.contains("app") || NusyFileMatch.opens.contains("sh") || NusyFileMatch.opens.contains("html") { bad += 1;print("FAIL opens") }
if bad>0 { exit(1) };print("PASS: file requests, safe paths and query")
'''
with tempfile.TemporaryDirectory(prefix='nusy-files-') as tmp:
 p=Path(tmp)/'main.swift';p.write_text(code);exe=Path(tmp)/'t'
 subprocess.run(['swiftc',str(root/'NusyFileIntent.swift'),str(root/'NusyFileMatch.swift'), str(root/'NusyTidy.swift'), str(root/'NusyOrganizer.swift'),str(p),'-o',str(exe)],check=True);subprocess.run([str(exe)],check=True)
