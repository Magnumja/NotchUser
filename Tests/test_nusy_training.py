#!/usr/bin/env python3
"""Exercise production Swift logic with speech and app UI inactive.

Only app collaborators are stubbed; the trainer, matcher and folding function
are extracted verbatim from main.swift. Test defaults belong to the temporary
executable, never to the installed app.
"""
from pathlib import Path
import subprocess
import sys
import tempfile

root = Path(__file__).resolve().parents[1]
source = (root / 'main.swift').read_text()
fold = source.split('    static func fold(_ s: String) -> String {', 1)[1].split('    ///', 1)[0]
trainer = source.split('final class NusyTrainer: ObservableObject {', 1)[1].split('/// The teaching flow', 1)[0]
matcher = source.split('    static func afterName(_ text: String) -> String? {', 1)[1].split('    /// The command bar', 1)[0]
if '--mutate' in sys.argv:
    matcher = matcher.replace('if i > 0 && ambiguous', 'if i > 0 && !ambiguous', 1)
swift = '''import Foundation
import AppKit
import Combine
import AVFoundation
import Speech
final class NusyWake {
 static let shared = NusyWake()
 var recognitionLocale: Locale { Locale(identifier: "pt-BR") }
 static func louder(_ buffer: AVAudioPCMBuffer) -> AVAudioPCMBuffer { buffer }
 func pause(_ on: Bool) {}
 static func afterName(_ text: String) -> String? {
''' + matcher + '''}
final class NusyVoiceLearning {
 static let shared = NusyVoiceLearning(); var active = false; var cooldown: Double = 0
 var usableModel: NusyAcousticModel? { nil }
}
func L(_ key: String) -> String { key }
final class NusyBrain { static let shared = NusyBrain(); func express(_ expression: NusyExpression) {}; func voice(_ level:Double) { voices += 1 }; var voices=0; func endListening() {} }
final class VoiceInput { static let shared = VoiceInput(); var listening = false }
struct Settings { static let shared = Settings(); var nusyEnabled = true; var nusyWake = true }
enum CommandReader {
 static func fold(_ s: String) -> String {
''' + fold + '''
 static func understand(_ s: String) -> String? {
  s.hasPrefix("abre ") ? s : nil
 }
}
final class NusyTrainer: ObservableObject {
''' + trainer + '''
extension NusyTrainer {
 func exerciseTraining() {
  step = .listening
  round = 1
  take("Bu zi")
  expect(Self.learned.first, "existing", "incomplete training is not saved")
  cancel()
  RunLoop.main.run(until: Date().addingTimeInterval(1.1))
  expect(String(round), "1", "cancel prevents delayed next round")
  expect(step == .idle ? "idle" : "other", "idle", "cancel keeps microphone idle")
  for text in ["Bu zi", "Bu zi", "Luzes", "Não", "Buzu"] {
   step = .listening
   take(text)
  }
  round = Self.rounds
  next()
  expect(Self.learned.joined(separator: ","), "bu zi,luzes,nao,buzu,existing", "completed teaching saves and deduplicates")
  expect(learnedNow.count.description, "4", "repeated samples use one slot")
  RunLoop.main.run(until: Date().addingTimeInterval(1.1))
  expect(step == .done ? "done" : "other", "done", "completed training ignores delayed callbacks")
  cancel()
  step = .listening
  take("abra o aplicativo agora")
  expect(step == .missed ? "missed" : "other", "missed", "sentence requires retry instead of teaching a prefix")
  cancel()
  forget()
  expect(Self.learned.isEmpty ? "empty" : "other", "empty", "forget removes persisted aliases")
 }
}
let previous = NusyTrainer.learned
defer { NusyTrainer.learned = previous }
var failures = 0
func expect(_ actual: String?, _ expected: String?, _ label: String) {
 if actual != expected { print("FAIL: \\(label): \\(String(describing: actual)) != \\(String(describing: expected))"); failures += 1 }
}
expect(NusyWake.afterName("Ei Nuzi, Ei Nuzi, Ei Nuzi"), "", "repeated name is not a command")
expect(NusyWake.afterName("Nuzi"), "", "the name alone calls it")
expect(NusyWake.afterName("Ei, Nozi"), "", "phonetic spelling of the name")
expect(NusyWake.afterName("Hey, Nuzi, abre o Spotify"), "abre o Spotify", "joined calls keep command boundaries")
expect(NusyWake.afterName("nuzinuzinho"), nil, "joined name handling preserves word boundaries")
expect(NusyWake.afterName("Ei Nuzi Ei Nuzi, Abrir Spotify"), "Abrir Spotify", "repeated names keep the actual command")
expect(NusyWake.afterName("Ei, Nuzi pesquisar Nusy"), "pesquisar Nusy", "name inside a query remains data")
expect(NusyWake.afterName("Ei, Nuzi, Pesquisar Beyoncé no Spotify"), "Pesquisar Beyoncé no Spotify", "live text keeps accents and casing")
expect(NusyTrainer.form("Ei, Bú zi!"), "bu zi", "teach the name spelling within the full wake phrase")
expect(NusyWake.afterName("Ei"), nil, "introducer alone stays idle")
expect(NusyTrainer.form("  Bú, zi!  "), "bu zi", "normalize whole split name")
expect(NusyTrainer.form(""), nil, "empty sample rejected")
expect(NusyTrainer.form("abre o aplicativo agora"), nil, "sentence not truncated")
NusyTrainer.learned = ["existing"]
NusyTrainer.shared.exerciseTraining()
NusyTrainer.learned = ["use", "nao", "buzu"]
expect(NusyWake.afterName("Ei, não abre o Spotify"), nil, "negation never launches a command")
NusyTrainer.shared.remove("buzu")
expect(NusyWake.afterName("Ei, buzu abre o Spotify"), nil, "individual deletion removes activation")
expect(NusyTrainer.learned.joined(separator: ","), "use,nao", "individual deletion keeps other forms")
NusyTrainer.learned = []
expect(NusyWake.afterName("Ei, Use abre o Spotify"), nil, "dictionary guesses require teaching")
NusyTrainer.learned = ["buzu", "bu zi", "luzes", "nao"]
expect(NusyWake.afterName("Ei, Buzu, abre o Spotify"), "abre o Spotify", "learned single word")
expect(NusyWake.afterName("Ei, Bu zi, abre o Spotify"), "abre o Spotify", "learned split name")
expect(NusyWake.afterName("Ei, bu zi, abre o Spotify"), "abre o Spotify", "split name within phrase")
expect(NusyWake.afterName("Ei, Luzes"), "", "learned dictionary transcription alone")
expect(NusyWake.afterName("as luzes da sala"), nil, "common word within conversation")
expect(NusyWake.afterName("buzulino abre o Spotify"), nil, "no substring match")
NusyTrainer.learned = [""]
expect(NusyWake.afterName("conversa qualquer"), nil, "ignore empty saved form")
NusyTrainer.learned = []
expect(NusyWake.afterName("Ei, Buzu abre o Spotify"), nil, "forgotten alias no longer activates")
expect(NusyWake.afterName("Ei, Núzi, abre o Spotify"), "abre o Spotify", "default name still works")
expect(NusyWake.afterName("conversa qualquer"), nil, "forget learned forms")
if failures > 0 { exit(1) }
print("PASS: Nusy training and wake matching")
'''
with tempfile.TemporaryDirectory(prefix='nusy-tests-') as tmp:
    path = Path(tmp) / 'main.swift'
    path.write_text(swift)
    binary = Path(tmp) / 'tests'
    subprocess.run(['swiftc', '-swift-version', '5', str(root / 'NusyHearing.swift'), str(root / 'NusyExpression.swift'), str(root / 'NusyAudioDSP.swift'), str(root / 'NusyAudioPreprocessor.swift'), str(root / 'NusyAudioCapture.swift'), str(root / 'NusyWakeWordEngine.swift'), str(path), '-o', str(binary)], check=True)
    subprocess.run([str(binary)], check=True)
