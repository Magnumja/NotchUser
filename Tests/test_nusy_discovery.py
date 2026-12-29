#!/usr/bin/env python3
"""“O que posso pedir agora?”: the ideas in the command bar.

Two programs, no window, no microphone, no network, nothing run on the Mac:
1. NusyDiscovery.swift alone: which ideas for which state, “?” alone vs. a question ending in “?”,
   the keyboard (arrows, Enter that picks and is used up, Escape), and the panel's geometry under a real
   notch and on an external display, closed and open.
2. The whole app (every file in build.sh, with its @main swapped for this test): every suggested phrase,
   in pt, en and es, goes through the real CommandReader.understand and must give the expected command.
   The commands are only read, never run. The real CommandBar.Model is driven like the field is:
   typing “?”, picking by click or keyboard, editing before sending, Escape.
"""
from pathlib import Path
import re, subprocess, tempfile
root = Path(__file__).resolve().parents[1]

pure = r'''
import Foundation
func check(_ ok: Bool, _ why: String) { if !ok { print("FAIL: " + why); exit(1) } }
typealias D = NusyDiscovery

// “?” alone asks; a question that ends in “?” is a question.
for s in ["?", " ? ", "？", "¿?", "?\n"] { check(D.isAsking(s), "asks: [\(s)]") }
for s in ["que horas são?", "what time is it?", "??", "? timer", "", "a?"] { check(!D.isAsking(s), "not asking: [\(s)]") }

// What the app knows decides; never more than three, music only when it can be controlled.
let music = ["cmd.pause", "cmd.play", "cmd.next"]
for lang in ["pt", "en", "es"] {
  for media in [D.Media.none, .uncontrollable, .paused, .playing] {
    for timer in [false, true] {
      let list = D.suggestions(for: .init(media: media, timerRunning: timer), language: lang)
      check(list.count == 3, "three ideas \(lang) \(media)")
      check(Set(list.map(\.phrase)).count == 3, "no repeats")
      check(list.allSatisfy { !$0.phrase.isEmpty && $0.phrase.count <= 24 }, "short phrases")
      let controls = list.contains { music.contains($0.command) }
      check(controls == (media == .paused || media == .playing), "music only when controllable: \(media)")
      check(list.contains { $0.command == (timer ? "cmd.timeLeft" : "cmd.timer") }, "timer idea follows the timer")
    }
  }
}
check(D.suggestions(for: .init(media: .playing), language: "pt").first?.command == "cmd.pause", "playing: pause first")
check(D.suggestions(for: .init(media: .paused), language: "pt").first?.command == "cmd.play", "paused: resume first")
check(D.suggestions(for: .init(media: .uncontrollable), language: "pt").first?.command == "cmd.song", "no control: say what it is")
check(D.suggestions(for: .init(), language: "pt").map(\.command) == ["mathCommand", "cmd.timer", "cmd.time"], "fresh install: local tasks")
check(D.suggestions(for: .init(), language: "fr").first?.phrase == "12 x 8", "unknown language falls back to English")

check(D.suggestions(for: .init(media: .playing, meeting: true), language: "pt").map(\.command) == ["cmd.joinCall", "cmd.pause", "cmd.next"], "a call comes first")

// Keyboard: arrows move, Enter picks once and is used up, Escape closes only the list.
var m = NusyDiscoveryMenu()
check(m.press(.enter) == .ignored && m.press(.escape) == .ignored, "closed list takes no keys")
let ideas = D.suggestions(for: .init(), language: "pt")
m.show(ideas)
check(m.open && m.highlighted == nil, "opens with nothing picked")
check(m.press(.enter) == .handled && m.open, "Enter with nothing picked: swallowed, list stays, nothing sent")
check(m.press(.down) == .handled && m.highlighted == 0, "down to first")
_ = m.press(.down); _ = m.press(.down); _ = m.press(.down)
check(m.highlighted == 2, "stops at the last")
_ = m.press(.up); check(m.highlighted == 1, "up")
_ = m.press(.up); _ = m.press(.up); check(m.highlighted == nil, "up from the first goes back to the field")
_ = m.press(.up); check(m.highlighted == 2, "up from the field to the last")
check(m.press(.enter) == .fill(ideas[2].phrase), "Enter fills the highlighted phrase")
check(!m.open && m.press(.enter) == .ignored, "the next Enter is the field's again (to send)")
m.show(ideas); _ = m.press(.down)
check(m.press(.escape) == .closed && !m.open, "Escape closes the list")
m.show(ideas); m.highlight(1); check(m.highlighted == 1, "hover highlights"); m.highlight(9); check(m.highlighted == nil, "out of range")
check(m.pick(0) == .fill(ideas[0].phrase) && !m.open, "click picks")
check(m.pick(0) == .ignored, "a second click on a closed list does nothing")
m.show([]); check(!m.open, "nothing to show, nothing opens")

// Geometry. Built-in screen with a notch (1512×982, 38 pt notch) and an external display under it.
let w = D.width, bar = D.barHeight
let notchScreen = CGRect(x: 0, y: 0, width: 1512, height: 982), notchVisible = CGRect(x: 0, y: 0, width: 1512, height: 945)
let topUnderNotch = notchScreen.maxY - 38 - 8
let closedNotch = CGRect(x: notchScreen.midX - w / 2, y: topUnderNotch - bar, width: w, height: bar)
check(D.frame(closed: closedNotch, open: false, count: 3, visible: notchVisible, ceiling: closedNotch.maxY) == closedNotch, "closed: the bar alone")
check(D.panelHeight(count: 3, open: false) == bar, "closed bar stays compact")
let openNotch = D.frame(closed: closedNotch, open: true, count: 3, visible: notchVisible, ceiling: closedNotch.maxY)
check(openNotch.maxY == closedNotch.maxY, "open: the top doesn't move (camera stays clear)")
check(openNotch.maxY <= notchScreen.maxY - 38, "below the notch")
check(openNotch.minY >= notchVisible.minY, "last idea not cut")
check(openNotch.height == bar + D.gap + D.chrome + 3 * D.rowHeight, "room for three rows")
check(openNotch.minX == closedNotch.minX && openNotch.width == w, "same width and place")
let external = CGRect(x: 1512, y: -300, width: 1920, height: 1080), externalVisible = CGRect(x: 1512, y: -300, width: 1920, height: 1055)
let closedExt = CGRect(x: external.midX - w / 2, y: external.maxY - 24 - 8 - bar, width: w, height: bar)
let openExt = D.frame(closed: closedExt, open: true, count: 3, visible: externalVisible, ceiling: closedExt.maxY)
check(openExt.maxY == closedExt.maxY && openExt.minY >= externalVisible.minY && externalVisible.contains(openExt), "external display: grows down, fits")
// Beside a loose Nusy near the bottom: the panel moves up to fit, never past the menu bar.
let low = CGRect(x: 200, y: 20, width: w, height: bar)
let lifted = D.frame(closed: low, open: true, count: 3, visible: notchVisible, ceiling: notchVisible.maxY)
check(lifted.minY == notchVisible.minY && lifted.maxY <= notchVisible.maxY, "near the bottom: lifted to fit")
print("PASS: ideas by state, “?” alone only, keyboard picks once, Escape closes the list, geometry under the notch and on an external display")
'''

app_test = r'''
import AppKit
func check(_ ok: Bool, _ why: String) { if !ok { print("FAIL: " + why); exit(1) } }
/// The title as L gives it, up to its first argument (“Timer de %@” → “Timer de ”).
func stem(_ key: String) -> String { let s = L(key); return s.components(separatedBy: "%").first ?? s }

@main
enum DiscoveryTest {
  static func main() {
    // No microphone, no AI, no player: a fresh install.
    check(!VoiceInput.shared.listening, "microphone off")
    check(CommandReader.np == nil, "no player known")
    // Every phrase, every state, every language, through the real reader. Read, never run.
    var seen = 0
    for lang in ["pt", "en", "es"] {
      for media in [NusyDiscovery.Media.none, .uncontrollable, .paused, .playing] {
        for timer in [false, true] {
          for idea in NusyDiscovery.suggestions(for: .init(media: media, timerRunning: timer), language: lang) {
            guard let c = CommandReader.understand(idea.phrase) else { check(false, "not understood [\(lang)]: " + idea.phrase); return }
            check(c.title.hasPrefix(stem(idea.command)), "[\(lang)] \(idea.phrase) → \(c.title), expected \(idea.command)")
            seen += 1
          }
        }
      }
    }
    check(seen == 72, "all checked")
    for lang in ["pt", "en", "es"] {
      let idea = NusyDiscovery.suggestions(for: .init(meeting: true), language: lang)[0]
      check(CommandReader.understand(idea.phrase)?.title == L("cmd.joinCall"), "[\(lang)] \(idea.phrase) joins the call")
    }
    // “?” alone is nothing the reader would run; a question ending in “?” still is one.
    check(CommandReader.understand("?") == nil, "“?” alone is not a command")
    check(CommandReader.understand("que horas são?")?.title == L("cmd.time"), "question with ? still understood")
    check(CommandReader.understand("what time is it?")?.title == L("cmd.time"), "English question with ?")

    // What the bar tells the ideas, from the player as the app sees it.
    check(CommandBar.discoveryContext(np: nil, timerRunning: false) == .init(media: .none, timerRunning: false), "no player: none")
    check(CommandBar.discoveryContext(np: nil, timerRunning: true).timerRunning, "timer known")
    check(CommandBar.discoveryKey(keyCode: 36, modifiers: []) == .enter && CommandBar.discoveryKey(keyCode: 76, modifiers: []) == .enter, "Return and Enter")
    check(CommandBar.discoveryKey(keyCode: 53, modifiers: []) == .escape, "Escape")
    check(CommandBar.discoveryKey(keyCode: 125, modifiers: []) == .down && CommandBar.discoveryKey(keyCode: 126, modifiers: []) == .up, "arrows")
    check(CommandBar.discoveryKey(keyCode: 40, modifiers: [.control, .option]) == nil, "⌃⌥K (microphone) is not the list's")
    check(CommandBar.discoveryKey(keyCode: 36, modifiers: .command) == nil, "⌘↩ is not the list's")
    check(CommandBar.discoveryKey(keyCode: 0, modifiers: []) == nil, "letters go to the field")

    // The real model, driven as the field drives it.
    for (media, first) in [(NusyDiscovery.Media.playing, "cmd.pause"), (.paused, "cmd.play"), (.uncontrollable, "cmd.song"), (.none, "mathCommand")] {
      let m = CommandBar.Model()
      var changes: [Bool] = [], picked: [String] = []
      m.context = { .init(media: media) }; m.language = { "pt" }
      m.onIdeas = { changes.append($0) }; m.onPicked = { picked.append($0) }
      m.text = "que horas são?"
      check(!m.ideas.open, "a question ending in ? opens nothing")
      m.text = ""
      m.text = "?"
      check(m.ideas.open && changes == [true], "“?” opens the ideas")
      check(m.ideas.items.first?.command == first, "state decides: \(media)")
      // Keyboard: ↓ ↓ Enter fills the second phrase and the Enter is used up (not sent).
      check(m.press(.down) && m.press(.down), "arrows used")
      let second = m.ideas.items[1].phrase
      check(m.press(.enter), "Enter used by the list, so the field never submits it")
      check(m.text == second && picked == [second] && !m.ideas.open && changes == [true, false], "keyboard pick fills the field")
      check(!m.press(.enter), "next Enter goes to the field: a deliberate send")
      // Edit before sending: typing goes on as usual, nothing reopens.
      m.text = second + " agora"
      check(!m.ideas.open && m.text.hasSuffix(" agora"), "edited before sending")
      // Mouse: a click fills, closes, and focus goes back (onPicked).
      m.text = "?"; let firstPhrase = m.ideas.items[0].phrase
      m.pick(0)
      check(m.text == firstPhrase && picked.last == firstPhrase && !m.ideas.open, "click fills the field")
      // Escape: list closes, the “?” goes, the bar stays (nothing closes it here).
      m.text = "?"; check(m.ideas.open, "reopened")
      check(m.press(.escape) && !m.ideas.open && m.text.isEmpty, "Escape closes only the list")
      check(!m.press(.escape), "a second Escape is the bar's (it closes the bar)")
      // From the menu: empty field, ideas open; typing puts them away.
      m.showIdeas(); check(m.ideas.open && m.text.isEmpty, "menu opens ideas on an empty field")
      m.text = "t"; check(!m.ideas.open, "typing closes them")
    }
    print("PASS: 72 suggested phrases resolve to their commands in pt, en and es; the bar's model fills, never sends, and Escape keeps the bar")
    exit(0)
  }
}
'''

def files():
    line = next(l for l in (root / 'build.sh').read_text().splitlines() if 'main.swift' in l and '-o $TMP' in l)
    return re.findall(r'(\S+\.swift)', line)

with tempfile.TemporaryDirectory(prefix='nusy-discovery-') as tmp:
    tmp = Path(tmp)
    (tmp / 'main.swift').write_text(pure)
    subprocess.run(['swiftc', '-swift-version', '5', str(root / 'NusyDiscovery.swift'), str(tmp / 'main.swift'), '-o', str(tmp / 'pure')], check=True)
    subprocess.run([str(tmp / 'pure')], check=True)

    app = tmp / 'app'; app.mkdir()
    names = files()
    assert 'NusyDiscovery.swift' in names, 'NusyDiscovery.swift must be in build.sh'
    for n in names:
        text = (root / n).read_text()
        if n == 'main.swift':
            assert '@main\nenum Main {' in text
            text = text.replace('@main\nenum Main {', 'enum Main {', 1)
        (app / n).write_text(text)
    (app / 'DiscoveryTest.swift').write_text(app_test)
    sources = [str(app / n) for n in names] + [str(app / 'DiscoveryTest.swift')]
    subprocess.run(['swiftc', '-swift-version', '5', '-parse-as-library', '-target', 'arm64-apple-macos14.0', *sources, '-o', str(tmp / 'whole')], check=True)
    subprocess.run([str(tmp / 'whole')], check=True, timeout=60)
