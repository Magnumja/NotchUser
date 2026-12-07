#!/usr/bin/env python3
"""“Mostrar última resposta”: what is kept, for how long, and that reading it again never does anything twice.

Two programs, no window and no audio:
1. The memory and the phrases on their own (NusyRecall.swift).
2. The real NusyBubble and NusyLastReply together, with a controlled clock, counting sounds,
   follow-up listening, AI cancellations and actions run.
"""
from pathlib import Path
import subprocess, tempfile
root = Path(__file__).resolve().parents[1]

pure = r'''
import Foundation
func check(_ ok: Bool, _ why: String) { if !ok { fatalError(why) } }
let t0 = Date(timeIntervalSince1970: 1_000_000)
var r = NusyRecall<String>()
check(!r.available(at: t0), "nothing at first")
r.concluded("96", sources: [], token: UUID(), at: t0)
check(r.available(at: t0.addingTimeInterval(899)), "kept for 15 minutes")
check(!r.available(at: t0.addingTimeInterval(900)), "gone after 15 minutes")
if case .expired = r.lookup(at: t0.addingTimeInterval(901)) {} else { fatalError("expired, not none") }
r.concluded("   ", sources: [], token: UUID(), at: t0)
if case .ready(let e) = r.lookup(at: t0) { check(e.text == "96", "empty text is not an answer") } else { fatalError("lost") }
// A question waiting for a yes gives back the answer before it.
let question = UUID()
r.concluded("Mover 3 arquivos?", sources: [], token: question, at: t0.addingTimeInterval(5))
r.withdraw(token: UUID())
if case .ready(let e) = r.lookup(at: t0.addingTimeInterval(5)) { check(e.text == "Mover 3 arquivos?", "another token withdraws nothing") } else { fatalError() }
r.withdraw(token: question)
if case .ready(let e) = r.lookup(at: t0.addingTimeInterval(10)) { check(e.text == "96" && e.at == t0, "the previous answer, with its own time") } else { fatalError("withdraw lost it") }
r.clear(); check(!r.available(at: t0), "cleared")

typealias P = NusyRecallPhrase
for s in ["mostrar a última resposta", "Mostra a ultima resposta", "Nusy, repete a última resposta", "qual foi a resposta anterior?",
          "o que você disse?", "show the last answer", "Show last reply", "what did you say?", "muestra la última respuesta",
          "¿qué dijiste?", "repite la respuesta anterior"] { check(P.parse(s) == .show, "show: " + s) }
for s in ["fechar resposta", "Fecha a última resposta", "close the answer", "hide last answer", "cerrar respuesta", "cierra la última respuesta"] {
    check(P.parse(s) == .hide, "hide: " + s)
}
// The music and everything else stay what they were.
for s in ["repete", "repetir", "repete a música", "repeat", "repeat on", "repite", "modo repetir", "fecha o Spotify", "close Safari",
          "o que você disse sobre o clima amanhã", "quanto é 12 vezes 8?", "toca Miles Davis", "resposta", ""] {
    check(P.parse(s) == nil, "not a recall: " + s)
}
print("PASS: the last answer is kept 15 minutes, a question doesn't replace it, and the phrases are understood in three languages")
'''

stubs = r'''import AppKit
import SwiftUI
import Combine
import os
struct NusyAction: Equatable {
 enum Kind: String { case confirm, cancel, undo, others, open }
 let kind: Kind; let title: String; let run: () -> Void
 static func == (a: Self, b: Self) -> Bool { a.kind == b.kind && a.title == b.title }
}
struct NusyActionRow: View { let actions:[NusyAction]; var body: some View { EmptyView() } }
struct NusySource: Equatable { var host=""; var url=URL(string:"https://a.com")! }
final class NotchState { var nusyReply: String?; var nusySources: [NusySource] = []; var nusyActions: [NusyAction] = []; var nusyHearing = false; struct L { var size = CGSize.zero }; var replyLayout = L()
 struct Toast { var icon = ""; var title = ""; var detail: String? = nil; var ok = true } }
struct NotchCommand {
 var title: String; var icon: String; var answers = false; var completionIsDeferred = false; var presentsItself = false; var run: () -> NotchState.Toast?
 init(title: String, icon: String, answers: Bool = false, completionIsDeferred: Bool = false, presentsItself: Bool = false, run: @escaping () -> NotchState.Toast?) {
  self.title = title; self.icon = icon; self.answers = answers; self.completionIsDeferred = completionIsDeferred; self.presentsItself = presentsItself; self.run = run }
}
final class NusySimpleWake { static let shared=NusySimpleWake(); var forgotten=0; var answers=0; func forgetCall() { forgotten+=1 }; func answered() { answers+=1 } }
final class Settings: ObservableObject {
 static let shared = Settings(); enum NusyTheme { case dark }; enum NusyMotion { case off, soft }
 var showOnAllScreens = true; var nusyInNotch = true; var nusyMotion: NusyMotion = .soft
 @Published var nusyEnabled = true
}
final class NusyFloat { static let shared=NusyFloat();var bodyFrame:CGRect? { nil } }
final class NusyLayerView: NSView { func configure(theme: Settings.NusyTheme, motion: Settings.NusyMotion, follow: Bool) {} }
final class NusyAI { static let shared=NusyAI(); var cancels=0; func cancel() { cancels+=1 } }
final class NusyBrain { static let shared = NusyBrain(); var notchFrame: NSRect?; func express(_ expression: NusyExpression) {}; func endListening() {} }
func L(_ k: String) -> String { k }
enum NusyCue { case clarify, complete }
enum NusySounds { static var played: [NusyCue] = []; static func play(_ cue: NusyCue) { played.append(cue) } }
extension NSScreen { var displayID: CGDirectDisplayID { 0 }; var hasNotch: Bool { false } }
final class NusyBubble {
'''

scenario = r'''
func check(_ ok: Bool, _ why: String) { if !ok { fatalError(why) } }
let bubble = NusyBubble.shared, last = NusyLastReply.shared
var clock = Date(timeIntervalSince1970: 2_000_000)
last.now = { clock }
last.start()
func quiet() -> [Int] { [NusySounds.played.count, NusySimpleWake.shared.answers, NusyAI.shared.cancels] }
func entry(run: Bool = false) -> NSMenuItem? {
    last.menuItem({ t, _, e, a in let i = NSMenuItem(title: t, action: nil, keyEquivalent: ""); i.isEnabled = e; if run { a() }; return i })
}

// 1. "Quanto é 12 vezes 8?": answered, gone, read again from the menu and from the command.
check(entry() == nil, "no menu entry before any answer")
bubble.done("96", linger: 3, expression: .answering)
bubble.dismiss("time")
clock += 60
var before = quiet()
let item = entry(run: true)
check(item?.title == "lastReplyShow" && item?.isEnabled == true, "menu offers the last answer")
check(bubble.isPresented && bubble.displayedText == "96", "the menu shows 96 again")
check(bubble.actions.map(\.title) == ["lastReplyClose"], "only a close button comes with it")
check(quiet() == before, "silent: no sound, no follow-up listening, no AI touched")
// Closed by its button, then again by the words, from the bar or the voice.
bubble.actions.first?.run()
check(!bubble.isPresented, "the close button closes it")
before = quiet()
let say = last.command(for: "mostrar a última resposta")
check(say?.presentsItself == true, "local command that shows itself")
check(say?.run() == nil && bubble.displayedText == "96" && bubble.isPresented, "the command shows 96 again")
check(entry()?.title == "lastReplyHide", "while showing, the menu closes it")
_ = last.command(for: "fechar resposta")?.run()
check(!bubble.isPresented, "“fechar resposta” closes it (keyboard: ⌃⌥K, type, Enter)")
check(quiet()[0...1] == before[0...1], "still silent and no follow-up listening")

// 2. An action done once, read twice: done once.
var reminders = 0
let create = NotchCommand(title: "remind", icon: "", answers: true) { reminders += 1; return .init(title: "Lembrete criado", detail: "amanhã 15:00") }
let toast = create.run()!
bubble.done(toast.title + "\n" + toast.detail!, linger: 3, expression: .answering)
bubble.offer([NusyAction(kind: .undo, title: "actUndo") { reminders -= 1 }], wait: 10)
bubble.dismiss("time")
last.present(); last.present()
check(reminders == 1, "reading again never runs the action")
check(bubble.displayedText == "Lembrete criado\namanhã 15:00", "the confirmation of what was done")
check(bubble.actions.map(\.kind) == [.cancel], "the undo button stays with the original reply")
bubble.dismiss("click")

// 3. With sources: words and links come back from memory (no network involved: nothing is fetched).
let site = NusySource(host: "pt.wikipedia.org", url: URL(string: "https://pt.wikipedia.org/wiki/Miles_Davis")!)
bubble.done("Miles Davis foi um trompetista.", linger: 3, expression: .answering, sources: [site])
bubble.dismiss("time")
last.present()
check(bubble.displayedText.hasPrefix("Miles Davis foi um trompetista.") && bubble.displayedText.contains("pt.wikipedia.org"), "text and source shown again")
bubble.dismiss("click")

// 4. A second request cancelled while thinking: the first finished answer stays.
bubble.show("aiThinking", expression: .thinking)
check(bubble.isProcessing, "thinking")
check(last.present() == false && bubble.displayedText == "aiThinking" && bubble.isProcessing, "nothing covers an answer on its way")
bubble.dismiss("cancel")
bubble.progress("parcial", ticket: UUID())
bubble.done("aiTimeout", linger: 5, expression: .confused)   // an error is never kept
bubble.dismiss("time")
bubble.done("wakeOK", remember: false)
bubble.dismiss("time")
last.present()
check(bubble.displayedText.hasPrefix("Miles Davis"), "the last finished answer survives cancellations, errors and plain OKs")
bubble.dismiss("click")

// 5. A file confirmation waiting: reading again keeps it intact, and the question isn't kept.
var moved: [String] = []
bubble.done("Vou mover 3 arquivos para Documentos. Confirma?", linger: 3, expression: .answering)
bubble.offer([NusyAction(kind: .confirm, title: "actConfirm") { moved.append("Documentos") }, NusyAction(kind: .cancel, title: "actCancel") {}], wait: 30)
let ticket = bubble.presentationToken
let sounds = NusySounds.played.count
check(last.present() == false, "refused while a confirmation waits")
check(entry()?.isEnabled == false, "menu entry disabled meanwhile")
check(bubble.presentationToken == ticket && bubble.displayedText.hasSuffix("Confirma?") && bubble.actions.map(\.kind) == [.confirm, .cancel], "same question, same buttons")
check(NusySounds.played.count == sounds + 1, "a small sound says not now")
bubble.actions.first?.run()
check(moved == ["Documentos"], "the confirmation still works, on the same target")
bubble.dismiss("button")
last.present()
check(bubble.displayedText.hasPrefix("Miles Davis"), "the question was never kept as an answer")
bubble.dismiss("click")

// 6. Expiry with a controlled clock; reading again doesn't renew it.
bubble.done("96", linger: 3, expression: .answering); bubble.dismiss("time")
clock += 600; check(last.present(), "at 10 minutes"); bubble.dismiss("click")
clock += 299; check(last.available, "at 14:59")
clock += 2
check(!last.available && entry() == nil, "gone after 15 minutes, menu entry too")
check(last.present() == false && bubble.displayedText == "lastReplyExpired", "asked for explicitly: one short sentence")
bubble.dismiss("time")

// 7. Locking the session and turning Nusy off forget it.
bubble.done("96", linger: 3, expression: .answering); bubble.dismiss("time")
NSWorkspace.shared.notificationCenter.post(name: NSWorkspace.sessionDidResignActiveNotification, object: nil)
check(!last.available, "locking forgets it")
bubble.done("96", linger: 3, expression: .answering)
last.present(); check(last.showing, "showing")
Settings.shared.nusyEnabled = false
check(!last.available && !bubble.isPresented, "turning Nusy off forgets it and puts it away")
check(last.present() == false && bubble.displayedText == "lastReplyNone", "nothing left to show")

// 8. The music keeps its words.
check(last.command(for: "repete a música") == nil && last.command(for: "repete") == nil && last.command(for: "repeat") == nil, "repeat stays music")
print("PASS: last answer read again from memory, silently, never running anything twice, and forgotten on time, lock and off")
'''

with tempfile.TemporaryDirectory(prefix='nusy-last-reply-') as tmp:
    tmp = Path(tmp)
    (tmp / 'main.swift').write_text(pure)
    subprocess.run(['swiftc', str(root / 'NusyRecall.swift'), str(tmp / 'main.swift'), '-o', str(tmp / 'pure')], check=True)
    subprocess.run([str(tmp / 'pure')], check=True)

    s = (root / 'main.swift').read_text()
    bubble = s.split('final class NusyBubble {', 1)[1].split('/// "Nusy, open Spotify"', 1)[0]
    flow = tmp / 'flow'; flow.mkdir()
    (flow / 'main.swift').write_text(stubs + bubble + scenario)
    subprocess.run(['swiftc', str(root / 'NusyExpression.swift'), str(root / 'NusyBubbleLayout.swift'), str(root / 'NusyThoughtBubble.swift'),
                    str(root / 'NusyReplyLayout.swift'), str(root / 'NusyRecall.swift'), str(root / 'NusyLastReply.swift'),
                    str(flow / 'main.swift'), '-o', str(flow / 'tests')], check=True)
    subprocess.run([str(flow / 'tests')], check=True)
