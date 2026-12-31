#!/usr/bin/env python3
"""What was said about reminders and the calendar. A fixed moment; no calendar is read."""
from pathlib import Path
import subprocess, tempfile
root=Path(__file__).resolve().parents[1]
code=r'''import Foundation
var bad=0
func check(_ y:Bool,_ l:String) { if !y { print("FAIL",l);bad += 1 } }
var c=Calendar(identifier:.gregorian);c.timeZone=TimeZone(identifier:"America/Sao_Paulo")!
func d(_ s:String)->Date { let f=DateFormatter();f.locale=Locale(identifier:"en_US_POSIX");f.timeZone=c.timeZone;f.dateFormat="yyyy-MM-dd HH:mm";return f.date(from:s)! }
let now=d("2026-11-25 10:00") // a Wednesday
func p(_ s:String)->NusyAgendaIntent? { NusyAgendaIntent.parse(s,now:now,calendar:c) }
func remind(_ s:String,_ title:String,_ at:String?,time:Bool=true) {
 let got=p(s);check(got == .remind(title,at.map{.init(date:d($0),hasTime:time)}),"\(s) -> \(String(describing:got))") }
func event(_ s:String,_ title:String,_ at:String,time:Bool=true) { let got=p(s);check(got == .event(title,.init(date:d(at),hasTime:time)),"\(s) -> \(String(describing:got))") }
func every(_ s:String,_ title:String,_ at:String,_ r:NusyAgendaIntent.Repeat,time:Bool=true) { let got=p(s);check(got == .remind(title,.init(date:d(at),hasTime:time,repeats:r)),"\(s) -> \(String(describing:got))") }
func none(_ s:String) { let got=p(s);check(got == nil,"\(s) -> \(String(describing:got))") }
remind("me lembra de ligar pro João às 15h","Ligar pro João","2026-11-25 15:00")
remind("Me lembra de ligar pro João amanhã às 9","Ligar pro João","2026-11-26 09:00")
remind("me lembra em 20 minutos de tirar o bolo do forno","Tirar o bolo do forno","2026-11-25 10:20")
remind("me lembre de tirar o bolo daqui a meia hora","Tirar o bolo","2026-11-25 10:30")
remind("me lembra daqui a uma hora e meia de beber água","Beber água","2026-11-25 11:30")
remind("me lembra de estudar LFA às 3","Estudar LFA","2026-11-25 15:00")
remind("me lembra de estudar às 9","Estudar","2026-11-25 21:00")
remind("me lembra de estudar às 8 da noite","Estudar","2026-11-25 20:00")
remind("me lembra de estudar às 7 e meia da manhã","Estudar","2026-11-26 07:30")
remind("me lembra às 14:30 de enviar o relatório","Enviar o relatório","2026-11-25 14:30")
remind("me lembra amanhã de manhã de pagar a conta","Pagar a conta","2026-11-26 09:00")
remind("me lembra de pagar a luz na sexta","Pagar a luz","2026-11-27 00:00",time:false)
remind("me lembra de pagar a luz sexta-feira às 10h","Pagar a luz","2026-11-27 10:00")
remind("me lembra de pagar a luz na quarta que vem às 10h","Pagar a luz","2026-12-02 10:00")
remind("me lembra dia 5 de pagar o aluguel","Pagar o aluguel","2026-12-05 00:00",time:false)
remind("me lembra de viajar no dia 20 de dezembro às 6h","Viajar","2026-12-20 06:00")
remind("me lembra de viajar em 03/01","Viajar","2027-01-03 00:00",time:false)
remind("me lembra dia 5 de março de votar","Votar","2027-03-05 00:00",time:false)
remind("me lembra de comprar pão","Comprar pão",nil)
remind("cria um lembrete para comprar pão hoje à noite","Comprar pão","2026-11-25 20:00")
remind("lembrete: regar as plantas ao meio-dia","Regar as plantas","2026-11-25 12:00")
remind("me lembra que a prova é segunda","A prova é segunda",nil)
remind("me lembra de entregar o trabalho de segunda","Entregar o trabalho de segunda",nil)
remind("me lembra de ver o jogo das 15h hoje às 14h","Ver o jogo das 15h","2026-11-25 14:00")
remind("me avisa em 10 minutos","","2026-11-25 10:10")
remind("me avisa daqui a 2 horas pra sair","Sair","2026-11-25 12:00")
remind("remind me to call Ana tomorrow at 3pm","Call Ana","2026-11-26 15:00")
remind("remind me in 20 minutes to stretch","Stretch","2026-11-25 10:20")
remind("recuérdame llamar a Ana mañana a las 9","Llamar a Ana","2026-11-26 09:00")
remind("me lembra de tomar o remédio à meia-noite","Tomar o remédio","2026-11-26 00:00")
every("me lembra de tomar remédio todo dia às 8","Tomar remédio","2026-11-26 08:00",.days(1))
every("me lembra todo dia às 22h de tomar remédio","Tomar remédio","2026-11-25 22:00",.days(1))
every("me lembra toda segunda às 9 de mandar o relatório","Mandar o relatório","2026-11-30 09:00",.weeks(1))
every("me lembra todas as quartas às 15h de ligar","Ligar","2026-11-25 15:00",.weeks(1))
every("me lembra de pagar a conta todo mês dia 10","Pagar a conta","2026-12-10 00:00",.months(1),time:false)
every("me lembra de segunda a sexta às 7 da manhã de acordar cedo","Acordar cedo","2026-11-26 07:00",.workdays)
every("me lembra de regar a cada 3 dias às 18h","Regar","2026-11-25 18:00",.days(3))
remind("em 5 minutos me lembra de sair","Sair","2026-11-25 10:05")
remind("amanhã às 9 me lembra da prova","Prova","2026-11-26 09:00")
remind("me acorda às 7","Acordar","2026-11-26 07:00")
remind("me acorda amanhã às 6 e meia","Acordar","2026-11-26 06:30")
for s in ["me lembra de beber água a cada 2 horas","me lembra de hora em hora de levantar","me avisa a cada 30 minutos"] { check(p(s) == .tooOften,"\(s) -> \(String(describing:p(s)))") }
check(p("marca aula toda segunda às 19h") == .event("Aula",.init(date:d("2026-11-30 19:00"),hasTime:true,repeats:.weeks(1))),"weekly event \(String(describing:p("marca aula toda segunda às 19h")))")
check(p("coloca o dentista no calendário dia 12 às 14h") == .event("Dentista",.init(date:d("2026-12-12 14:00"),hasTime:true)),"no article")
for s in ["qual a agenda de amanhã","o que tenho amanhã de manhã","compromissos de amanhã"] { check(p(s) == .agenda(from:d("2026-11-26 00:00"),to:d("2026-11-27 00:00")),s) }
check(p("agenda do dia") == .agenda(from:d("2026-11-25 00:00"),to:d("2026-11-26 00:00")),"agenda do dia")
check(p("quais são meus compromissos da semana") == .agenda(from:now,to:d("2026-12-02 00:00")),"week's")
event("marca dentista sexta às 10h","Dentista","2026-11-27 10:00")
event("agenda reunião com a Bia amanhã às 15h30","Reunião com a Bia","2026-11-26 15:30")
event("põe reunião na agenda amanhã às 15h","Reunião","2026-11-26 15:00")
event("coloca na minha agenda prova de LFA dia 10 às 19h","Prova de LFA","2026-12-10 19:00")
event("marca um compromisso de aniversário dia 12","Aniversário","2026-12-12 00:00",time:false)
func span(_ s:String,_ title:String,_ from:String,_ to:String) { let got=p(s);check(got == .event(title,.init(date:d(from),hasTime:true,ends:d(to))),"\(s) -> \(String(describing:got))") }
span("marca reunião amanhã das 15h às 16h","Reunião","2026-11-26 15:00","2026-11-26 16:00")
span("marca reunião amanhã das 15 às 16h30","Reunião","2026-11-26 15:00","2026-11-26 16:30")
span("marca dentista sexta das 10h até 11h","Dentista","2026-11-27 10:00","2026-11-27 11:00")
span("marca aula sexta das 9 às 11 da noite","Aula","2026-11-27 21:00","2026-11-27 23:00")
span("marca aula sexta das 11h às 2 da tarde","Aula","2026-11-27 11:00","2026-11-27 14:00")
span("marca plantão sexta das 22h às 6h","Plantão","2026-11-27 22:00","2026-11-28 06:00")
span("marca almoço com a Ana amanhã ao meio-dia por 2 horas","Almoço com a Ana","2026-11-26 12:00","2026-11-26 14:00")
span("marca call amanhã às 10h por 45 minutos","Call","2026-11-26 10:00","2026-11-26 10:45")
span("schedule lunch tomorrow from 1 to 2pm","Lunch","2026-11-26 13:00","2026-11-26 14:00")
span("marca reunião de 30 minutos amanhã às 10h","Reunião","2026-11-26 10:00","2026-11-26 10:30")
for s in ["marca viagem de 10 a 15 de janeiro"] { none(s) }
for s in ["marca remédio de 2 em 2 horas","marca água a cada 2 horas","me lembra de 2 em 2 horas de beber água","me lembra de beber água de duas em duas horas"] { check(p(s) == .tooOften,s) }
event("marca revisão dos capítulos de 3 a 5 amanhã às 10h","Revisão dos capítulos de 3 a 5","2026-11-26 10:00")
remind("alarme 7:30","Alarme","2026-11-26 07:30")
remind("alarme 15h","Alarme","2026-11-25 15:00")
remind("coloca um alarme para as 7","Alarme","2026-11-26 07:00")
remind("set an alarm for 7am","Alarm","2026-11-26 07:00")
for s in ["alarme 10 min","alarme","alarme de 1 hora","alarme de incêndio"] { none(s) }
event("marca reunião hoje às 18h com o time","Reunião com o time","2026-11-25 18:00")
event("marca reunião sexta com a Ana às 10h","Reunião com a Ana","2026-11-27 10:00")
for s in ["qual a próxima reunião?","quando é minha próxima reunião"] { check(p(s) == .next,s) }
check(p("o que tenho no dia 5?") == .agenda(from:d("2026-12-05 00:00"),to:d("2026-12-06 00:00")),"day of the month")
for s in ["minha agenda da semana que vem","o que tenho na próxima semana"] { check(p(s) == .agenda(from:d("2026-11-30 00:00"),to:d("2026-12-07 00:00")),s) }
check(p("o que tenho hoje") == .agenda(from:d("2026-11-25 00:00"),to:d("2026-11-26 00:00")),"today")
check(p("o que eu tenho marcado pra amanhã?") == .agenda(from:d("2026-11-26 00:00"),to:d("2026-11-27 00:00")),"tomorrow")
check(p("minha agenda") == .agenda(from:d("2026-11-25 00:00"),to:d("2026-11-26 00:00")),"agenda")
check(p("minha agenda de sexta") == .agenda(from:d("2026-11-27 00:00"),to:d("2026-11-28 00:00")),"friday")
check(p("tenho algum compromisso essa semana?") == .agenda(from:now,to:d("2026-12-02 00:00")),"week")
check(p("tenho reunião amanhã?") == .agenda(from:d("2026-11-26 00:00"),to:d("2026-11-27 00:00")),"meeting")
check(p("qual meu próximo compromisso") == .next,"next")
check(p("meus lembretes") == .reminders && p("quais são os meus lembretes") == .reminders && p("my reminders") == .reminders,"list")
for s in ["você lembra do que eu falei?","lembra de ontem","marca isso como lido","o que tenho que saber sobre redes?","o que é agenda 2030","abre o calendário","me avisa quando terminar","agenda 2030 da ONU","vai chover amanhã?","timer 10 min","abre spotify","o que eu tenho","toca a agenda do samba","me chama de Ana","me lembra de ontem","me lembra o que é LFA","me avisa se chover amanhã","me lembra","lembrete","cria um lembrete","me lembra às 25h de algo","me lembra dia 31 de fevereiro de algo","me avisa","compromissos que importam na vida"] { none(s) }
if case .confirmRemind(let t, nil)? = p("lembra de comprar pão") { check(t == "Comprar pão", "confirm title") } else { check(false, "lembra de comprar pão asks first") }
if case .confirmRemind(let t, let w?)? = p("não me deixa esquecer de ligar pro João amanhã às 15h") { check(t == "Ligar pro João" && w.hasTime, "confirm with time") } else { check(false, "não me deixa esquecer") }
if case .confirmRemind? = p("remember to call mom") {} else { check(false, "remember to") }
for s in ["lembra de ontem", "lembra de quando a gente foi?", "lembra de comprar pão?", "você lembra de comprar pão", "lembra do João"] { check(p(s) == nil, "question stays a question: "+s) }
func f(_ s:String)->NusyAgendaIntent? { NusyAgendaIntent.follow(s,now:now,calendar:c) }
check(f("e amanhã?") == .agenda(from:d("2026-11-26 00:00"),to:d("2026-11-27 00:00")),"follow tomorrow")
check(f("e na sexta?") == .agenda(from:d("2026-11-27 00:00"),to:d("2026-11-28 00:00")),"follow friday")
check(f("and tomorrow?") == .agenda(from:d("2026-11-26 00:00"),to:d("2026-11-27 00:00")),"follow english")
for s in ["e amanhã vai chover?","e abre o spotify","amanhã","e em Curitiba?"] { check(f(s) == nil,"not a follow-up: "+s) }
for s in ["entra na reunião","Entrar na minha próxima call","join my next meeting","join the call","entra a la reunión"] { check(p(s) == .join,"join: "+s) }
for s in ["entra no spotify","marca reunião amanhã às 10","reunião","qual a próxima reunião?"] { check(p(s) != .join,"not join: "+s) }
check(p("marca comprar pão como feito") == .complete("comprar pão"),"complete pt")
check(p("Marque o lembrete de Ligar pro João como concluído") == .complete("Ligar pro João"),"complete pt with lembrete de")
check(p("conclui o lembrete pagar a luz") == .complete("pagar a luz"),"conclui o lembrete")
check(p("mark call Ana as done") == .complete("call Ana"),"complete en")
check(p("check off buy milk") == .complete("buy milk"),"check off")
check(p("marca reunião amanhã às 10") != .complete("reunião amanhã às 10"),"marca event stays an event")
let titles=["Comprar pão","Comprar pão de queijo","Ligar pro João","Pagar a luz"]
check(NusyAgendaIntent.pick("comprar pão",among:titles) == [0],"exact name wins")
check(NusyAgendaIntent.pick("joão",among:titles) == [2],"part of the name")
check(NusyAgendaIntent.pick("comprar",among:titles) == [0,1],"two candidates")
check(NusyAgendaIntent.pick("a luz",among:titles) == [3],"article dropped")
check(NusyAgendaIntent.pick("x",among:titles) == [],"too short")
typealias W=NusyAgendaIntent.Which
typealias M=NusyAgendaIntent.Move
let thu=d("2026-11-26 00:00"),fri=d("2026-11-27 00:00")
func cancels(_ s:String,_ w:W) { let got=p(s);check(got == .cancelEvent(w),"\(s) -> \(String(describing:got))") }
func moves(_ s:String,_ w:W,_ m:M?) { let got=p(s);check(got == .moveEvent(w,m),"\(s) -> \(String(describing:got))") }
cancels("cancela a reunião de amanhã",W(name:"reunião",day:thu))
cancels("Cancela a reunião com a Ana",W(name:"reunião com a Ana"))
cancels("cancela a reunião das 15h",W(name:"reunião",minutes:900))
cancels("cancela a reunião com a Ana de sexta às 10h",W(name:"reunião com a Ana",day:fri,minutes:600))
cancels("desmarca o dentista",W(name:"dentista"))
cancels("desmarca o futebol de sexta",W(name:"futebol",day:fri))
cancels("cancela a reunião de amanhã de manhã",W(name:"reunião",day:thu))
cancels("apaga o evento Aniversário da agenda",W(name:"evento Aniversário"))
cancels("cancel my meeting tomorrow",W(name:"meeting",day:thu))
cancels("cancela la reunión de mañana",W(name:"reunión",day:thu))
moves("adia a reunião para as 16h",W(name:"reunião"),M(minutes:960))
moves("adia a reunião de amanhã para sexta às 10h",W(name:"reunião",day:thu),M(day:fri,minutes:600))
moves("remarca o dentista pra sexta",W(name:"dentista"),M(day:fri))
moves("adia a reunião em 30 minutos",W(name:"reunião"),M(shift:30))
moves("adia em uma hora a reunião",W(name:"reunião"),M(shift:60))
moves("antecipa a reunião em meia hora",W(name:"reunião"),M(shift:-30))
moves("muda a aula das 14h para as 15h30",W(name:"aula",minutes:840),M(minutes:930))
moves("adia a reunião para a semana que vem",W(name:"reunião"),M(shift:10080))
moves("adia a reunião para as 4",W(name:"reunião"),M(minutes:240,bare:true))
moves("move my meeting to friday at 10am",W(name:"meeting"),M(day:fri,minutes:600))
moves("adia a reunião",W(name:"reunião"),nil)
for s in ["cancela o timer","cancela","cancela a música","cancela a rotina estudo","cancela o lembrete comprar pão amanhã","apaga o arquivo reunião.pdf","apaga a pasta aula","apaga reunião.pdf","muda a música para rock","passa para a próxima","passa a reunião para o João","move o arquivo aula.pdf para downloads","muda o idioma para inglês","cancela a assinatura","reunião cancelada","por que cancelaram a reunião?","adia o alarme em 10 minutos"] {
 let got=p(s);var hit=false;if case .cancelEvent? = got { hit=true };if case .moveEvent? = got { hit=true };check(!hit,"no change: \(s) -> \(String(describing:got))") }
func goes(_ m:M,_ from:String,_ to:String) { let got=m.applied(to:d(from),now:now,calendar:c);check(got == d(to),"\(m) from \(from) -> \(String(describing:got))") }
goes(M(minutes:960),"2026-11-26 15:00","2026-11-26 16:00")
goes(M(day:fri),"2026-11-26 15:00","2026-11-27 15:00")
goes(M(minutes:240,bare:true),"2026-11-26 15:00","2026-11-26 16:00")
goes(M(minutes:540,bare:true),"2026-11-26 10:00","2026-11-26 09:00")
goes(M(minutes:480,bare:true),"2026-11-26 19:00","2026-11-26 20:00")
goes(M(shift:-30),"2026-11-26 15:00","2026-11-26 14:30")
goes(M(shift:10080),"2026-11-26 15:00","2026-12-03 15:00")
check(M(minutes:540).applied(to:d("2026-11-25 15:00"),now:now,calendar:c) == nil,"a moment already gone")
check(W(name:"x",day:thu,minutes:900).fits(d("2026-11-26 15:00"),calendar:c) && !W(name:"x",day:thu).fits(d("2026-11-27 15:00"),calendar:c),"day and hour")
check(W(name:"x",minutes:180,bare:true).fits(d("2026-11-26 15:00"),calendar:c),"às 3 is 15h too")
let on=["Sync semanal","Reunião com a Ana","Reunião","Dentista","Aula de inglês","Reunião com a Mariana"]
func choose(_ s:String)->[Int] { NusyAgendaIntent.choose(s,among:on) }
check(choose("reunião") == [1,2,5],"every one called that \(choose("reunião"))")
check(choose("reunião com a Ana") == [1],"Ana isn't Mariana \(choose("reunião com a Ana"))")
check(choose("call com a Ana") == [1],"another word for a meeting \(choose("call com a Ana"))")
check(choose("evento Dentista") == [3],"evento Dentista")
check(choose("compromisso") == [0,1,2,3,4,5],"any of them")
check(choose("reunião com o Pedro") == [],"nobody called Pedro \(choose("reunião com o Pedro"))")
// English puts when first, and what it is last; Spanish moves with an "a".
func parse(_ s:String)->NusyAgendaIntent? { NusyAgendaIntent.parse(s,now:now,calendar:c) }
func same(_ a:String,_ b:String) { let x=parse(a),y=parse(b);check(x != nil && x == y,"\(a) -> \(String(describing:x)) / \(String(describing:y))") }
same("cancel tomorrow's meeting","cancel the meeting tomorrow")
same("cancel tomorrow’s meeting","cancel the meeting tomorrow")
same("cancel my 3 pm meeting","cancel the meeting at 3 pm")
same("move tomorrow's meeting to 4 pm","move the meeting tomorrow to 4 pm")
same("move the dentist to friday at 9 am","reschedule the dentist to friday at 9 am")
same("push the meeting back 30 minutes","postpone the meeting by 30 minutes")
same("postpone the meeting an hour","postpone the meeting by an hour")
same("delay the meeting by an hour","postpone the meeting by an hour")
same("adia a reunião 30 minutos","adia a reunião em 30 minutos")
same("adia a reunião para 16h","adia a reunião para as 16h")
check({ if case .moveEvent(_, let m?)? = parse("push the meeting to 16h") { return m.shift == nil }; return false }(),"to 16h is an hour, not 16 hours")
check({ if case .moveEvent(_, let m?)? = parse("adia a reunião de 30 minutos") { return m.shift == nil }; return true }(),"a 30 minute meeting isn't moved by 30 minutes")
same("mueve la reunión a las 16","move a reunión para as 16")
same("mueve el dentista al viernes","mueve el dentista hasta viernes")
check({ if case .cancelEvent(let w)? = parse("cancel my dentist appointment") { return w.name == "dentist appointment" }; return false }(),"dentist appointment")
for s in ["cancel my subscription","cancel the download","move the file to documents","push to main","push the branch to origin","delay","move o arquivo para documentos","mueve el archivo a la carpeta","cambia al español"] { check(parse(s) == nil,"\(s) -> \(String(describing:parse(s)))") }
if bad > 0 { exit(1) }
print("PASS: reminders, events and calendar questions")
'''
with tempfile.TemporaryDirectory(prefix='nusy-agenda-') as tmp:
 p=Path(tmp)/'main.swift';p.write_text(code);exe=Path(tmp)/'tests'
 subprocess.run(['swiftc',str(root/'NusyAgendaIntent.swift'),str(p),'-o',str(exe)],check=True)
 subprocess.run([str(exe)],check=True)
