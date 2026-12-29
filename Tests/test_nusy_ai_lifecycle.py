#!/usr/bin/env python3
"""Exercise production AI orchestration with fake inference and tools, never real side effects."""
from pathlib import Path
import subprocess,tempfile
root=Path(__file__).resolve().parents[1]
code=r'''import Foundation
import AppKit
import Combine
enum NusyExpression { case thinking, answering, confused }
final class Settings { static let shared=Settings();var nusyEnabled=true;var resolved="pt" }
func L(_ key:String,_ args:CVarArg...)->String { key }
final class NotchState { struct Toast { var icon:String;var title:String;var detail:String?;var ok:Bool } }
struct NotchCommand {
 var title:String;var icon:String;var answers:Bool;var completionIsDeferred:Bool;var run:()->NotchState.Toast?
 init(title:String,icon:String,answers:Bool=false,completionIsDeferred:Bool=false,run:@escaping()->NotchState.Toast?) {
  self.title=title;self.icon=icon;self.answers=answers;self.completionIsDeferred=completionIsDeferred;self.run=run
 }
}
final class NusyBubble { static func reading(_ text: String) -> TimeInterval { 3 };
 static let shared=NusyBubble();var isPresented=false;var presentationToken=UUID();var displayedText="";var isProcessing=false
 func dismiss() { isPresented=false;isProcessing=false;presentationToken=UUID() }
 func show(_ text:String,expression:NusyExpression?=nil) { isPresented=true;presentationToken=UUID();displayedText=text;isProcessing=expression == .thinking }
 func progress(_ t:String,ticket:UUID) {}
 func done(_ text:String,linger:Double=4,expression:NusyExpression = .answering,sources:[NusySource]=[]) { show(text);isProcessing=false }
}
enum CommandReader {
 struct App { var name:String;var shown:String;var url:URL }
 static var apps:[App]=[];static var aliases:[String:String]=[:];static var healthCalls=0
 static func fold(_ s:String)->String { s.lowercased() }
 static func understand(_ s:String)->NotchCommand? {
  guard s == "como está meu Mac" else { return nil }
  return NotchCommand(title:"health",icon:"stethoscope",answers:true) { healthCalls += 1;return .init(icon:"ok",title:"measured health",detail:nil,ok:true) }
 }
}
enum NusyEverydayActions {
 static var calls=0;static var city:String?;static var day:NusyEverydayIntent.Weather.Day?
 static func command(for intent:NusyEverydayIntent)->NotchCommand {
  NotchCommand(title:"weather",icon:"cloud",answers:true) { calls += 1;if case .weather(let query)=intent { city=query.city;day=query.day };return .init(icon:"ok",title:"measured weather",detail:nil,ok:true) }
 }
}
enum NusyCommandIntent { case calculate(String),webSearch(String),youtubeSearch(String),spotifySearch(String),spotifyPlay,music(Music); struct Music { enum Kind { case any }; var query:String; var kind:Kind } }
enum NusyCommandActions {
 static var calls=0
 static var lastCalculation=""
 static func command(for intent:NusyCommandIntent)->NotchCommand { NotchCommand(title:"tool",icon:"tool",answers:true) { calls += 1;if case .calculate(let expression)=intent { lastCalculation=expression };return .init(icon:"ok",title:"tool result",detail:nil,ok:true) } }
}
struct NusyAppleAI:NusyAIBackend {
 enum Problem:Error { case invalidOutput,unavailable }
 func availability(language:String)->NusyAIAvailability { .off }
 func generate(_ input:String,language:String,context:[String],apps:[String],preference:String) async throws->NusyAIPlan { throw Problem.invalidOutput }
}
final class Fake:NusyAIBackend {
 var available=NusyAIAvailability.available;var plan=NusyAIPlan(route:.reply,value:"Posso ajudar.")
 var active=0;var maximumActive=0;let flightLock=NSLock()
 var calls=0;var delay=0.02;var inputs:[String]=[];var seenContext:[String]=[]; var seenNote=""
 func availability(language:String)->NusyAIAvailability { available }
 func generate(_ input:String,language:String,context:[String],apps:[String],preference:String) async throws->NusyAIPlan {
  flightLock.withLock { active += 1;maximumActive=max(maximumActive,active);calls += 1;inputs.append(input);seenContext=context;seenNote=preference }
  let value=plan;let wait=delay
  // Deliberately ignores cancellation to exercise the presentation/generation guard.
  await withCheckedContinuation { continuation in DispatchQueue.main.asyncAfter(deadline:.now()+wait) { continuation.resume() } }
  flightLock.withLock { active -= 1 }
  return value
 }
}
func check(_ yes:Bool,_ label:String) { if !yes { fatalError(label) } }
func tick(_ time:Double=0.09) { RunLoop.main.run(until:Date().addingTimeInterval(time)) }
let suite="NusyAI-test-"+UUID().uuidString
let defaults=UserDefaults(suiteName:suite)!
defer { defaults.removePersistentDomain(forName:suite) }
let fake=Fake();let ai=NusyAI(backend:fake,defaults:defaults,responseLimit:0.3)
func begin(_ input:String) {
 let command=ai.fallbackCommand(for:input)!
 let toast=command.run()!
 NusyBubble.shared.show(toast.title,expression:.thinking)
}
check(ai.fallbackCommand(for:"") == nil,"empty input does not infer")
check(ai.fallbackCommand(for:String(repeating:"a",count:1201)) == nil,"bounded input")
check(fake.calls == 0,"preview never starts inference")
begin("Me dê uma dica");tick()
check(fake.calls == 1 && NusyBubble.shared.displayedText == "Posso ajudar." && !ai.busy,"short generated conversation")
begin("Pode explicar melhor?");tick()
check(fake.seenContext.contains(where:{$0.contains("Me dê uma dica")}),"short-lived conversation context")
ai.forgetConversation();begin("Outro assunto");tick()
check(fake.seenContext.isEmpty,"clear context")
ai.saveNote("não solicitado")
check(ai.savedNote.isEmpty,"saving a new note requires opt-in")
ai.useSavedNote=true;ai.saveNote("Respostas curtas")
begin("Alguma dica?");tick()
check(fake.seenNote == "Respostas curtas","explicit preference reaches the backend")
let restored=NusyAI(backend:fake,defaults:defaults)
check(restored.savedNote == "Respostas curtas" && restored.useSavedNote,"preference survives relaunch")
ai.useSavedNote=false;begin("Outra dica?");tick()
check(fake.seenNote.isEmpty && fake.seenContext.isEmpty,"disabled preference clears derived turns and is excluded")
ai.saveNote("")
check(defaults.string(forKey:"nusySavedNote") == nil,"deletion removes persistent value")
fake.plan = .init(route:.weatherTomorrow,value:"São Paulo")
begin("Preciso de guarda-chuva amanhã?");tick()
check(NusyEverydayActions.calls == 1 && NusyEverydayActions.city == nil && NusyEverydayActions.day == .tomorrow,"weather uses actual tool and saved city, never guessed city")
ai.rememberDirect("qual o clima de hoje em Campo Grande, MS, BR?")
fake.plan = .init(route:.weatherTomorrow,value:"Campo Grande")
begin("e amanhã?");tick()
check(NusyEverydayActions.city == "Campo Grande, MS, BR","follow-up preserves explicit state and country qualifiers")
fake.plan = .init(route:.health,value:"100% perfeito")
begin("Está tudo normal no computador?");tick()
check(CommandReader.healthCalls == 1 && NusyBubble.shared.displayedText == "measured health","health is measured, not generated")
fake.plan = .init(route:.calculate,value:"999")
begin("Quanto fica doze vezes oito?");tick()
check(NusyCommandActions.lastCalculation == "doze vezes oito","calculator receives original operands, never generated numbers")
let beforeUnclearMath=NusyCommandActions.calls
begin("Quanto fica uma dúzia vezes oito?");tick()
check(NusyCommandActions.calls == beforeUnclearMath && NusyBubble.shared.displayedText == "aiMathClarify","unsupported math is clarified instead of trusting model operands")
fake.plan = .init(route:.openApp,value:"Safari; touch /tmp/no")
begin("abra meu navegador");tick()
check(NusyBubble.shared.displayedText == "aiTryAgain","invalid generated action rejected")
fake.plan = .init(route:.openApp,value:"Safari")
begin("Não abra o Safari");tick()
check(NusyBubble.shared.displayedText == "aiTryAgain","negation rejected")
fake.plan = .init(route:.webSearch,value:"café");fake.delay=0.08
let before=NusyCommandActions.calls
begin("pesquise café");tick(0.01)
NusyBubble.shared.show("resposta nova")
tick(0.12)
check(NusyCommandActions.calls == before && NusyBubble.shared.displayedText == "resposta nova","replaced response cannot execute an action")
begin("pesquise café");tick(0.01);ai.enabled=false;tick(0.12)
check(NusyCommandActions.calls == before && !ai.busy && !NusyBubble.shared.isPresented,"disable cancels inference, tools and the thinking bubble")
check(ai.fallbackCommand(for:"algo") == nil,"disabled model has no fallback")
ai.enabled=true;fake.available = .incompatible
check(ai.fallbackCommand(for:"algo") == nil,"unsupported Mac keeps direct path")
fake.available = .available;fake.delay=0.08
begin("pesquise café");tick(0.01);fake.available = .notEnabled;tick(0.12)
check(NusyBubble.shared.displayedText == "aiUnavailable" && !ai.busy && NusyCommandActions.calls == before,"system availability loss ends thinking without executing a tool")
fake.available = .available;fake.delay=0.10;fake.plan = .init(route:.reply,value:"Último pedido.")
fake.maximumActive=0
let inputStart=fake.inputs.count
begin("primeiro pedido de teste");tick(0.01)
begin("segundo pedido de teste");tick(0.01)
begin("terceiro pedido de teste");tick(0.25)
check(fake.maximumActive == 1,"rapid requests must not overlap model inference")
check(!fake.inputs.dropFirst(inputStart).contains("segundo pedido de teste"),"superseded queued request must never reach inference")
fake.plan = .init(route:.webSearch,value:"café")
fake.available = .available;fake.delay=0.10
let timed=NusyAI(backend:fake,defaults:defaults,responseLimit:0.015)
let toast=timed.fallbackCommand(for:"pesquise café")!.run()!
NusyBubble.shared.show(toast.title,expression:.thinking)
tick(0.18)
check(NusyBubble.shared.displayedText == "aiTimeout" && !timed.busy && NusyCommandActions.calls == before,"timeout is bounded even if inference ignores cancellation")
print("PASS: real tool routing, grounded city, preview, context, disable, replacement, unsupported model and timeout")
'''
with tempfile.TemporaryDirectory(prefix='nusy-ai-lifecycle-') as tmp:
 p=Path(tmp)/'main.swift';p.write_text(code);exe=Path(tmp)/'tests'
 subprocess.run(['swiftc','-swift-version','5',str(root/'NusyAIPlan.swift'),str(root/'NusyEverydayIntent.swift'),str(root/'NusyCalculator.swift'),str(root/'NusyUtilities.swift'),str(root/'NusyAI.swift'),str(root/'NusyOllamaAI.swift'),str(p),'-o',str(exe)],check=True)
 subprocess.run([str(exe)],check=True)
